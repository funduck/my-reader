"""Промпты и JSON-схемы ответа для LLM. ``PROMPT_VERSION`` входит в ключ кэша: менять при правке."""

from __future__ import annotations

from translate.base import PhraseRequest, WordRequest

PROMPT_VERSION = "1"

MAX_NOTE = 200

PHRASE_SCHEMA = {
    "type": "object",
    "properties": {
        "translation": {"type": "string"},
        "note": {"type": ["string", "null"]},
        "base": {"type": ["string", "null"]},
    },
    "required": ["translation", "note", "base"],
}

WORD_SCHEMA = {
    "type": "object",
    "properties": {
        "translation": {"type": "string"},
        "note": {"type": ["string", "null"]},
        "sense": {"type": ["integer", "null"]},
    },
    "required": ["translation", "note", "sense"],
}

PHRASE_SYSTEM = (
    "You translate English phrases for a Russian-speaking learner reading a book. "
    "Answer with JSON only. Fields:\n"
    '- "translation": the Russian translation of the phrase as it is used in the given '
    "sentence (not a dictionary translation of the separate words).\n"
    '- "note": a short Russian explanation ONLY if the phrase is an idiom or a phrasal verb; '
    "otherwise null.\n"
    '- "base": the base (dictionary) form of the phrase, e.g. "give up" for "gave it up"; '
    "null if unknown."
)


def phrase_messages(req: PhraseRequest) -> list[dict[str, str]]:
    user = f"Phrase: {req.text}"
    if req.sentence:
        user += f"\nSentence: {req.sentence}"
    return [
        {"role": "system", "content": PHRASE_SYSTEM},
        {"role": "user", "content": user},
    ]


def word_system(mode: str) -> str:
    if mode == "en-en":
        lang = "English"
        what = "a short English definition (1-5 words)"
    else:
        lang = "Russian"
        what = "the Russian translation (1-5 words)"
    return (
        "You help a learner of English understand a word in a book sentence. "
        "You get a word, a sentence, and a numbered list of senses from a dictionary. "
        "Answer with JSON only. Fields:\n"
        '- "sense": the number (starting at 0) of the listed sense that fits the sentence. '
        "Choose from the list, do not invent your own. If no listed sense fits, or the list "
        "is empty, use null.\n"
        f'- "translation": {what} of the word as used in this sentence. '
        "If you chose a sense, it should match that sense. If sense is null, give your own "
        "short translation.\n"
        f'- "note": a short explanation in {lang} (at most {MAX_NOTE} characters) of the '
        "meaning in this sentence, or null."
    )


def word_messages(req: WordRequest) -> list[dict[str, str]]:
    lines = [f"Word: {req.word}"]
    if req.lemma and req.lemma != req.word:
        lines.append(f"Lemma: {req.lemma}")
    lines.append(f"Sentence: {req.sentence}")
    if req.senses:
        lines.append("Senses:")
        lines.extend(f"{i}: {s}" for i, s in enumerate(req.senses))
    else:
        lines.append("Senses: (none)")
    return [
        {"role": "system", "content": word_system(req.mode)},
        {"role": "user", "content": "\n".join(lines)},
    ]
