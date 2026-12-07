"""Набор случаев для ``python -m translate eval`` (``fixtures/translate/cases.json``)."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from translate.base import PhraseAnswer, WordAnswer

CASES_PATH = Path(__file__).resolve().parent.parent / "fixtures" / "translate" / "cases.json"

REQUIRED = {
    "word": ("word", "sentence", "senses", "expected_sense"),
    "phrase": ("text", "sentence", "expected_base", "idiom"),
}


def load_cases(path: Path = CASES_PATH) -> list[dict[str, Any]]:
    cases = json.loads(path.read_text(encoding="utf-8"))
    for i, case in enumerate(cases):
        kind = case.get("kind")
        if kind not in REQUIRED:
            raise ValueError(f"случай {i}: неизвестный kind {kind!r}")
        missing = [k for k in REQUIRED[kind] if k not in case]
        if missing:
            raise ValueError(f"случай {i}: нет полей {missing}")
    return cases


def word_matches(case: dict[str, Any], answer: WordAnswer) -> bool:
    return answer.sense == case["expected_sense"]


def phrase_matches(case: dict[str, Any], answer: PhraseAnswer) -> bool:
    """Основная форма совпала, а пояснение есть ровно у идиом и фразовых глаголов."""
    expected = case["expected_base"]
    base_ok = (answer.base or None) == expected or (
        answer.base is not None and expected is not None and answer.base.lower() == expected
    )
    return base_ok and (answer.note is not None) == case["idiom"]
