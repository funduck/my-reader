"""StarDict: ``.ifo``, ``.idx``/``.idx.gz``, ``.dict``/``.dict.dz``; всё читается в память.

Формат: https://github.com/huzheng001/stardict-3/blob/master/dict/doc/StarDictFileFormat.
Dictzip — это gzip с дополнительным полем в заголовке, читается как обычный gzip.
``.syn`` не читается.
"""

from __future__ import annotations

import gzip
import html
import logging
import re
import struct
from pathlib import Path

from build.schema import normalize_key

from .article import Article

log = logging.getLogger(__name__)

_IFO_MAGIC = "StarDict's dict ifo file"

_BLOCK_BREAKS = re.compile(
    r"<br\s*/?>|</?(?:p|div|li|ul|ol|tr|dt|dd|h[1-6]|def|ar|sr|k)\b[^>]*>", re.IGNORECASE
)
_XDXF_HEADWORD = re.compile(r"<k>.*?</k>", re.IGNORECASE | re.DOTALL)
_TAG = re.compile(r"</?[A-Za-z!][^>]*>")


class StarDictError(Exception):
    """Словарь не читается: нет файла, битый заголовок, обрезанный индекс."""


def _read_bytes(plain: Path, gz: Path) -> bytes:
    """Читает ``plain``, а если его нет — ``gz`` (gzip/dictzip распаковывается целиком)."""
    if plain.is_file():
        return plain.read_bytes()
    if gz.is_file():
        try:
            return gzip.decompress(gz.read_bytes())
        except (OSError, EOFError) as error:
            raise StarDictError(f"{gz.name}: не распаковывается: {error}") from error
    raise StarDictError(f"нет файла {plain.name} или {gz.name}")


def parse_ifo(text: str) -> dict[str, str]:
    """Разбирает ``.ifo``: первая строка — подпись, дальше ``ключ=значение``."""
    lines = text.lstrip("﻿").splitlines()
    if not lines or lines[0].strip() != _IFO_MAGIC:
        raise StarDictError("в .ifo нет подписи StarDict")
    result: dict[str, str] = {}
    for line in lines[1:]:
        key, sep, value = line.partition("=")
        if sep:
            result[key.strip()] = value.strip()
    return result


def markup_to_text(raw: str) -> list[str]:
    """Снимает HTML/XDXF/Pango-теги; значения — непустые строки."""
    text = _BLOCK_BREAKS.sub("\n", raw)
    text = _TAG.sub("", text)
    text = html.unescape(text)
    lines = (" ".join(line.split()) for line in text.splitlines())
    return [line for line in lines if line]


def _parse_fields(data: bytes, sequence: str) -> list[tuple[str, bytes]]:
    """Делит данные статьи на поля (тип, байты)."""
    fields: list[tuple[str, bytes]] = []
    pos = 0
    if sequence:
        for i, kind in enumerate(sequence):
            last = i == len(sequence) - 1
            if last:
                fields.append((kind, data[pos:]))
                break
            if kind.islower():
                end = data.index(b"\0", pos)
                fields.append((kind, data[pos:end]))
                pos = end + 1
            else:
                (size,) = struct.unpack_from(">I", data, pos)
                fields.append((kind, data[pos + 4 : pos + 4 + size]))
                pos += 4 + size
        return fields
    while pos < len(data):
        kind = chr(data[pos])
        pos += 1
        if kind.islower():
            end = data.find(b"\0", pos)
            end = len(data) if end < 0 else end
            fields.append((kind, data[pos:end]))
            pos = end + 1
        else:
            (size,) = struct.unpack_from(">I", data, pos)
            fields.append((kind, data[pos + 4 : pos + 4 + size]))
            pos += 4 + size
    return fields


def article_senses(data: bytes, sequence: str) -> list[str]:
    """Простой текст статьи: бинарные поля (заглавные типы) пропускаются."""
    senses: list[str] = []
    for kind, payload in _parse_fields(data, sequence):
        if not kind.islower():
            continue
        text = payload.decode("utf-8", errors="replace")
        if kind == "x":
            text = _XDXF_HEADWORD.sub("", text)
        senses.extend(markup_to_text(text))
    return senses


class StarDict:
    """Один словарь StarDict в памяти.

    ``name`` — ``bookname`` из ``.ifo`` (иначе имя каталога), ``files`` — имена и размеры
    файлов словаря для отпечатка. Ошибки чтения — ``StarDictError``.
    """

    def __init__(self, directory: Path) -> None:
        directory = Path(directory)
        ifos = sorted(directory.glob("*.ifo"))
        if not ifos:
            raise StarDictError(f"{directory.name}: нет .ifo")
        ifo_path = ifos[0]
        base = ifo_path.with_suffix("")
        try:
            info = parse_ifo(ifo_path.read_text(encoding="utf-8"))
            offset_bits = int(info.get("idxoffsetbits", "32"))
        except (UnicodeDecodeError, ValueError) as error:
            raise StarDictError(f"{ifo_path.name}: {error}") from error
        if offset_bits not in (32, 64):
            raise StarDictError(f"{ifo_path.name}: idxoffsetbits={offset_bits}")
        self.name = info.get("bookname") or directory.name
        self._sequence = info.get("sametypesequence", "")
        self._dict = _read_bytes(Path(f"{base}.dict"), Path(f"{base}.dict.dz"))
        self._index = self._parse_idx(
            _read_bytes(Path(f"{base}.idx"), Path(f"{base}.idx.gz")), offset_bits
        )
        self.files: list[tuple[str, int]] = sorted(
            (p.name, p.stat().st_size)
            for p in directory.iterdir()
            if p.is_file() and p.name.startswith(base.name + ".")
        )

    @staticmethod
    def _parse_idx(data: bytes, offset_bits: int) -> dict[str, tuple[str, int, int]]:
        """Ключ (``normalize_key``) -> (слово как в индексе, смещение, размер); первая запись."""
        fmt = ">QI" if offset_bits == 64 else ">II"
        width = struct.calcsize(fmt)
        index: dict[str, tuple[str, int, int]] = {}
        pos = 0
        while pos < len(data):
            end = data.find(b"\0", pos)
            if end < 0 or end + 1 + width > len(data):
                raise StarDictError("индекс обрезан")
            word = data[pos:end].decode("utf-8", errors="replace")
            offset, size = struct.unpack_from(fmt, data, end + 1)
            index.setdefault(normalize_key(word), (word, offset, size))
            pos = end + 1 + width
        return index

    def __len__(self) -> int:
        return len(self._index)

    def lookup(self, key: str) -> Article | None:
        """Статья по нормализованному ключу или ``None``."""
        found = self._index.get(key)
        if found is None:
            return None
        word, offset, size = found
        chunk = self._dict[offset : offset + size]
        if len(chunk) != size:
            log.warning("%s: статья %r за пределами .dict", self.name, word)
            return None
        try:
            senses = article_senses(chunk, self._sequence)
        except (ValueError, struct.error):
            log.warning("%s: статья %r не разобрана", self.name, word)
            return None
        if not senses:
            return None
        return Article(headword=word, source=self.name, senses=senses)


class StarDictLibrary:
    """Все словари из подкаталогов ``directory``. Битый словарь — ``warning``, остальные живут."""

    def __init__(self, directory: Path) -> None:
        self.directory = Path(directory)
        self.dicts: list[StarDict] = []
        if not self.directory.is_dir():
            return
        for sub in sorted(p for p in self.directory.iterdir() if p.is_dir()):
            if not any(sub.glob("*.ifo")):
                continue
            try:
                self.dicts.append(StarDict(sub))
            except Exception as error:  # битый словарь не должен ронять сервис
                log.warning("словарь StarDict %s пропущен: %s", sub.name, error)

    @property
    def names(self) -> list[str]:
        return [d.name for d in self.dicts]
