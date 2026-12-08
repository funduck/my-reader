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
from translate.prompts import CHAT, PROMPT_STYLES, PROMPT_VERSION, TRANSLATEGEMMA, prompt_style

__all__ = [
    "CHAT",
    "PROMPT_STYLES",
    "TRANSLATEGEMMA",
    "prompt_style",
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
