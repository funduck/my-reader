"""Маршруты ``POST /api/v1/phrase``, ``POST /api/v1/word`` и настоящий ``health``.

Контракт - docs/Architecture-service.md, разделы 5.2-5.5. Провайдеры и кэш передаются
при сборке (``TranslateService``), поэтому тесты подставляют фейки без сети.
"""

from __future__ import annotations

import logging
import os
from collections.abc import Callable, Mapping
from dataclasses import asdict, replace
from pathlib import Path
from typing import Any

from build.schema import normalize_key
from dicts import Article, Dictionaries, PackDictionary, StarDictLibrary
from dicts.lookup import DEFAULT_STARDICT_DIR, STARDICT_ENV
from serve.api import Handler, Reply
from serve.cache import TranslateCache, make_key
from translate import (
    CHAT,
    DEFAULT_MODEL,
    DEFAULT_URL,
    PROMPT_VERSION,
    TRANSLATEGEMMA,
    DeepLProvider,
    OllamaProvider,
    PhraseRequest,
    ProviderError,
    TranslateProvider,
    WordRequest,
    prompt_style,
)

_log = logging.getLogger("serve.translate")

MAX_TEXT = 500
MAX_SENTENCE = 1000
MAX_CONTEXT = 2000
MAX_WORD = 100
MAX_LEMMA = 100
MAX_SENSES = 30
MAX_SENSE = 300
PHRASE_MODES = ("en-ru",)
WORD_MODES = ("en-ru", "en-en")

_BAD = Reply(400, {"error": "bad_request"})
_TOO_LONG = Reply(413, {"error": "too_long"})


class _Invalid(Exception):
    def __init__(self, reply: Reply) -> None:
        super().__init__(reply.body["error"])
        self.reply = reply


def _string(body: dict, name: str, limit: int, required: bool) -> str | None:
    """Строка после обрезки. Нет/пусто у обязательного - 400, длиннее ``limit`` - 413."""
    value = body.get(name)
    if value is None:
        if required:
            raise _Invalid(_BAD)
        return None
    if not isinstance(value, str):
        raise _Invalid(_BAD)
    value = value.strip()
    if required and not value:
        raise _Invalid(_BAD)
    if len(value) > limit:
        raise _Invalid(_TOO_LONG)
    return value


def _mode(body: dict, allowed: tuple[str, ...]) -> str:
    mode = body.get("mode", "en-ru")
    if mode not in allowed:
        raise _Invalid(_BAD)
    return mode


def _senses(body: dict) -> tuple[str, ...]:
    value = body.get("senses")
    if value is None:
        return ()
    if not isinstance(value, list) or not all(isinstance(s, str) for s in value):
        raise _Invalid(_BAD)
    if len(value) > MAX_SENSES or any(len(s) > MAX_SENSE for s in value):
        raise _Invalid(_TOO_LONG)
    return tuple(value)


def _collapse(text: str) -> str:
    return " ".join(text.split())


def _model_of(provider: TranslateProvider) -> str:
    return str(getattr(provider, "model", None) or provider.name)


class TranslateService:
    """Цепочки провайдеров, кэш и обработчики маршрутов."""

    def __init__(
        self,
        ollama: TranslateProvider | None = None,
        deepl: TranslateProvider | None = None,
        cache: TranslateCache | None = None,
        dicts: Dictionaries | None = None,
    ) -> None:
        self.ollama = ollama
        self.deepl = deepl
        self.cache = cache
        self.dicts = dicts
        self.phrase_chain = [p for p in (ollama, deepl) if p is not None]
        self.word_chain = [p for p in (ollama,) if p is not None]
        #: Стиль промпта Ollama (5.2); у фейков без атрибута — ``chat``.
        self.prompt = str(getattr(ollama, "prompt_style", None) or CHAT)

    def routes(self) -> dict[tuple[str, str], Handler]:
        return {
            ("GET", "/api/v1/health"): self.health,
            ("POST", "/api/v1/phrase"): self.phrase,
            ("POST", "/api/v1/word"): self.word,
        }

    def health(self, _body: dict) -> tuple[int, dict]:
        ollama = False
        if self.ollama is not None:
            try:
                ollama = bool(self.ollama.available())
            except Exception:
                _log.warning("ollama: available() упал", exc_info=True)
        info: dict[str, Any] = {
            "ok": True,
            "providers": {"ollama": ollama, "deepl": self.deepl is not None},
            "prompt": self.prompt,
        }
        info["dicts"] = (
            self.dicts.info() if self.dicts is not None else {"en_en": False, "stardict": []}
        )
        return 200, info

    def phrase(self, body: dict) -> Reply:
        try:
            text = _string(body, "text", MAX_TEXT, True)
            sentence = _string(body, "sentence", MAX_SENTENCE, False) or ""
            context = _string(body, "context", MAX_CONTEXT, False) or None
            mode = _mode(body, PHRASE_MODES)
        except _Invalid as e:
            return e.reply
        assert text is not None
        plain = PhraseRequest(text=text, sentence=sentence, mode=mode, context=context)
        request = replace(plain, articles=self._find(lambda d: d.for_phrase(text)))
        fields = [normalize_key(text), _collapse(sentence), mode, _collapse(context or "")]
        return self._answer(
            "phrase",
            fields,
            self.phrase_chain,
            lambda p: p.phrase(plain if p is self.deepl else request),
            ("base",),
        )

    def word(self, body: dict) -> Reply:
        try:
            word = _string(body, "word", MAX_WORD, True)
            lemma = _string(body, "lemma", MAX_LEMMA, False) or None
            sentence = _string(body, "sentence", MAX_SENTENCE, True)
            context = _string(body, "context", MAX_CONTEXT, False) or None
            senses = _senses(body)
            mode = _mode(body, WORD_MODES)
        except _Invalid as e:
            return e.reply
        assert word is not None and sentence is not None
        request = WordRequest(
            word=word,
            sentence=sentence,
            lemma=lemma,
            senses=senses,
            mode=mode,
            articles=self._find(lambda d: d.for_word(word, lemma)),
            context=context,
        )
        fields = [
            normalize_key(word),
            normalize_key(lemma) if lemma else "",
            _collapse(sentence),
            [_collapse(s) for s in senses],
            mode,
            _collapse(context or ""),
        ]
        return self._answer("word", fields, self.word_chain, lambda p: p.word(request), ("sense",))

    def _find(self, search: Callable[[Dictionaries], list[Article]]) -> tuple[Article, ...]:
        """Статьи словарей сервиса; сбой поиска не должен ронять перевод.

        В стиле ``translategemma`` словари модели не нужны и не ищутся.
        """
        if self.dicts is None or self.prompt == TRANSLATEGEMMA:
            return ()
        try:
            return tuple(search(self.dicts))
        except Exception:
            _log.warning("словари: поиск упал", exc_info=True)
            return ()

    def _key(self, kind: str, fields: list[Any], provider: TranslateProvider) -> str:
        # DeepL словари не получает, поэтому его ответы от словарей не зависят;
        # в стиле translategemma их не получает и Ollama.
        if provider is self.deepl:
            return make_key(kind, fields, PROMPT_VERSION, _model_of(provider), "")
        fingerprint = ""
        if self.dicts is not None and self.prompt != TRANSLATEGEMMA:
            fingerprint = self.dicts.fingerprint()
        return make_key(kind, fields, PROMPT_VERSION, _model_of(provider), fingerprint, self.prompt)

    def _answer(
        self,
        kind: str,
        fields: list[Any],
        chain: list[TranslateProvider],
        call: Callable[[TranslateProvider], Any],
        extra: tuple[str, ...],
    ) -> Reply:
        keys = {p.name: self._key(kind, fields, p) for p in chain}
        codes: list[str] = []
        for provider in chain:
            # Кэш следующего провайдера смотрим, только если предыдущий упал:
            # ответ DeepL из кэша не закрывает Ollama.
            if self.cache is not None:
                hit = self.cache.get(keys[provider.name])
                if hit is not None:
                    return Reply(200, {**hit, "cached": True}, hit.get("provider"), True)
            try:
                answer = call(provider)
            except ProviderError as e:
                _log.warning("провайдер %s: %s", provider.name, e.code)
                codes.append(e.code)
                continue
            except Exception:
                _log.warning("провайдер %s: необработанный сбой", provider.name, exc_info=True)
                codes.append("bad_response")
                continue
            data = asdict(answer)
            payload = {"translation": data["translation"], "note": data["note"]}
            payload.update({name: data[name] for name in extra})
            payload["provider"] = provider.name
            if self.cache is not None:
                self.cache.put(keys[provider.name], kind, payload)
            return Reply(200, {**payload, "cached": False}, provider.name, False)
        if codes and all(c == "timeout" for c in codes):
            return Reply(504, {"error": "provider_timeout"})
        return Reply(502, {"error": "provider_error"})


def load_dicts(root: Path, environ: Mapping[str, str] | None = None) -> tuple[Dictionaries, str]:
    """Словари сервиса и строка для консоли: сколько загружено (как ``service_dicts_from_env``)."""
    env = os.environ if environ is None else environ
    library = StarDictLibrary(Path(env.get(STARDICT_ENV) or DEFAULT_STARDICT_DIR))
    pack = PackDictionary(Path(root))
    dicts = Dictionaries(pack, library.dicts)
    parts = [f"en-en: {pack.version}" if dicts.info()["en_en"] else "en-en: нет"]
    parts += [f"StarDict {d.name}: {len(d)} статей" for d in library.dicts]
    if not library.dicts:
        parts.append("StarDict: нет")
    return dicts, f"словари: {len(library.dicts)} StarDict; " + "; ".join(parts)


def service_from_env(db_path: Path | None, dicts: Dictionaries | None = None) -> TranslateService:
    """Провайдеры из ``OLLAMA_URL``, ``OLLAMA_MODEL``, ``OLLAMA_PROMPT``, ``DEEPL_API_KEY``.

    Читаются при старте; неизвестный ``OLLAMA_PROMPT`` — ``ValueError``.
    """
    ollama = OllamaProvider(
        url=os.environ.get("OLLAMA_URL") or DEFAULT_URL,
        model=os.environ.get("OLLAMA_MODEL") or DEFAULT_MODEL,
        prompt_style=prompt_style(os.environ.get("OLLAMA_PROMPT")),
    )
    key = os.environ.get("DEEPL_API_KEY", "").strip()
    deepl = DeepLProvider(key) if key else None
    return TranslateService(ollama, deepl, TranslateCache(db_path) if db_path else None, dicts)
