"""StarDict: .ifo, индекс, dictzip, снятие разметки, битые словари."""

import gzip
import logging
from pathlib import Path

import pytest

from build.schema import normalize_key
from dicts.fixtures import STARDICT_FIXTURES_DIR, build_fixtures, build_stardict, dictzip
from dicts.stardict import (
    StarDict,
    StarDictError,
    StarDictLibrary,
    markup_to_text,
    parse_ifo,
)

ENRU = STARDICT_FIXTURES_DIR / "mini-enru"
HTML = STARDICT_FIXTURES_DIR / "mini-html"


def test_parse_ifo():
    info = parse_ifo(
        "StarDict's dict ifo file\nversion=2.4.2\nbookname=My Dict\nsametypesequence=h\n"
    )
    assert info == {"version": "2.4.2", "bookname": "My Dict", "sametypesequence": "h"}


def test_parse_ifo_requires_signature():
    with pytest.raises(StarDictError):
        parse_ifo("bookname=x\n")


def test_lookup_by_normalized_key():
    d = StarDict(ENRU)
    assert d.name == "Mini EN-RU"
    article = d.lookup(normalize_key("  Give   UP "))
    assert article is not None
    assert article.headword == "give up"
    assert article.source == "Mini EN-RU"
    # Пустая строка отброшена, значения — по строкам.
    assert article.senses == ["сдаваться", "бросать (привычку)", "отказываться"]
    run = d.lookup("run")
    assert run is not None and run.headword == "Run"
    assert d.lookup("can't") is not None
    assert d.lookup(normalize_key("can’t")) is not None
    assert d.lookup("nothing") is None


def test_dict_dz_and_idx_gz_are_read():
    assert (ENRU / "mini-enru.dict.dz").is_file()
    assert (HTML / "mini-html.idx.gz").is_file()
    assert not (HTML / "mini-html.idx").exists()
    assert StarDict(ENRU).lookup("bank").senses[0] == "банк"
    assert StarDict(HTML).lookup("give").senses == ["давать", "дарить"]


def test_dictzip_header_is_gzip_with_extra_field():
    packed = dictzip(b"hello")
    assert packed[3] & 0x04  # FEXTRA
    assert gzip.decompress(packed) == b"hello"


def test_html_is_stripped():
    article = StarDict(HTML).lookup("bank")
    assert article.senses == [
        "bank noun",
        "1. финансовое учреждение",
        "2. берег",
        "river bank — берег реки",
        "R&D <fund>",
    ]
    assert StarDict(HTML).lookup("lamp").senses == ["лампа"]


def test_markup_to_text_keeps_plain_angle_brackets():
    assert markup_to_text("1 < 2 and 3 > 2") == ["1 < 2 and 3 > 2"]


def test_xdxf_and_pango_markup(tmp_path):
    build_stardict(
        tmp_path / "d",
        "d",
        "X",
        [("cat", "<k>cat</k><def>кошка</def><def>кот</def>")],
        sequence="x",
    )
    assert StarDict(tmp_path / "d").lookup("cat").senses == ["кошка", "кот"]
    build_stardict(tmp_path / "g", "g", "G", [("cat", "<span>кошка</span>\nкот")], sequence="g")
    assert StarDict(tmp_path / "g").lookup("cat").senses == ["кошка", "кот"]


def test_multiple_fields_and_binary_skipped(tmp_path):
    (tmp_path / "d").mkdir()
    d = tmp_path / "d"
    # sametypesequence=mhW: m с \0, h с \0, W (бинарный) без размера как последний.
    data = b"first\0<b>second</b>\0\x00\x01\x02"
    idx = b"word\0" + (0).to_bytes(4, "big") + len(data).to_bytes(4, "big")
    (d / "d.ifo").write_text("StarDict's dict ifo file\nbookname=M\nsametypesequence=mhW\n")
    (d / "d.idx").write_bytes(idx)
    (d / "d.dict").write_bytes(data)
    assert StarDict(d).lookup("word").senses == ["first", "second"]


def test_no_sametypesequence(tmp_path):
    build_stardict(tmp_path / "d", "d", "N", [("cat", "кошка\nкот")], sequence=None)
    assert StarDict(tmp_path / "d").lookup("cat").senses == ["кошка", "кот"]


def test_64_bit_offsets(tmp_path):
    build_stardict(tmp_path / "d", "d", "Big", [("a", "один"), ("b", "два")], offset_bits=64)
    d = StarDict(tmp_path / "d")
    assert d.lookup("b").senses == ["два"]


def test_first_duplicate_wins(tmp_path):
    build_stardict(tmp_path / "d", "d", "D", [("Cat", "первая"), ("cat", "вторая")])
    assert StarDict(tmp_path / "d").lookup("cat").senses == ["первая"]


def test_missing_files_raise(tmp_path):
    build_stardict(tmp_path / "d", "d", "D", [("a", "b")])
    (tmp_path / "d" / "d.dict").unlink()
    with pytest.raises(StarDictError):
        StarDict(tmp_path / "d")


def test_truncated_index_raises(tmp_path):
    build_stardict(tmp_path / "d", "d", "D", [("abc", "b")])
    idx = tmp_path / "d" / "d.idx"
    idx.write_bytes(idx.read_bytes()[:-3])
    with pytest.raises(StarDictError):
        StarDict(tmp_path / "d")


def test_library_skips_broken_dictionary(tmp_path, caplog):
    build_fixtures(tmp_path)
    broken = tmp_path / "broken"
    broken.mkdir()
    (broken / "broken.ifo").write_text("not a stardict\n")
    (tmp_path / "plain-dir").mkdir()
    (tmp_path / "file.txt").write_text("x")
    with caplog.at_level(logging.WARNING):
        library = StarDictLibrary(tmp_path)
    assert library.names == ["Mini EN-RU", "Mini HTML"]
    assert "broken" in caplog.text


def test_library_missing_directory(tmp_path):
    assert StarDictLibrary(tmp_path / "none").dicts == []


def test_files_listed_with_sizes():
    d = StarDict(ENRU)
    assert [name for name, _ in d.files] == [
        "mini-enru.dict.dz",
        "mini-enru.idx",
        "mini-enru.ifo",
    ]
    assert all(size > 0 for _, size in d.files)


def test_fixtures_reproduce_byte_for_byte(tmp_path: Path):
    build_fixtures(tmp_path)
    expected = sorted(
        p.relative_to(STARDICT_FIXTURES_DIR)
        for p in STARDICT_FIXTURES_DIR.rglob("*")
        if p.is_file()
    )
    built = sorted(p.relative_to(tmp_path) for p in tmp_path.rglob("*") if p.is_file())
    assert built == expected
    for rel in expected:
        assert (tmp_path / rel).read_bytes() == (STARDICT_FIXTURES_DIR / rel).read_bytes(), rel
