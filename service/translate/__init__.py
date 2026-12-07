"""Провайдеры онлайн-перевода сервиса: Ollama (LLM) и DeepL. Не зависит от ``serve/``."""

from translate.base import (
    PhraseAnswer,
    PhraseRequest,
    ProviderError,
    TranslateProvider,
    WordAnswer,
    WordRequest,
)
from translate.deepl import DeepLProvider
from translate.ollama import DEFAULT_MODEL, DEFAULT_URL, OllamaProvider
from translate.prompts import PROMPT_VERSION

__all__ = [
    "DEFAULT_MODEL",
    "DEFAULT_URL",
    "PROMPT_VERSION",
    "DeepLProvider",
    "OllamaProvider",
    "PhraseAnswer",
    "PhraseRequest",
    "ProviderError",
    "TranslateProvider",
    "WordAnswer",
    "WordRequest",
]
