"""Кэш переводов в ``data/service.sqlite`` (таблица ``translate_cache``).

Ключ - sha256 от вида запроса, нормализованных полей, версии промпта и модели.
Хранятся только удачные ответы. Тексты из книг лежат здесь, на Mac пользователя.
"""

from __future__ import annotations

import hashlib
import json
import sqlite3
import threading
import time
from collections.abc import Callable
from pathlib import Path
from typing import Any

_SCHEMA = """
CREATE TABLE IF NOT EXISTS translate_cache (
    key TEXT PRIMARY KEY,
    kind TEXT NOT NULL,
    value TEXT NOT NULL,
    ts REAL NOT NULL
)
"""


def make_key(*parts: object) -> str:
    """sha256 от JSON списка частей: порядок и типы частей входят в ключ."""
    raw = json.dumps(parts, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


class TranslateCache:
    """Потокобезопасный кэш; соединение открывается на каждую операцию."""

    def __init__(self, db_path: Path) -> None:
        self.db_path = db_path
        self._lock = threading.Lock()
        db_path.parent.mkdir(parents=True, exist_ok=True)
        self._run(lambda con: con.execute(_SCHEMA))

    def _run(self, fn: Callable[[sqlite3.Connection], Any]) -> Any:
        with self._lock:
            con = sqlite3.connect(self.db_path, timeout=5)
            try:
                with con:
                    return fn(con)
            finally:
                con.close()

    def get(self, key: str) -> dict | None:
        row = self._run(
            lambda con: con.execute(
                "SELECT value FROM translate_cache WHERE key = ?", (key,)
            ).fetchone()
        )
        return None if row is None else json.loads(row[0])

    def put(self, key: str, kind: str, value: dict) -> None:
        self._run(
            lambda con: con.execute(
                "INSERT OR REPLACE INTO translate_cache (key, kind, value, ts) VALUES (?, ?, ?, ?)",
                (key, kind, json.dumps(value, ensure_ascii=False), time.time()),
            )
        )

    def clear(self) -> int:
        """Удаляет все записи, возвращает их число."""
        return self._run(lambda con: con.execute("DELETE FROM translate_cache").rowcount)


def clear_cache(db_path: Path) -> int:
    """``python -m serve cache clear``: 0, если базы нет."""
    if not db_path.is_file():
        return 0
    return TranslateCache(db_path).clear()
