"""Провайдер Ollama: ``POST /api/chat``.

Стиль промпта ``chat`` — системный промпт и ответ в JSON по схеме; ``translategemma`` —
одно сообщение по шаблону TranslateGemma, ответ — только перевод (Architecture-service.md 5.2).
"""

from __future__ import annotations

import json
from typing import Any

import httpx

from translate import prompts
from translate.base import (
    BAD_RESPONSE,
    UNAVAILABLE,
    PhraseAnswer,
    PhraseRequest,
    ProviderError,
    WordAnswer,
    WordRequest,
    send,
)

DEFAULT_URL = "http://localhost:11434"
# Модель по умолчанию — небольшая (≈1,9 ГБ), хорошо держит русский и JSON. Сменить: `OLLAMA_MODEL`.
# DEFAULT_MODEL = "qwen2.5:3b"
DEFAULT_MODEL = "hf.co/mradermacher/translategemma-4b-it-GGUF:Q4_K_M"
DEFAULT_TIMEOUT = 30.0
# Окно по умолчанию у Ollama меньше: словарные разделы (до 4000 символов) в него не влезли бы.
NUM_CTX = 8192
_QUOTES = "\"'«»“”„‘’`"


class OllamaProvider:
    name = "ollama"

    def __init__(
        self,
        url: str = DEFAULT_URL,
        model: str = DEFAULT_MODEL,
        timeout: float = DEFAULT_TIMEOUT,
        client: httpx.Client | None = None,
        prompt_style: str = prompts.CHAT,
    ) -> None:
        self.url = url.rstrip("/")
        self.model = model
        self.timeout = timeout
        self.prompt_style = prompts.prompt_style(prompt_style)
        self._client = client or httpx.Client()

    def phrase(self, request: PhraseRequest) -> PhraseAnswer:
        if self.prompt_style == prompts.TRANSLATEGEMMA:
            translation = self._translate(request.text)
            return PhraseAnswer(translation=translation, note=None, base=None, provider=self.name)
        data = self._chat(prompts.phrase_messages(request), prompts.PHRASE_SCHEMA)
        translation = _text(data, "translation", required=True)
        return PhraseAnswer(
            translation=translation or "",
            note=_text(data, "note"),
            base=_text(data, "base"),
            provider=self.name,
        )

    def word(self, request: WordRequest) -> WordAnswer:
        if self.prompt_style == prompts.TRANSLATEGEMMA:
            return self._word_translategemma(request)
        data = self._chat(prompts.word_messages(request), prompts.WORD_SCHEMA)
        translation = _text(data, "translation", required=True)
        note = _text(data, "note")
        if note is not None:
            note = note[: prompts.MAX_NOTE]
        sense = data.get("sense")
        if sense is not None:
            if isinstance(sense, bool) or not isinstance(sense, int):
                raise ProviderError(BAD_RESPONSE, "sense is not an integer")
            if not 0 <= sense < len(request.senses):
                raise ProviderError(BAD_RESPONSE, "sense out of range")
        return WordAnswer(translation=translation or "", note=note, sense=sense, provider=self.name)

    def available(self) -> bool:
        """Ollama отвечает и модель есть в ``GET /api/tags``. Не бросает исключений."""
        try:
            resp = send(self._client, "GET", f"{self.url}/api/tags", timeout=self.timeout)
            if resp.status_code != 200:
                return False
            models = [m for m in resp.json().get("models", []) if isinstance(m, dict)]
        except (ProviderError, ValueError, AttributeError):
            return False
        names = {m.get("name") for m in models} | {m.get("model") for m in models}
        return self.model in names or f"{self.model}:latest" in names

    def _word_translategemma(self, request: WordRequest) -> WordAnswer:
        if request.mode == "en-en":
            # Шаблон только «English to Russian»: пусть сработает запасной путь (DeepL).
            raise ProviderError(UNAVAILABLE, "translategemma: no en-en")
        translation = self._translate(request.word)
        needle = translation.casefold()
        sense = next(
            (i for i, s in enumerate(request.senses) if needle in s.casefold()),
            None,
        )
        return WordAnswer(translation=translation, note=None, sense=sense, provider=self.name)

    def _translate(self, text: str) -> str:
        """Перевод по шаблону TranslateGemma: обрезанный текст без кавычек по краям."""
        body = {
            "model": self.model,
            "messages": prompts.translategemma_messages(text),
            "stream": False,
            "options": {"temperature": 0, "num_ctx": NUM_CTX},
        }
        content = self._post(body)
        if not isinstance(content, str):
            raise ProviderError(BAD_RESPONSE, "content is not a string")
        translation = content.strip().strip(_QUOTES).strip()
        if not translation:
            raise ProviderError(BAD_RESPONSE, "empty translation")
        return translation

    def _post(self, body: dict[str, Any]) -> Any:
        """``POST /api/chat``; возвращает ``message.content`` ответа."""
        resp = send(self._client, "POST", f"{self.url}/api/chat", json=body, timeout=self.timeout)
        if resp.status_code != 200:
            raise ProviderError(UNAVAILABLE, f"http {resp.status_code}")
        try:
            return resp.json()["message"]["content"]
        except (ValueError, KeyError, TypeError) as e:
            raise ProviderError(BAD_RESPONSE, "no message") from e

    def _chat(self, messages: list[dict[str, str]], schema: dict[str, Any]) -> dict[str, Any]:
        body = {
            "model": self.model,
            "messages": messages,
            "stream": False,
            "format": schema,
            "options": {"temperature": 0, "num_ctx": NUM_CTX},
        }
        content = self._post(body)
        try:
            data = json.loads(content)
        except (ValueError, TypeError) as e:
            raise ProviderError(BAD_RESPONSE, "not json") from e
        if not isinstance(data, dict):
            raise ProviderError(BAD_RESPONSE, "not an object")
        return data


def _text(data: dict[str, Any], key: str, *, required: bool = False) -> str | None:
    if key not in data:
        raise ProviderError(BAD_RESPONSE, f"no field {key}")
    value = data[key]
    if value is not None and not isinstance(value, str):
        raise ProviderError(BAD_RESPONSE, f"{key} is not a string")
    value = (value or "").strip()
    if not value:
        if required:
            raise ProviderError(BAD_RESPONSE, f"empty {key}")
        return None
    return value
