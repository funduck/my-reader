from __future__ import annotations

import json

import httpx
import pytest

from translate import (
    DeepLProvider,
    OllamaProvider,
    PhraseRequest,
    ProviderError,
    WordRequest,
)
from translate.cases import load_cases
from translate.prompts import PHRASE_SCHEMA, PROMPT_VERSION, WORD_SCHEMA


def _client(handler) -> httpx.Client:
    return httpx.Client(transport=httpx.MockTransport(handler))


def _chat_reply(content) -> httpx.Response:
    text = content if isinstance(content, str) else json.dumps(content)
    return httpx.Response(200, json={"message": {"role": "assistant", "content": text}})


def _ollama(handler, **kw) -> OllamaProvider:
    return OllamaProvider("http://ollama:11434/", "m:1", client=_client(handler), **kw)


WORD = WordRequest("bank", "They sat on the bank of the river.", senses=("банк", "берег"))


def test_ollama_request_body() -> None:
    seen: dict = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["url"] = str(req.url)
        seen["body"] = json.loads(req.content)
        return _chat_reply({"translation": "берег", "note": None, "sense": 1})

    _ollama(handler).word(WORD)
    body = seen["body"]
    assert seen["url"] == "http://ollama:11434/api/chat"
    assert body["model"] == "m:1"
    assert body["stream"] is False
    assert body["format"] == WORD_SCHEMA
    assert body["options"]["temperature"] == 0
    assert body["options"]["num_ctx"] == 8192
    prompt = "\n".join(m["content"] for m in body["messages"])
    assert "They sat on the bank of the river." in prompt
    assert "0: банк" in prompt and "1: берег" in prompt


def test_ollama_phrase_request_and_answer() -> None:
    seen: dict = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["body"] = json.loads(req.content)
        return _chat_reply({"translation": "бросил", "note": " give up ", "base": "give up"})

    answer = _ollama(handler).phrase(PhraseRequest("gave it up", "He gave it up."))
    assert (answer.translation, answer.note, answer.base, answer.provider) == (
        "бросил",
        "give up",
        "give up",
        "ollama",
    )
    assert seen["body"]["format"] == PHRASE_SCHEMA
    prompt = "\n".join(m["content"] for m in seen["body"]["messages"])
    assert "gave it up" in prompt and "He gave it up." in prompt


def test_ollama_word_answer() -> None:
    p = _ollama(lambda r: _chat_reply({"translation": "берег", "note": "у реки", "sense": 1}))
    answer = p.word(WORD)
    assert (answer.translation, answer.note, answer.sense, answer.provider) == (
        "берег",
        "у реки",
        1,
        "ollama",
    )


def test_ollama_word_null_sense_and_note() -> None:
    p = _ollama(lambda r: _chat_reply({"translation": "своё", "note": "", "sense": None}))
    answer = p.word(WORD)
    assert answer.sense is None and answer.note is None


@pytest.mark.parametrize(
    "content",
    [
        "это не json",
        "[1, 2]",
        {"note": None, "sense": 0},
        {"translation": "", "note": None, "sense": 0},
        {"translation": "  ", "note": None, "sense": 0},
        {"translation": "x", "note": None, "sense": 2},
        {"translation": "x", "note": None, "sense": -1},
        {"translation": "x", "note": None, "sense": "1"},
        {"translation": "x", "note": None, "sense": True},
        {"translation": 5, "note": None, "sense": 0},
    ],
)
def test_ollama_word_bad_response(content) -> None:
    with pytest.raises(ProviderError) as e:
        _ollama(lambda r: _chat_reply(content)).word(WORD)
    assert e.value.code == "bad_response"


def test_ollama_sense_with_empty_senses_is_bad() -> None:
    p = _ollama(lambda r: _chat_reply({"translation": "x", "note": None, "sense": 0}))
    with pytest.raises(ProviderError) as e:
        p.word(WordRequest("bank", "s"))
    assert e.value.code == "bad_response"


def test_ollama_phrase_bad_response() -> None:
    p = _ollama(lambda r: _chat_reply({"translation": "", "note": None, "base": None}))
    with pytest.raises(ProviderError) as e:
        p.phrase(PhraseRequest("x"))
    assert e.value.code == "bad_response"


def test_ollama_body_without_message_is_bad() -> None:
    p = _ollama(lambda r: httpx.Response(200, json={"oops": 1}))
    with pytest.raises(ProviderError) as e:
        p.phrase(PhraseRequest("x"))
    assert e.value.code == "bad_response"


def test_ollama_http_error_is_unavailable() -> None:
    p = _ollama(lambda r: httpx.Response(500))
    with pytest.raises(ProviderError) as e:
        p.phrase(PhraseRequest("x"))
    assert e.value.code == "unavailable"


def test_ollama_timeout() -> None:
    def handler(req: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("slow", request=req)

    with pytest.raises(ProviderError) as e:
        _ollama(handler).phrase(PhraseRequest("x"))
    assert e.value.code == "timeout"


def test_ollama_connection_refused() -> None:
    def handler(req: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("refused", request=req)

    with pytest.raises(ProviderError) as e:
        _ollama(handler).word(WORD)
    assert e.value.code == "network"


def test_ollama_available() -> None:
    def tags(models):
        return lambda r: httpx.Response(200, json={"models": models})

    assert _ollama(tags([{"name": "m:1", "model": "m:1"}])).available()
    assert not _ollama(tags([{"name": "other:2"}])).available()
    assert not _ollama(lambda r: httpx.Response(500)).available()

    def refused(req: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("refused", request=req)

    assert not _ollama(refused).available()


def test_ollama_available_latest_tag() -> None:
    p = OllamaProvider(
        "http://o",
        "llama3",
        client=_client(lambda r: httpx.Response(200, json={"models": [{"name": "llama3:latest"}]})),
    )
    assert p.available()


def test_prompt_version_is_set() -> None:
    assert PROMPT_VERSION == "3"


def _deepl(handler, key="abc:fx") -> DeepLProvider:
    return DeepLProvider(key, client=_client(handler))


def test_deepl_free_key_request() -> None:
    seen: dict = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["url"] = str(req.url)
        seen["auth"] = req.headers["Authorization"]
        seen["body"] = json.loads(req.content)
        return httpx.Response(200, json={"translations": [{"text": " бросил "}]})

    answer = _deepl(handler).phrase(PhraseRequest("gave it up", "He gave it up."))
    assert seen["url"] == "https://api-free.deepl.com/v2/translate"
    assert seen["auth"] == "DeepL-Auth-Key abc:fx"
    assert seen["body"] == {
        "text": ["gave it up"],
        "source_lang": "EN",
        "target_lang": "RU",
        "context": "He gave it up.",
    }
    assert (answer.translation, answer.note, answer.base, answer.provider) == (
        "бросил",
        None,
        None,
        "deepl",
    )


def test_deepl_pro_key_and_no_context() -> None:
    seen: dict = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["url"] = str(req.url)
        seen["body"] = json.loads(req.content)
        return httpx.Response(200, json={"translations": [{"text": "x"}]})

    _deepl(handler, key="abc").phrase(PhraseRequest("x"))
    assert seen["url"] == "https://api.deepl.com/v2/translate"
    assert "context" not in seen["body"]


def test_deepl_context_replaces_sentence() -> None:
    seen: dict = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["body"] = json.loads(req.content)
        return httpx.Response(200, json={"translations": [{"text": "x"}]})

    _deepl(handler).phrase(
        PhraseRequest("it", "He gave it up.", context="A passage. He gave it up.")
    )
    assert seen["body"]["context"] == "A passage. He gave it up."


@pytest.mark.parametrize("status", [403, 429, 456, 500, 503])
def test_deepl_http_errors(status: int) -> None:
    with pytest.raises(ProviderError) as e:
        _deepl(lambda r: httpx.Response(status)).phrase(PhraseRequest("x"))
    assert e.value.code == "unavailable"
    assert "abc" not in str(e.value)


def test_deepl_bad_body() -> None:
    for resp in (
        httpx.Response(200, json={"translations": []}),
        httpx.Response(200, json={"translations": [{"text": ""}]}),
        httpx.Response(200, text="not json"),
    ):
        with pytest.raises(ProviderError) as e:
            _deepl(lambda r, resp=resp: resp).phrase(PhraseRequest("x"))
        assert e.value.code == "bad_response"


def test_deepl_timeout_and_network() -> None:
    def slow(req: httpx.Request) -> httpx.Response:
        raise httpx.ConnectTimeout("slow", request=req)

    def down(req: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("down", request=req)

    with pytest.raises(ProviderError) as e:
        _deepl(slow).phrase(PhraseRequest("x"))
    assert e.value.code == "timeout"
    with pytest.raises(ProviderError) as e:
        _deepl(down).phrase(PhraseRequest("x"))
    assert e.value.code == "network"


def test_deepl_word_is_unavailable() -> None:
    with pytest.raises(ProviderError) as e:
        _deepl(lambda r: httpx.Response(200)).word(WORD)
    assert e.value.code == "unavailable"


def test_deepl_requires_key() -> None:
    with pytest.raises(ValueError):
        DeepLProvider("")
    with pytest.raises(ValueError):
        DeepLProvider("  ")


def test_cases_json() -> None:
    cases = load_cases()
    assert 10 <= len(cases) <= 25
    assert sum(1 for c in cases if c.get("context")) >= 2
    kinds = {c["kind"] for c in cases}
    assert kinds == {"word", "phrase"}
    for c in cases:
        if c["kind"] == "word":
            exp = c["expected_sense"]
            assert exp is None or 0 <= exp < len(c["senses"])
