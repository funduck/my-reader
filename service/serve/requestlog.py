"""Журнал онлайн-запросов в ``data/service.sqlite`` и сводка ``python -m serve stats``.

В журнале только метаданные: время, путь, HTTP-код, провайдер, из кэша ли, длительность.
Тел запросов, текстов книг и токена здесь нет.
"""

from __future__ import annotations

import sqlite3
import threading
import time
from pathlib import Path

_SCHEMA = """
CREATE TABLE IF NOT EXISTS request_log (
    id INTEGER PRIMARY KEY,
    ts REAL NOT NULL,
    path TEXT NOT NULL,
    status INTEGER NOT NULL,
    provider TEXT,
    cached INTEGER NOT NULL DEFAULT 0,
    duration_ms REAL NOT NULL
)
"""
_MAX_PATH = 200


class RequestLog:
    """Потокобезопасная запись в журнал; соединение открывается на каждую запись."""

    def __init__(self, db_path: Path) -> None:
        self.db_path = db_path
        self._lock = threading.Lock()
        db_path.parent.mkdir(parents=True, exist_ok=True)
        con = self._connect()
        try:
            with con:
                con.execute(_SCHEMA)
        finally:
            con.close()

    def _connect(self) -> sqlite3.Connection:
        return sqlite3.connect(self.db_path, timeout=5)

    def add(
        self,
        path: str,
        status: int,
        duration_ms: float,
        provider: str | None = None,
        cached: bool = False,
        ts: float | None = None,
    ) -> None:
        with self._lock:
            con = self._connect()
            try:
                with con:
                    con.execute(
                        "INSERT INTO request_log (ts, path, status, provider, cached, duration_ms)"
                        " VALUES (?, ?, ?, ?, ?, ?)",
                        (
                            time.time() if ts is None else ts,
                            path[:_MAX_PATH],
                            status,
                            provider,
                            int(cached),
                            duration_ms,
                        ),
                    )
            finally:
                con.close()


def format_stats(db_path: Path) -> str:
    """Сводка по дням и путям: запросов, доля кэша, ошибок (код >= 400), средняя длительность."""
    if not db_path.is_file():
        return f"нет журнала: {db_path}"
    con = sqlite3.connect(db_path)
    try:
        rows = con.execute(
            "SELECT date(ts, 'unixepoch', 'localtime') AS day, path, COUNT(*),"
            " SUM(cached), SUM(status >= 400), AVG(duration_ms)"
            " FROM request_log GROUP BY day, path ORDER BY day, path"
        ).fetchall()
    except sqlite3.OperationalError:
        return f"нет журнала: {db_path}"
    finally:
        con.close()
    if not rows:
        return "запросов нет"
    lines = [f"{'день':<11}{'путь':<24}{'всего':>7}{'кэш':>7}{'ошибок':>8}{'мс':>8}"]
    for day, path, total, cached, errors, avg in rows:
        share = f"{100 * cached // total}%"
        lines.append(f"{day:<11}{path:<24}{total:>7}{share:>7}{errors:>8}{avg:>8.0f}")
    return "\n".join(lines)
