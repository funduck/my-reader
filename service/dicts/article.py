"""Словарная статья: общий результат поиска во всех словарях сервиса."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Article:
    """Найденная статья.

    ``headword`` — заголовок как в словаре (у en-en — нормализованный ключ), ``source`` —
    название словаря (``Wiktionary (English)`` или ``bookname`` из ``.ifo``), ``senses`` —
    значения простым текстом, без HTML и разметки, без пустых строк.
    """

    headword: str
    source: str
    senses: list[str]
