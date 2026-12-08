"""Общий интерфейс провайдеров перевода: запросы, ответы, ошибка."""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Protocol

import httpx

from dicts import Article

TIMEOUT = "timeout"
NETWORK = "network"
BAD_RESPONSE = "bad_response"
UNAVAILABLE = "unavailable"
ERROR_CODES = (TIMEOUT, NETWORK, BAD_RESPONSE, UNAVAILABLE)


class ProviderError(Exception):
    """Сбой провайдера. ``code``: ``timeout``, ``network``, ``bad_response`` или ``unavailable``."""

    def __init__(self, code: str, detail: str = "") -> None:
        super().__init__(f"{code}: {detail}" if detail else code)
        self.code = code
        self.detail = detail


@dataclass(frozen=True)
class PhraseRequest:
    text: str
    sentence: str = ""
    mode: str = "en-ru"
    articles: tuple[Article, ...] = ()
    #: Отрывок вокруг ``sentence`` (Architecture-service.md 5.3, «Контекст») или ``None``.
    context: str | None = None


@dataclass(frozen=True)
class PhraseAnswer:
    translation: str
    note: str | None
    base: str | None
    provider: str


@dataclass(frozen=True)
class WordRequest:
    word: str
    sentence: str
    lemma: str | None = None
    senses: tuple[str, ...] = field(default_factory=tuple)
    mode: str = "en-ru"
    articles: tuple[Article, ...] = ()
    context: str | None = None


@dataclass(frozen=True)
class WordAnswer:
    translation: str
    note: str | None
    sense: int | None
    provider: str


class TranslateProvider(Protocol):
    name: str

    def phrase(self, request: PhraseRequest) -> PhraseAnswer: ...

    def word(self, request: WordRequest) -> WordAnswer: ...

    def available(self) -> bool: ...


def send(client: httpx.Client, method: str, url: str, **kwargs: Any) -> httpx.Response:
    """Запрос с переводом ошибок httpx в ``ProviderError`` (``timeout``/``network``)."""
    try:
        return client.request(method, url, **kwargs)
    except httpx.TimeoutException as e:
        raise ProviderError(TIMEOUT, type(e).__name__) from e
    except httpx.HTTPError as e:
        raise ProviderError(NETWORK, type(e).__name__) from e
