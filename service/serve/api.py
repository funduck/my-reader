"""Онлайн-API ``/api/v1/*``: токен, лимит, таблица маршрутов, ошибки, журнал.

Контракт — docs/Architecture-service.md, раздел 5. Только stdlib.

Маршрут — функция ``(body: dict) -> (status, dict)`` либо ``-> Reply`` (если нужно указать
провайдера или «ответ из кэша, в лимит не считать»). Маршруты добавляют в ``ROUTES``
(``(метод, путь) -> обработчик``); ``serve.translate_api`` так подключает ``/phrase`` и ``/word``.
"""

from __future__ import annotations

import contextlib
import hmac
import json
import logging
import os
import threading
import time
from collections import deque
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import TYPE_CHECKING, NamedTuple

from serve.requestlog import RequestLog

if TYPE_CHECKING:
    from dicts import Dictionaries

_log = logging.getLogger("serve.api")

API_PREFIX = "/api/v1/"
MAX_BODY = 64 * 1024
DEFAULT_RATE_LIMIT = 60
RATE_WINDOW = 60.0


class Reply(NamedTuple):
    """Ответ обработчика с пометками для журнала и лимита."""

    status: int
    body: dict
    provider: str | None = None
    cached: bool = False  # из кэша: в лимит не считается, в журнале cached=1


Handler = Callable[[dict], "tuple[int, dict] | Reply"]


def health(_body: dict) -> tuple[int, dict]:
    # Без провайдеров (тесты, сборка без базы); настоящий health - serve.translate_api.
    return 200, {"ok": True, "providers": {"ollama": False, "deepl": False}}


ROUTES: dict[tuple[str, str], Handler] = {
    ("GET", "/api/v1/health"): health,
}


@dataclass
class ApiConfig:
    token: str | None = None
    rate_limit: int = DEFAULT_RATE_LIMIT
    log: RequestLog | None = None
    clock: Callable[[], float] = time.monotonic
    routes: dict[tuple[str, str], Handler] | None = None  # None - ROUTES

    @classmethod
    def from_env(cls, db_path: Path | None = None, dicts: Dictionaries | None = None) -> ApiConfig:
        """Токен и лимит читаются один раз, при старте."""
        try:
            limit = int(os.environ.get("MY_READER_RATE_LIMIT", ""))
        except ValueError:
            limit = DEFAULT_RATE_LIMIT
        routes = None
        if db_path:
            from serve.translate_api import service_from_env  # цикл: translate_api берёт Reply

            routes = service_from_env(db_path, dicts).routes()
        return cls(
            token=os.environ.get("MY_READER_TOKEN") or None,
            rate_limit=limit,
            log=RequestLog(db_path) if db_path else None,
            routes=routes,
        )


class RateLimiter:
    """Скользящее окно в минуту. ``hit`` занимает слот, ``release`` его возвращает."""

    def __init__(self, limit: int, clock: Callable[[], float]) -> None:
        self.limit = limit
        self._clock = clock
        self._hits: deque[float] = deque()
        self._lock = threading.Lock()

    def hit(self) -> float | None:
        """Слот (метка времени) или ``None``, если лимит исчерпан."""
        now = self._clock()
        with self._lock:
            while self._hits and now - self._hits[0] >= RATE_WINDOW:
                self._hits.popleft()
            if len(self._hits) >= self.limit:
                return None
            self._hits.append(now)
            return now

    def release(self, slot: float) -> None:
        with self._lock, contextlib.suppress(ValueError):
            self._hits.remove(slot)


class ApiResult(NamedTuple):
    status: int
    body: dict
    provider: str | None = None
    cached: bool = False


def error(status: int, code: str) -> ApiResult:
    return ApiResult(status, {"error": code})


class Api:
    """Не знает про HTTP: ``handle`` принимает метод, путь, заголовок и функцию чтения тела."""

    def __init__(self, config: ApiConfig) -> None:
        self.config = config
        self.limiter = RateLimiter(config.rate_limit, config.clock)

    @property
    def routes(self) -> dict[tuple[str, str], Handler]:
        return ROUTES if self.config.routes is None else self.config.routes

    def check_access(self, authorization: str) -> ApiResult | None:
        """``None`` - доступ есть, иначе ответ 503/401."""
        token = self.config.token
        if not token:
            return error(503, "api_disabled")
        scheme, _, given = authorization.partition(" ")
        if scheme.lower() != "bearer" or not hmac.compare_digest(
            given.strip().encode(), token.encode()
        ):
            return error(401, "bad_token")
        return None

    def handle(
        self, method: str, path: str, authorization: str, read_body: Callable[[], bytes | None]
    ) -> ApiResult:
        """``read_body`` возвращает тело или ``None``, если оно длиннее ``MAX_BODY``."""
        started = time.perf_counter()
        result = self._handle(method, path, authorization, read_body)
        if self.config.log is not None:
            try:
                self.config.log.add(
                    path,
                    result.status,
                    (time.perf_counter() - started) * 1000,
                    result.provider,
                    result.cached,
                )
            except Exception:
                _log.exception("не удалось записать журнал запросов")
        return result

    def _handle(
        self, method: str, path: str, authorization: str, read_body: Callable[[], bytes | None]
    ) -> ApiResult:
        denied = self.check_access(authorization)
        if denied:
            return denied
        slot = self.limiter.hit()
        if slot is None:
            return error(429, "rate_limit")
        handler = self.routes.get((method, path))
        if handler is None:
            return error(404, "not_found")
        body: dict = {}
        if method == "POST":
            raw = read_body()
            if raw is None:
                return error(413, "too_long")
            try:
                parsed = json.loads(raw.decode("utf-8"))
            except ValueError:  # включая UnicodeDecodeError
                return error(400, "bad_request")
            if not isinstance(parsed, dict):
                return error(400, "bad_request")
            body = parsed
        try:
            reply = handler(body)
        except Exception:
            _log.exception("ошибка в обработчике %s %s", method, path)
            return error(500, "internal")
        if not isinstance(reply, Reply):
            reply = Reply(*reply)
        if reply.cached:
            self.limiter.release(slot)
        return ApiResult(reply.status, reply.body, reply.provider, reply.cached)
