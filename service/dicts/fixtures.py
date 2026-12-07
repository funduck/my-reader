"""Мини-словари StarDict для тестов: ``uv run python -m dicts.fixtures``.

Данные написаны вручную; вывод воспроизводим байт в байт (gzip без времени и без сжатия).
``build_stardict`` годится и для тестов: пишет словарь любого вида в заданный каталог.
"""

from __future__ import annotations

import gzip
import struct
import sys
import zlib
from collections.abc import Sequence
from pathlib import Path

STARDICT_FIXTURES_DIR = Path(__file__).resolve().parent.parent / "fixtures" / "stardict"

#: Словарь 1: простой текст (``m``), ``.idx`` + ``.dict.dz``.
MINI_ENRU = (
    ("Mini EN-RU", "mini-enru"),
    (
        ("bank", "банк\nберег (реки)\nотмель"),
        ("give up", "сдаваться\nбросать (привычку)\n\nотказываться"),
        ("go", "идти\nходить\nехать"),
        ("cat", "кот; кошка"),
        ("dog", "собака"),
        ("book", "книга\nзабронировать"),
        ("left", "левый\nоставленный"),
        ("light", "свет\nлёгкий"),
        ("river", "река"),
        ("house", "дом"),
        ("Run", "бежать\nуправлять"),
        ("take off", "снимать (одежду)\nвзлетать"),
        ("mother-in-law", "тёща; свекровь"),
        ("can't", "не могу"),
        ("lamp", "лампа"),
    ),
)

#: Словарь 2: HTML (``h``), ``.idx.gz`` + ``.dict``.
MINI_HTML = (
    ("Mini HTML", "mini-html"),
    (
        (
            "bank",
            "<b>bank</b> <i>noun</i><br>1. финансовое учреждение<br/>2. берег"
            "<ul><li>river bank &mdash; берег реки</li><li>R&amp;D &lt;fund&gt;</li></ul>",
        ),
        ("give", "<p>давать</p><p>дарить</p>"),
        ("lamp", '<div><span style="color:red">лампа</span></div>'),
        ("serendipity", "<b>serendipity</b><br>счастливая случайность"),
    ),
)


def _sort_key(word: str) -> tuple[str, str]:
    return word.lower(), word


def dictzip(data: bytes) -> bytes:
    """Dictzip с одним чанком (данные < 64 КБ): gzip с полем ``RA`` в заголовке."""
    if len(data) >= 0xFF00:
        raise ValueError("мини-dictzip: данные длиннее одного чанка")
    packer = zlib.compressobj(0, zlib.DEFLATED, -15)
    body = packer.compress(data) + packer.flush()
    # RA: версия 1, длина чанка, число чанков, размер сжатого чанка.
    ra = struct.pack("<HHHH", 1, 0xFF00, 1, len(body))
    extra = b"RA" + struct.pack("<H", len(ra)) + ra
    header = b"\x1f\x8b\x08\x04" + struct.pack("<IBB", 0, 0, 255)
    header += struct.pack("<H", len(extra)) + extra
    trailer = struct.pack("<II", zlib.crc32(data), len(data))
    return header + body + trailer


def build_stardict(
    directory: Path,
    stem: str,
    bookname: str,
    articles: Sequence[tuple[str, str]],
    *,
    sequence: str | None = "m",
    idx_gz: bool = False,
    dict_dz: bool = False,
    offset_bits: int = 32,
) -> None:
    """Пишет ``<stem>.ifo/.idx(.gz)/.dict(.dz)`` в ``directory``.

    ``sequence=None`` — без ``sametypesequence``: каждое поле с префиксом типа ``m``.
    """
    directory.mkdir(parents=True, exist_ok=True)
    dict_data = b""
    idx_data = b""
    offset_fmt = ">Q" if offset_bits == 64 else ">I"
    for word, text in sorted(articles, key=lambda a: _sort_key(a[0])):
        payload = text.encode("utf-8")
        if sequence is None:
            payload = b"m" + payload + b"\0"
        idx_data += word.encode("utf-8") + b"\0"
        idx_data += struct.pack(offset_fmt, len(dict_data)) + struct.pack(">I", len(payload))
        dict_data += payload
    ifo = ["StarDict's dict ifo file", "version=2.4.2", f"bookname={bookname}"]
    ifo.append(f"wordcount={len(articles)}")
    ifo.append(f"idxfilesize={len(idx_data)}")
    if offset_bits == 64:
        ifo.append("idxoffsetbits=64")
    if sequence is not None:
        ifo.append(f"sametypesequence={sequence}")
    (directory / f"{stem}.ifo").write_text("\n".join(ifo) + "\n", encoding="utf-8")
    if idx_gz:
        (directory / f"{stem}.idx.gz").write_bytes(gzip.compress(idx_data, 0, mtime=0))
    else:
        (directory / f"{stem}.idx").write_bytes(idx_data)
    if dict_dz:
        (directory / f"{stem}.dict.dz").write_bytes(dictzip(dict_data))
    else:
        (directory / f"{stem}.dict").write_bytes(dict_data)


def build_fixtures(out_dir: Path = STARDICT_FIXTURES_DIR) -> None:
    """Пересоздаёт два мини-словаря в ``out_dir``."""
    (name, stem), articles = MINI_ENRU
    build_stardict(out_dir / stem, stem, name, articles, sequence="m", dict_dz=True)
    (name, stem), articles = MINI_HTML
    build_stardict(out_dir / stem, stem, name, articles, sequence="h", idx_gz=True)


if __name__ == "__main__":
    build_fixtures(Path(sys.argv[1]) if len(sys.argv) > 1 else STARDICT_FIXTURES_DIR)
    print("stardict fixtures written")
