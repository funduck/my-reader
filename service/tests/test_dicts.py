"""Пакеты en-en/en-forms и общий поиск по словарям."""

import shutil
from pathlib import Path

from build.fixtures import FIXTURES_DIR, pack_meta, pack_path
from build.packdb import FormRow, write_en_forms
from dicts import Dictionaries, PackDictionary, StarDictLibrary, service_dicts_from_env
from dicts.fixtures import STARDICT_FIXTURES_DIR, build_stardict


def _stardicts() -> list:
    return StarDictLibrary(STARDICT_FIXTURES_DIR).dicts


def _root_with_gave(tmp_path: Path) -> Path:
    """Корень с en-en из fixtures и en-forms, где добавлено ``gave`` -> ``give``."""
    root = tmp_path / "root"
    (root / "packs").mkdir(parents=True)
    shutil.copy(pack_path(FIXTURES_DIR, "en-en"), pack_path(root, "en-en"))
    write_en_forms(
        pack_path(root, "en-forms"),
        pack_meta("en-forms"),
        [
            FormRow("gave", "give", "verb", 0),
            FormRow("went", "go", "verb", 0),
            FormRow("banks", "bank", "noun", 0),
            FormRow("children", "child", "noun", 0),
        ],
    )
    return root


# --- пакеты -----------------------------------------------------------------


def test_pack_article_bank():
    pack = PackDictionary(FIXTURES_DIR)
    assert pack.available
    assert pack.version == "20260101.1"
    article = pack.lookup("bank")
    assert article is not None
    assert article.headword == "bank"
    assert article.source == "Wiktionary (English)"
    assert article.senses == ["An institution that holds money.", "The land alongside a river."]
    assert pack.lookup("nonexistent") is None


def test_pack_article_joins_all_pos_by_rank():
    article = PackDictionary(FIXTURES_DIR).lookup("go")
    assert article is not None
    assert len(article.senses) == 4  # 3 значения глагола и 1 существительного


def test_pack_lemmas_by_rank():
    pack = PackDictionary(FIXTURES_DIR)
    assert pack.lemmas("went") == ["go"]
    assert pack.lemmas("left") == ["leave", "left"]
    assert pack.lemmas("zzz") == []


def test_pack_without_packs_is_disabled(tmp_path):
    pack = PackDictionary(tmp_path)
    assert not pack.available
    assert pack.version is None
    assert pack.lookup("bank") is None
    assert pack.lemmas("went") == []


def test_pack_takes_newest_version(tmp_path):
    (tmp_path / "packs").mkdir()
    for version in ("20260101.1", "20260101.10", "20260101.2"):
        shutil.copy(
            pack_path(FIXTURES_DIR, "en-en"), tmp_path / "packs" / f"en-en-{version}.sqlite"
        )
    assert PackDictionary(tmp_path).version == "20260101.10"


def test_pack_broken_file_is_disabled(tmp_path):
    (tmp_path / "packs").mkdir()
    (tmp_path / "packs" / "en-en-20260101.1.sqlite").write_bytes(b"not sqlite at all" * 10)
    assert not PackDictionary(tmp_path).available


# --- поиск ------------------------------------------------------------------


def test_word_by_form_all_dictionaries():
    d = Dictionaries(PackDictionary(FIXTURES_DIR), _stardicts())
    articles = d.for_word("Bank")
    assert [a.source for a in articles] == ["Wiktionary (English)", "Mini EN-RU", "Mini HTML"]
    assert articles[1].senses == ["банк", "берег (реки)", "отмель"]


def test_word_by_request_lemma():
    d = Dictionaries(PackDictionary(FIXTURES_DIR), _stardicts())
    articles = d.for_word("books", lemma="book")
    assert [a.headword for a in articles] == ["book", "book"]
    assert [a.source for a in articles] == ["Wiktionary (English)", "Mini EN-RU"]


def test_word_by_en_forms_lemma(tmp_path):
    d = Dictionaries(PackDictionary(_root_with_gave(tmp_path)), _stardicts())
    articles = d.for_word("went")
    assert [(a.source, a.headword) for a in articles] == [
        ("Wiktionary (English)", "go"),
        ("Mini EN-RU", "go"),
    ]


def test_form_wins_over_lemma():
    d = Dictionaries(PackDictionary(FIXTURES_DIR), _stardicts())
    # `light` есть как форма — берётся она, а не lemma из запроса.
    assert d.for_word("light", lemma="lamp")[0].headword == "light"


def test_phrase_finds_phrasal_verb_without_pronoun(tmp_path):
    d = Dictionaries(PackDictionary(_root_with_gave(tmp_path)), _stardicts())
    articles = d.for_phrase("gave it up")
    assert [a.source for a in articles] == ["Mini EN-RU"]
    assert articles[0].headword == "give up"


def test_phrase_exact_and_lemmatized(tmp_path):
    d = Dictionaries(PackDictionary(_root_with_gave(tmp_path)), _stardicts())
    assert d.for_phrase("Give UP")[0].headword == "give up"
    assert d.for_phrase("gave up.")[0].headword == "give up"


def test_nothing_found_is_empty_list():
    d = Dictionaries(PackDictionary(FIXTURES_DIR), _stardicts())
    assert d.for_word("qwertyuiop") == []
    assert d.for_phrase("qwerty uiop") == []
    assert d.for_phrase("it") == []
    assert d.for_phrase("") == []


def test_without_dictionaries(tmp_path):
    d = Dictionaries(PackDictionary(tmp_path))
    assert d.for_word("bank") == []
    assert d.info() == {"en_en": False, "stardict": []}


def test_only_stardict_works(tmp_path):
    d = Dictionaries(PackDictionary(tmp_path), _stardicts())
    assert [a.source for a in d.for_word("bank")] == ["Mini EN-RU", "Mini HTML"]


def test_info():
    d = Dictionaries(PackDictionary(FIXTURES_DIR), _stardicts())
    assert d.info() == {"en_en": True, "stardict": ["Mini EN-RU", "Mini HTML"]}


# --- отпечаток --------------------------------------------------------------


def test_fingerprint_changes_with_dictionary_file(tmp_path):
    folder = tmp_path / "sd"
    build_stardict(folder / "d", "d", "D", [("cat", "кошка")])
    first = Dictionaries(None, StarDictLibrary(folder).dicts).fingerprint()
    assert first == Dictionaries(None, StarDictLibrary(folder).dicts).fingerprint()
    build_stardict(folder / "d", "d", "D", [("cat", "кошка"), ("dog", "собака")])
    second = Dictionaries(None, StarDictLibrary(folder).dicts).fingerprint()
    assert first != second


def test_fingerprint_includes_en_en_version(tmp_path):
    with_pack = Dictionaries(PackDictionary(FIXTURES_DIR)).fingerprint()
    assert "20260101.1" in with_pack
    assert with_pack != Dictionaries(PackDictionary(tmp_path)).fingerprint()


def test_fingerprint_changes_with_dictionary_name(tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    build_stardict(a / "d", "d", "One", [("cat", "x")])
    build_stardict(b / "d", "d", "Two", [("cat", "x")])
    fa = Dictionaries(None, StarDictLibrary(a).dicts).fingerprint()
    fb = Dictionaries(None, StarDictLibrary(b).dicts).fingerprint()
    assert fa != fb


# --- окружение --------------------------------------------------------------


def test_from_env_uses_variable(tmp_path):
    env = {"MY_READER_STARDICT_DIR": str(STARDICT_FIXTURES_DIR)}
    d = service_dicts_from_env(FIXTURES_DIR, env)
    assert d.info() == {"en_en": True, "stardict": ["Mini EN-RU", "Mini HTML"]}


def test_from_env_default_directory_missing(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    d = service_dicts_from_env(tmp_path, {})
    assert d.info() == {"en_en": False, "stardict": []}


def test_from_env_default_directory(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    build_stardict(tmp_path / "data" / "stardict" / "d", "d", "Def", [("cat", "x")])
    assert service_dicts_from_env(tmp_path, {}).info()["stardict"] == ["Def"]
