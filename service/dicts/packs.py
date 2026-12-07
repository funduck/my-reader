"""Пакеты en-en и en-forms из корня раздачи: статьи Wiktionary и леммы."""

from __future__ import annotations

import logging
import sqlite3
import threading
from pathlib import Path

from build.schema import SCHEMA_VERSION, VERSION_RE

from .article import Article

log = logging.getLogger(__name__)

#: Название словаря en-en в `Article.source` и в промпте.
EN_EN_SOURCE = "Wiktionary (English)"


def _version_sort_key(version: str) -> tuple[int, int]:
    date, _, build = version.partition(".")
    return int(date), int(build or 0)


def newest_pack(root: Path, pack_id: str) -> tuple[Path, str] | None:
    """Новейший ``packs/<pack_id>-<версия>.sqlite`` из корня раздачи: (путь, версия)."""
    found: list[tuple[tuple[int, int], Path, str]] = []
    for path in (root / "packs").glob(f"{pack_id}-*.sqlite"):
        version = path.stem[len(pack_id) + 1 :]
        if VERSION_RE.match(version):
            found.append((_version_sort_key(version), path, version))
    if not found:
        return None
    _, path, version = max(found, key=lambda item: item[0])
    return path, version


class _ReadOnlyDb:
    """Соединение SQLite только на чтение; один замок на запросы из разных потоков."""

    def __init__(self, path: Path) -> None:
        self._lock = threading.Lock()
        self._con = sqlite3.connect(
            f"{path.resolve().as_uri()}?mode=ro", uri=True, check_same_thread=False
        )
        version = self._con.execute("PRAGMA user_version").fetchone()[0]
        if version != SCHEMA_VERSION:
            self._con.close()
            raise ValueError(f"неизвестная схема пакета: user_version={version}")

    def query(self, sql: str, params: tuple = ()) -> list[tuple]:
        with self._lock:
            return self._con.execute(sql, params).fetchall()

    def close(self) -> None:
        with self._lock:
            self._con.close()


class PackDictionary:
    """Новейшие ``en-en`` и ``en-forms`` из корня раздачи, только чтение.

    Нет пакета или он не открылся — соответствующая часть выключена, исключений нет:
    ``available`` ложно без en-en, ``lemmas`` возвращает ``[]`` без en-forms.
    """

    def __init__(self, root: Path) -> None:
        root = Path(root)
        self._en_en, self.version = self._open(root, "en-en")
        self._forms, self.forms_version = self._open(root, "en-forms")

    @staticmethod
    def _open(root: Path, pack_id: str) -> tuple[_ReadOnlyDb | None, str | None]:
        found = newest_pack(root, pack_id)
        if found is None:
            return None, None
        path, version = found
        try:
            return _ReadOnlyDb(path), version
        except (sqlite3.Error, ValueError) as error:
            log.warning("пакет %s не открыт: %s", path, error)
            return None, None

    @property
    def available(self) -> bool:
        """Есть ли en-en (статьи). Без него словарь выключен."""
        return self._en_en is not None

    def lookup(self, key: str) -> Article | None:
        """Статья по нормализованному ключу: значения всех записей ключа, по рангу."""
        if self._en_en is None:
            return None
        rows = self._en_en.query(
            "SELECT s.gloss FROM entries e JOIN senses s ON s.entry_id = e.id "
            "WHERE e.key = ? ORDER BY e.rank, e.id, s.idx",
            (key,),
        )
        senses = [gloss for (gloss,) in rows if gloss.strip()]
        if not senses:
            return None
        return Article(headword=key, source=EN_EN_SOURCE, senses=senses)

    def lemmas(self, form: str) -> list[str]:
        """Леммы нормализованной формы по рангу, без повторов. Нет en-forms — ``[]``."""
        if self._forms is None:
            return []
        rows = self._forms.query("SELECT lemma FROM forms WHERE form = ? ORDER BY rank", (form,))
        return list(dict.fromkeys(lemma for (lemma,) in rows))

    def close(self) -> None:
        for db in (self._en_en, self._forms):
            if db is not None:
                db.close()
        self._en_en = self._forms = None
