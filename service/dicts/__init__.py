"""Словари на сервисе: en-en и en-forms из пакетов, StarDict EN-RU, поиск слова и фразы."""

from .article import Article
from .lookup import Dictionaries, service_dicts_from_env
from .packs import PackDictionary
from .stardict import StarDict, StarDictError, StarDictLibrary

__all__ = [
    "Article",
    "Dictionaries",
    "PackDictionary",
    "StarDict",
    "StarDictError",
    "StarDictLibrary",
    "service_dicts_from_env",
]
