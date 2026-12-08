"""Провайдер DeepL (только фразы): тот же запрос, что в приложении (`lookup_deepl`)."""

from __future__ import annotations

import httpx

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

FREE_URL = "https://api-free.deepl.com/v2/translate"
PRO_URL = "https://api.deepl.com/v2/translate"


class DeepLProvider:
    name = "deepl"

    def __init__(
        self, api_key: str, timeout: float = 10.0, client: httpx.Client | None = None
    ) -> None:
        if not api_key or not api_key.strip():
            raise ValueError("DeepL: нужен ключ API (DEEPL_API_KEY)")
        self._key = api_key.strip()
        self.timeout = timeout
        self._client = client or httpx.Client()

    @property
    def url(self) -> str:
        return FREE_URL if self._key.endswith(":fx") else PRO_URL

    def phrase(self, request: PhraseRequest) -> PhraseAnswer:
        body: dict[str, object] = {
            "text": [request.text],
            "source_lang": "EN",
            "target_lang": "RU",
        }
        context = request.context or request.sentence
        if context:
            body["context"] = context
        resp = send(
            self._client,
            "POST",
            self.url,
            json=body,
            headers={"Authorization": f"DeepL-Auth-Key {self._key}"},
            timeout=self.timeout,
        )
        if resp.status_code != 200:
            # Ключ в сообщение не попадает: только код ответа.
            raise ProviderError(UNAVAILABLE, f"http {resp.status_code}")
        try:
            translation = resp.json()["translations"][0]["text"]
        except (ValueError, KeyError, IndexError, TypeError) as e:
            raise ProviderError(BAD_RESPONSE, "unexpected body") from e
        if not isinstance(translation, str) or not translation.strip():
            raise ProviderError(BAD_RESPONSE, "empty translation")
        return PhraseAnswer(translation.strip(), None, None, self.name)

    def word(self, request: WordRequest) -> WordAnswer:
        raise ProviderError(UNAVAILABLE, "deepl translates phrases only")

    def available(self) -> bool:
        """Ключ задан (иначе конструктор не пропустит); сеть не проверяется."""
        return True
