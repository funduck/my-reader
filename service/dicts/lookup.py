"""Поиск слова и фразы во всех словарях сервиса (правила — Architecture-service.md, 5.6)."""

from __future__ import annotations

import os
from collections.abc import Mapping, Sequence
from pathlib import Path

from build.schema import normalize_key

from .article import Article
from .packs import PackDictionary
from .stardict import StarDict, StarDictLibrary

#: Переменная окружения: каталог со словарями StarDict.
STARDICT_ENV = "MY_READER_STARDICT_DIR"
DEFAULT_STARDICT_DIR = "data/stardict"

#: Местоимения-дополнения, которые отбрасываются при поиске фразы (`gave it up` -> `give up`).
PRONOUNS = frozenset({"it", "him", "her", "them", "me", "us", "you", "this", "that"})

_EDGE_PUNCT = '.,;:!?"“”()[]{}…'


class Dictionaries:
    """en-en (если есть) и все StarDict; порядок результатов — как в этом списке."""

    def __init__(self, pack: PackDictionary | None, stardicts: Sequence[StarDict] = ()) -> None:
        self._pack = pack if pack is not None and pack.available else None
        self._pack_forms = pack
        self._stardicts = list(stardicts)
        self._fingerprint = self._make_fingerprint()

    def _make_fingerprint(self) -> str:
        parts = [f"en-en={self._pack.version if self._pack else '-'}"]
        for d in self._stardicts:
            files = ",".join(f"{name}:{size}" for name, size in d.files)
            parts.append(f"stardict={d.name}[{files}]")
        return ";".join(parts)

    def _lemmas(self, form: str) -> list[str]:
        return self._pack_forms.lemmas(form) if self._pack_forms is not None else []

    def _first_articles(self, keys: Sequence[str]) -> list[Article]:
        """Для каждого словаря — статья по первому ключу, у которого она есть."""
        found: list[Article] = []
        if self._pack is not None:
            for key in keys:
                article = self._pack.lookup(key)
                if article is not None:
                    found.append(article)
                    break
        for d in self._stardicts:
            for key in keys:
                article = d.lookup(key)
                if article is not None:
                    found.append(article)
                    break
        return found

    def for_word(self, word: str, lemma: str | None = None) -> list[Article]:
        """Слово: форма из запроса, ``lemma`` из запроса, леммы из en-forms."""
        form = normalize_key(word)
        keys = [form]
        if lemma:
            keys.append(normalize_key(lemma))
        keys.extend(self._lemmas(form))
        return self._first_articles(list(dict.fromkeys(k for k in keys if k)))

    def for_phrase(self, text: str) -> list[Article]:
        """Фраза: текст; слова-леммы; слова-леммы без местоимений-дополнений."""
        normalized = normalize_key(text)
        words = [w for w in (t.strip(_EDGE_PUNCT) for t in normalized.split(" ")) if w]
        lemmatized = [(self._lemmas(w) or [w])[0] for w in words]
        variants = [
            normalized,
            " ".join(lemmatized),
            " ".join(w for w in lemmatized if w not in PRONOUNS),
        ]
        return self._first_articles(list(dict.fromkeys(v for v in variants if v)))

    def info(self) -> dict[str, object]:
        """Для ``health``: ``{"en_en": bool, "stardict": [имена из .ifo]}``."""
        return {"en_en": self._pack is not None, "stardict": [d.name for d in self._stardicts]}

    def fingerprint(self) -> str:
        """Отпечаток для ключа кэша: версия en-en, имена и размеры файлов StarDict.

        Считается при загрузке словарей, не при каждом вызове.
        """
        return self._fingerprint


def service_dicts_from_env(root: Path, environ: Mapping[str, str] | None = None) -> Dictionaries:
    """Словари сервиса: пакеты из ``root`` (корень раздачи) и StarDict из каталога окружения."""
    env = os.environ if environ is None else environ
    stardict_dir = Path(env.get(STARDICT_ENV) or DEFAULT_STARDICT_DIR)
    return Dictionaries(PackDictionary(Path(root)), StarDictLibrary(stardict_dir).dicts)
