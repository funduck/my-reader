"""T-156: ``/phrase``, ``/word``, кэш и ``health`` на настоящем сервере с фейковыми провайдерами."""

from __future__ import annotations

import http.client
import json
import logging
import shutil
import sqlite3
import threading
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

import httpx
import pytest

from build.fixtures import FIXTURES_DIR, pack_meta, pack_path
from build.packdb import FormRow, write_en_forms
from dicts import Dictionaries, PackDictionary, StarDictLibrary
from dicts.fixtures import STARDICT_FIXTURES_DIR, build_stardict
from serve.__main__ import main as serve_main
from serve.api import ApiConfig
from serve.cache import TranslateCache
from serve.requestlog import RequestLog
from serve.server import make_server
from serve.translate_api import TranslateService, load_dicts
from translate import (
    OllamaProvider,
    PhraseAnswer,
    PhraseRequest,
    ProviderError,
    WordAnswer,
    WordRequest,
)

TOKEN = "tok"
AUTH = {"Authorization": f"Bearer {TOKEN}"}


class Fake:
    """Провайдер-фейк: ``fail`` - код ошибки или ``None``; считает вызовы."""

    def __init__(self, name: str, model: str | None = None, fail: str | None = None) -> None:
        self.name = name
        if model:
            self.model = model
        self.fail = fail
        self.up = True
        self.phrases: list[PhraseRequest] = []
        self.words: list[WordRequest] = []

    def available(self) -> bool:
        return self.up

    def phrase(self, request: PhraseRequest) -> PhraseAnswer:
        self.phrases.append(request)
        if self.fail:
            raise ProviderError(self.fail, "secret book text")
        note = "заметка" if self.name == "ollama" else None
        return PhraseAnswer(f"{self.name}:{request.text}", note, "give up", self.name)

    def word(self, request: WordRequest) -> WordAnswer:
        self.words.append(request)
        if self.fail:
            raise ProviderError(self.fail)
        return WordAnswer("берег", "нота", 1, self.name)


@contextmanager
def running(service: TranslateService, db: Path) -> Iterator[int]:
    config = ApiConfig(token=TOKEN, log=RequestLog(db), clock=lambda: 0.0, routes=service.routes())
    server = make_server(db.parent, "127.0.0.1", 0, config)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield server.server_address[1]
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)


def post(port: int, path: str, body: dict | bytes) -> tuple[int, dict]:
    raw = body if isinstance(body, bytes) else json.dumps(body).encode()
    return call(port, "POST", path, raw)


def call(port: int, method: str, path: str, raw: bytes | None = None) -> tuple[int, dict]:
    con = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    try:
        con.request(method, path, body=raw, headers=AUTH)
        resp = con.getresponse()
        return resp.status, json.loads(resp.read())
    finally:
        con.close()


@pytest.fixture
def db(tmp_path: Path) -> Path:
    return tmp_path / "data" / "service.sqlite"


@pytest.fixture
def ollama() -> Fake:
    return Fake("ollama", model="m1")


@pytest.fixture
def deepl() -> Fake:
    return Fake("deepl")


@pytest.fixture
def port(ollama: Fake, deepl: Fake, db: Path) -> Iterator[int]:
    with running(TranslateService(ollama, deepl, TranslateCache(db)), db) as p:
        yield p


PHRASE = {"text": "gave it up", "sentence": "He gave it up.", "mode": "en-ru"}
WORD = {
    "word": "bank",
    "lemma": "bank",
    "sentence": "They sat on the bank.",
    "senses": ["банк", "берег"],
    "mode": "en-en",
}


def test_phrase_from_ollama(port: int, ollama: Fake, deepl: Fake) -> None:
    status, body = post(port, "/api/v1/phrase", PHRASE)
    assert status == 200
    assert body == {
        "translation": "ollama:gave it up",
        "note": "заметка",
        "base": "give up",
        "provider": "ollama",
        "cached": False,
    }
    assert deepl.phrases == []


def test_phrase_falls_back_to_deepl(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail = "network"
    status, body = post(port, "/api/v1/phrase", PHRASE)
    assert status == 200
    assert body["provider"] == "deepl"
    assert body["translation"] == "deepl:gave it up"
    assert body["note"] is None


def test_both_fail_is_502(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail, deepl.fail = "network", "bad_response"
    assert post(port, "/api/v1/phrase", PHRASE) == (502, {"error": "provider_error"})


def test_both_timeout_is_504(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail = deepl.fail = "timeout"
    assert post(port, "/api/v1/phrase", PHRASE) == (504, {"error": "provider_timeout"})


def test_timeout_and_other_failure_is_502(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail, deepl.fail = "timeout", "network"
    assert post(port, "/api/v1/phrase", PHRASE)[0] == 502


def test_no_deepl_key_and_ollama_down(ollama: Fake, db: Path) -> None:
    ollama.fail = "unavailable"
    with running(TranslateService(ollama, None, TranslateCache(db)), db) as port:
        assert post(port, "/api/v1/phrase", PHRASE) == (502, {"error": "provider_error"})


def test_failure_logged_without_text(
    port: int, ollama: Fake, caplog: pytest.LogCaptureFixture
) -> None:
    ollama.fail = "timeout"
    with caplog.at_level(logging.WARNING, logger="serve.translate"):
        post(port, "/api/v1/phrase", PHRASE)
    assert "ollama" in caplog.text and "timeout" in caplog.text
    assert "secret book text" not in caplog.text and "gave it up" not in caplog.text


def test_word_from_ollama(port: int, ollama: Fake, deepl: Fake) -> None:
    status, body = post(port, "/api/v1/word", WORD)
    assert status == 200
    assert body == {
        "translation": "берег",
        "note": "нота",
        "sense": 1,
        "provider": "ollama",
        "cached": False,
    }
    req = ollama.words[0]
    assert req.mode == "en-en"
    assert req.senses == ("банк", "берег")
    assert req.lemma == "bank"
    assert deepl.words == []


def test_word_has_no_deepl_fallback(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail = "network"
    assert post(port, "/api/v1/word", WORD) == (502, {"error": "provider_error"})
    assert deepl.words == []


def test_cache_hit(port: int, ollama: Fake) -> None:
    first = post(port, "/api/v1/phrase", PHRASE)[1]
    status, second = post(port, "/api/v1/phrase", PHRASE)
    assert status == 200
    assert second == {**first, "cached": True}
    assert len(ollama.phrases) == 1


def test_cache_normalizes_text(port: int, ollama: Fake) -> None:
    post(port, "/api/v1/phrase", PHRASE)
    other = {**PHRASE, "text": "  Gave   IT up "}
    assert post(port, "/api/v1/phrase", other)[1]["cached"] is True
    assert len(ollama.phrases) == 1
    post(port, "/api/v1/word", WORD)
    again = {**WORD, "word": "BANK", "sentence": "They  sat on the bank."}
    assert post(port, "/api/v1/word", again)[1]["cached"] is True
    assert len(ollama.words) == 1


def test_cache_misses(port: int, ollama: Fake) -> None:
    post(port, "/api/v1/word", WORD)
    post(port, "/api/v1/word", {**WORD, "sentence": "Another bank."})
    post(port, "/api/v1/word", {**WORD, "mode": "en-ru"})
    post(port, "/api/v1/word", {**WORD, "senses": ["банк"]})
    assert len(ollama.words) == 4
    post(port, "/api/v1/phrase", PHRASE)
    post(port, "/api/v1/phrase", {**PHRASE, "sentence": "Other."})
    assert len(ollama.phrases) == 2


def test_context_reaches_provider(port: int, ollama: Fake, deepl: Fake) -> None:
    ctx = "  The boat drifted.   They sat on the bank. "
    assert post(port, "/api/v1/word", {**WORD, "context": ctx})[0] == 200
    assert ollama.words[0].context == ctx.strip()
    assert post(port, "/api/v1/phrase", {**PHRASE, "context": ctx})[0] == 200
    assert ollama.phrases[0].context == ctx.strip()
    ollama.fail = "network"
    other = {**PHRASE, "text": "gave up", "context": "Before. He gave it up."}
    assert post(port, "/api/v1/phrase", other)[1]["provider"] == "deepl"
    assert deepl.phrases[0].context == "Before. He gave it up."


def test_no_or_empty_context_is_none(port: int, ollama: Fake) -> None:
    post(port, "/api/v1/word", WORD)
    post(port, "/api/v1/phrase", {**PHRASE, "context": "   "})
    assert ollama.words[0].context is None
    assert ollama.phrases[0].context is None
    # Пустой context - как его нет: тот же ключ кэша.
    assert post(port, "/api/v1/word", {**WORD, "context": ""})[1]["cached"] is True


def test_context_too_long(port: int, ollama: Fake) -> None:
    ok = " " + "x" * 2000 + " "
    assert post(port, "/api/v1/word", {**WORD, "context": ok})[0] == 200
    long = "x" * 2001
    assert post(port, "/api/v1/word", {**WORD, "context": long}) == (413, {"error": "too_long"})
    assert post(port, "/api/v1/phrase", {**PHRASE, "context": long}) == (
        413,
        {"error": "too_long"},
    )
    assert post(port, "/api/v1/phrase", {**PHRASE, "context": 5}) == (
        400,
        {"error": "bad_request"},
    )


def test_cache_by_context(port: int, ollama: Fake) -> None:
    post(port, "/api/v1/word", {**WORD, "context": "One. They sat on the bank."})
    post(port, "/api/v1/word", {**WORD, "context": "Two. They sat on the bank."})
    post(port, "/api/v1/word", WORD)
    assert len(ollama.words) == 3
    again = {**WORD, "context": " One.  They sat\non the bank. "}
    assert post(port, "/api/v1/word", again)[1]["cached"] is True
    post(port, "/api/v1/phrase", {**PHRASE, "context": "One. He gave it up."})
    post(port, "/api/v1/phrase", {**PHRASE, "context": "Two. He gave it up."})
    assert len(ollama.phrases) == 2


def test_cache_misses_on_prompt_version(
    ollama: Fake, db: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    with running(TranslateService(ollama, None, TranslateCache(db)), db) as port:
        post(port, "/api/v1/phrase", PHRASE)
        monkeypatch.setattr("serve.translate_api.PROMPT_VERSION", "other-version")
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is False
    assert len(ollama.phrases) == 2


def test_cache_misses_on_model(ollama: Fake, db: Path) -> None:
    with running(TranslateService(ollama, None, TranslateCache(db)), db) as port:
        post(port, "/api/v1/phrase", PHRASE)
    ollama.model = "m2"
    with running(TranslateService(ollama, None, TranslateCache(db)), db) as port:
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is False


def test_failure_not_cached(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail = deepl.fail = "network"
    assert post(port, "/api/v1/phrase", PHRASE)[0] == 502
    ollama.fail = deepl.fail = None
    status, body = post(port, "/api/v1/phrase", PHRASE)
    assert (status, body["cached"]) == (200, False)


def test_cached_deepl_answer_served_while_ollama_down(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail = "network"
    post(port, "/api/v1/phrase", PHRASE)
    status, body = post(port, "/api/v1/phrase", PHRASE)
    assert (status, body["cached"], body["provider"]) == (200, True, "deepl")
    assert len(deepl.phrases) == 1
    assert len(ollama.phrases) == 2  # второй запрос снова пробовал Ollama


def test_deepl_cache_does_not_shadow_ollama(port: int, ollama: Fake, deepl: Fake) -> None:
    ollama.fail = "network"
    assert post(port, "/api/v1/phrase", PHRASE)[1]["provider"] == "deepl"
    ollama.fail = None
    status, body = post(port, "/api/v1/phrase", PHRASE)
    assert (status, body["provider"], body["cached"]) == (200, "ollama", False)
    assert len(ollama.phrases) == 2
    assert post(port, "/api/v1/phrase", PHRASE)[1] == {**body, "cached": True}


def test_cached_answer_does_not_use_rate_limit(ollama: Fake, db: Path) -> None:
    config = ApiConfig(token=TOKEN, rate_limit=2, clock=lambda: 0.0)
    config.routes = TranslateService(ollama, None, TranslateCache(db)).routes()
    server = make_server(db.parent, "127.0.0.1", 0, config)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        port = server.server_address[1]
        assert post(port, "/api/v1/phrase", PHRASE)[0] == 200
        for _ in range(5):
            assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is True
        assert post(port, "/api/v1/phrase", {**PHRASE, "text": "new"})[0] == 200
        assert post(port, "/api/v1/phrase", {**PHRASE, "text": "newer"})[0] == 429
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)


def test_request_log_has_provider_and_cached(port: int, db: Path) -> None:
    post(port, "/api/v1/phrase", PHRASE)
    post(port, "/api/v1/phrase", PHRASE)
    con = sqlite3.connect(db)
    rows = con.execute("SELECT status, provider, cached FROM request_log ORDER BY id").fetchall()
    con.close()
    assert rows == [(200, "ollama", 0), (200, "ollama", 1)]


def test_cache_clear(port: int, db: Path, capsys: pytest.CaptureFixture[str]) -> None:
    post(port, "/api/v1/phrase", PHRASE)
    post(port, "/api/v1/word", WORD)
    assert serve_main(["cache", "clear", "--db", str(db)]) == 0
    assert "2" in capsys.readouterr().out
    assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is False
    assert serve_main(["cache", "clear", "--db", str(db.parent / "none.sqlite")]) == 0


@pytest.mark.parametrize(
    ("path", "body", "expected"),
    [
        ("phrase", {}, (400, "bad_request")),
        ("phrase", {"text": "  "}, (400, "bad_request")),
        ("phrase", {"text": 5}, (400, "bad_request")),
        ("phrase", {"text": "a", "mode": "en-en"}, (400, "bad_request")),
        ("phrase", {"text": "a", "mode": "xx"}, (400, "bad_request")),
        ("phrase", {"text": "a" * 501}, (413, "too_long")),
        ("phrase", {"text": " " + "a" * 500 + " "}, (200, None)),
        ("phrase", {"text": "a", "sentence": "s" * 1001}, (413, "too_long")),
        ("phrase", {"text": "a", "sentence": 3}, (400, "bad_request")),
        ("word", {"sentence": "s"}, (400, "bad_request")),
        ("word", {"word": "bank"}, (400, "bad_request")),
        ("word", {"word": "bank", "sentence": "s", "mode": "xx"}, (400, "bad_request")),
        ("word", {"word": "b" * 101, "sentence": "s"}, (413, "too_long")),
        ("word", {"word": "bank", "sentence": "s" * 1001}, (413, "too_long")),
        ("word", {"word": "bank", "sentence": "s", "senses": ["x"] * 31}, (413, "too_long")),
        ("word", {"word": "bank", "sentence": "s", "senses": ["x"] * 30}, (200, None)),
        ("word", {"word": "bank", "sentence": "s", "senses": ["x" * 301]}, (413, "too_long")),
        ("word", {"word": "bank", "sentence": "s", "senses": "x"}, (400, "bad_request")),
        ("word", {"word": "bank", "sentence": "s", "senses": [1]}, (400, "bad_request")),
        ("word", {"word": "bank", "sentence": "s", "extra": 1}, (200, None)),
    ],
)
def test_validation(port: int, path: str, body: dict, expected: tuple[int, str | None]) -> None:
    status, answer = post(port, f"/api/v1/{path}", body)
    assert status == expected[0]
    if expected[1]:
        assert answer == {"error": expected[1]}


def test_health_checks_providers(port: int, ollama: Fake) -> None:
    assert call(port, "GET", "/api/v1/health") == (
        200,
        {
            "ok": True,
            "providers": {"ollama": True, "deepl": True},
            "prompt": "chat",
            "dicts": {"en_en": False, "stardict": []},
        },
    )
    ollama.up = False
    assert call(port, "GET", "/api/v1/health")[1]["providers"] == {"ollama": False, "deepl": True}


def test_health_without_deepl(ollama: Fake, db: Path) -> None:
    with running(TranslateService(ollama, None, None), db) as port:
        assert call(port, "GET", "/api/v1/health")[1]["providers"] == {
            "ollama": True,
            "deepl": False,
        }


def test_from_env(tmp_path: Path, monkeypatch: pytest.MonkeyPatch, db: Path) -> None:
    monkeypatch.setenv("MY_READER_TOKEN", TOKEN)
    monkeypatch.setenv("OLLAMA_MODEL", "m9")
    monkeypatch.delenv("DEEPL_API_KEY", raising=False)
    config = ApiConfig.from_env(db)
    assert config.routes is not None
    assert ("POST", "/api/v1/phrase") in config.routes
    service = config.routes[("GET", "/api/v1/health")].__self__  # type: ignore[attr-defined]
    assert service.ollama.model == "m9"
    assert service.deepl is None
    monkeypatch.setenv("DEEPL_API_KEY", "k:fx")
    config = ApiConfig.from_env(db)
    assert config.routes[("GET", "/api/v1/health")].__self__.deepl is not None  # type: ignore[attr-defined]


# --- словари (T-165) -----------------------------------------------------------


def _dicts(tmp_path: Path) -> Dictionaries:
    root = tmp_path / "root"
    (root / "packs").mkdir(parents=True)
    shutil.copy(pack_path(FIXTURES_DIR, "en-en"), pack_path(root, "en-en"))
    write_en_forms(
        pack_path(root, "en-forms"),
        pack_meta("en-forms"),
        [FormRow("gave", "give", "verb", 0), FormRow("banks", "bank", "noun", 0)],
    )
    return Dictionaries(PackDictionary(root), StarDictLibrary(STARDICT_FIXTURES_DIR).dicts)


def test_word_articles_reach_provider(tmp_path: Path, ollama: Fake, db: Path) -> None:
    with running(TranslateService(ollama, None, None, _dicts(tmp_path)), db) as port:
        assert post(port, "/api/v1/word", {**WORD, "mode": "en-ru"})[0] == 200
    got = [(a.source, a.headword) for a in ollama.words[0].articles]
    assert got == [
        ("Wiktionary (English)", "bank"),
        ("Mini EN-RU", "bank"),
        ("Mini HTML", "bank"),
    ]


def test_phrase_articles_reach_ollama_not_deepl(tmp_path: Path, db: Path) -> None:
    ollama = Fake("ollama", model="m1", fail="timeout")
    deepl = Fake("deepl")
    with running(TranslateService(ollama, deepl, None, _dicts(tmp_path)), db) as port:
        status, body = post(port, "/api/v1/phrase", PHRASE)
    assert status == 200 and body["provider"] == "deepl"
    got = ollama.phrases[0].articles
    assert [(a.headword, a.source) for a in got] == [("give up", "Mini EN-RU")]
    assert deepl.phrases[0].articles == ()


def test_no_dicts_no_articles(ollama: Fake, db: Path) -> None:
    with running(TranslateService(ollama, None, None), db) as port:
        post(port, "/api/v1/phrase", PHRASE)
    assert ollama.phrases[0].articles == ()


def test_health_shows_dicts(tmp_path: Path, ollama: Fake, db: Path) -> None:
    with running(TranslateService(ollama, None, None, _dicts(tmp_path)), db) as port:
        dicts = call(port, "GET", "/api/v1/health")[1]["dicts"]
    assert dicts == {"en_en": True, "stardict": ["Mini EN-RU", "Mini HTML"]}


def test_cache_misses_when_dictionary_changes(tmp_path: Path, ollama: Fake, db: Path) -> None:
    cache = TranslateCache(db)
    stardicts = tmp_path / "sd"
    build_stardict(stardicts / "a", "a", "A", [("bank", "банк")])
    one = Dictionaries(None, StarDictLibrary(stardicts).dicts)
    with running(TranslateService(ollama, None, cache, one), db) as port:
        post(port, "/api/v1/word", WORD)
        assert post(port, "/api/v1/word", WORD)[1]["cached"] is True
    build_stardict(stardicts / "a", "a", "A", [("bank", "банк"), ("river", "река")])
    two = Dictionaries(None, StarDictLibrary(stardicts).dicts)
    with running(TranslateService(ollama, None, cache, two), db) as port:
        assert post(port, "/api/v1/word", WORD)[1]["cached"] is False
    assert len(ollama.words) == 2


def test_deepl_cache_survives_dictionary_change(tmp_path: Path, db: Path) -> None:
    ollama = Fake("ollama", model="m1", fail="timeout")
    deepl = Fake("deepl")
    cache = TranslateCache(db)
    stardicts = tmp_path / "sd"
    build_stardict(stardicts / "a", "a", "A", [("bank", "банк")])
    one = Dictionaries(None, StarDictLibrary(stardicts).dicts)
    with running(TranslateService(ollama, deepl, cache, one), db) as port:
        post(port, "/api/v1/phrase", PHRASE)
    build_stardict(stardicts / "a", "a", "A", [("bank", "банк"), ("river", "река")])
    two = Dictionaries(None, StarDictLibrary(stardicts).dicts)
    with running(TranslateService(ollama, deepl, cache, two), db) as port:
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is True
    assert len(deepl.phrases) == 1


def test_load_dicts_summary(tmp_path: Path) -> None:
    root = tmp_path / "root"
    (root / "packs").mkdir(parents=True)
    shutil.copy(pack_path(FIXTURES_DIR, "en-en"), pack_path(root, "en-en"))
    dicts, summary = load_dicts(root, {"MY_READER_STARDICT_DIR": str(STARDICT_FIXTURES_DIR)})
    assert dicts.info()["en_en"] is True
    assert "2 StarDict" in summary and "Mini EN-RU: 15 статей" in summary
    _, empty = load_dicts(tmp_path / "none", {"MY_READER_STARDICT_DIR": str(tmp_path / "x")})
    assert "en-en: нет" in empty and "StarDict: нет" in empty


# --- стиль промпта (T-168) -----------------------------------------------------


def test_prompt_styles_have_different_cache_keys(tmp_path: Path, db: Path) -> None:
    cache = TranslateCache(db)
    dicts = _dicts(tmp_path)
    chat = Fake("ollama", model="m1")
    gemma = Fake("ollama", model="m1")
    gemma.prompt_style = "translategemma"
    with running(TranslateService(chat, None, cache, dicts), db) as port:
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is False
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is True
        assert call(port, "GET", "/api/v1/health")[1]["prompt"] == "chat"
    with running(TranslateService(gemma, None, cache, dicts), db) as port:
        assert call(port, "GET", "/api/v1/health")[1]["prompt"] == "translategemma"
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is False
        assert post(port, "/api/v1/phrase", PHRASE)[1]["cached"] is True
    assert len(chat.phrases) == 1 and len(gemma.phrases) == 1
    assert chat.phrases[0].articles != ()
    # translategemma: словари не ищутся
    assert gemma.phrases[0].articles == ()


def test_translategemma_cache_ignores_dictionaries(tmp_path: Path, db: Path) -> None:
    gemma = Fake("ollama", model="m1")
    gemma.prompt_style = "translategemma"
    cache = TranslateCache(db)
    stardicts = tmp_path / "sd"
    build_stardict(stardicts / "a", "a", "A", [("bank", "банк")])
    one = Dictionaries(None, StarDictLibrary(stardicts).dicts)
    with running(TranslateService(gemma, None, cache, one), db) as port:
        post(port, "/api/v1/word", {**WORD, "mode": "en-ru"})
    build_stardict(stardicts / "a", "a", "A", [("bank", "банк"), ("river", "река")])
    two = Dictionaries(None, StarDictLibrary(stardicts).dicts)
    with running(TranslateService(gemma, None, cache, two), db) as port:
        assert post(port, "/api/v1/word", {**WORD, "mode": "en-ru"})[1]["cached"] is True
    assert len(gemma.words) == 1


def test_translategemma_en_en_word_is_provider_error(db: Path) -> None:
    def handler(req: httpx.Request) -> httpx.Response:
        raise AssertionError("Ollama не должна вызываться")

    gemma = OllamaProvider(
        "http://ollama",
        "m1",
        client=httpx.Client(transport=httpx.MockTransport(handler)),
        prompt_style="translategemma",
    )
    with running(TranslateService(gemma, None, None), db) as port:
        assert post(port, "/api/v1/word", WORD) == (502, {"error": "provider_error"})


def test_from_env_prompt_style(monkeypatch: pytest.MonkeyPatch, db: Path) -> None:
    monkeypatch.delenv("OLLAMA_PROMPT", raising=False)
    config = ApiConfig.from_env(db)
    assert config.routes[("GET", "/api/v1/health")].__self__.prompt == "chat"  # type: ignore[attr-defined,index]
    monkeypatch.setenv("OLLAMA_PROMPT", "translategemma")
    config = ApiConfig.from_env(db)
    service = config.routes[("GET", "/api/v1/health")].__self__  # type: ignore[attr-defined,index]
    assert service.ollama.prompt_style == "translategemma"
    monkeypatch.setenv("OLLAMA_PROMPT", "gemma")
    with pytest.raises(ValueError, match="OLLAMA_PROMPT.*'gemma'.*chat, translategemma"):
        ApiConfig.from_env(db)


def test_serve_refuses_unknown_prompt_style(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str], tmp_path: Path
) -> None:
    monkeypatch.setenv("OLLAMA_PROMPT", "gemma")
    monkeypatch.setenv("MY_READER_STARDICT_DIR", str(tmp_path / "none"))
    code = serve_main(
        ["--dir", str(FIXTURES_DIR), "--db", str(tmp_path / "s.sqlite"), "--port", "0"]
    )
    assert code == 1
    assert "OLLAMA_PROMPT" in capsys.readouterr().err
