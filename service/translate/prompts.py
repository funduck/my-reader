"""Промпты и JSON-схемы ответа для LLM. ``PROMPT_VERSION`` входит в ключ кэша: менять при правке."""

from __future__ import annotations

from collections.abc import Sequence

from dicts import Article
from translate.base import PhraseRequest, WordRequest

PROMPT_VERSION = "3"

#: Стиль промпта Ollama (``OLLAMA_PROMPT``, Architecture-service.md 5.2). Входит в ключ кэша.
CHAT = "chat"
TRANSLATEGEMMA = "translategemma"
PROMPT_STYLES = (CHAT, TRANSLATEGEMMA)


def _translategemma_template(lang: str, code: str) -> str:
    """Шаблон TranslateGemma (из карточки модели) с английского на ``lang``."""
    return (
        f"You are a professional English (en) to {lang} ({code}) translator. Your goal is to "
        f"accurately convey the meaning and nuances of the original English text while adhering "
        f"to {lang} grammar, vocabulary, and cultural sensitivities.\n"
        f"Produce only the {lang} translation, without any additional explanations or commentary. "
        f"Please translate the following English text into {lang}:\n\n\n{{text}}"
    )


#: Единственный шаблон, на котором обучены модели TranslateGemma (из карточки модели).
TRANSLATEGEMMA_TEMPLATE = _translategemma_template("Russian", "ru")
#: Тот же шаблон с целевым английским — для ``mode: en-en``.
TRANSLATEGEMMA_TEMPLATE_EN = _translategemma_template("English", "en")

MAX_NOTE = 200

#: Пределы словарных разделов (Architecture-service.md, 5.6).
MAX_ARTICLE_SENSES = 20
MAX_ARTICLE_SENSE_CHARS = 300
MAX_ARTICLES_CHARS = 4000
WIKTIONARY = "Wiktionary (English)"
STARDICT_PREFIX = "StarDict EN-RU: "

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

_CONTEXT_HINT = (
    "\nThe message may also have a Context: the passage around the sentence. Translate the "
    "word or phrase from the Sentence; use the Context only to understand the meaning."
)

_ARTICLES_HINT = (
    "\nThe message may also list dictionary entries found on the server, one section per "
    "dictionary. Use them as hints."
)
_STARDICT_HINT = (
    " If a value from a StarDict EN-RU section fits the sentence, take the Russian translation "
    "from that value."
)
_BASE_HINT = ' The "base" may be taken from the heading of a found entry.'


def _has_stardict(articles: Sequence[Article]) -> bool:
    return any(a.source != WIKTIONARY for a in articles)


def _section_title(article: Article) -> str:
    return article.source if article.source == WIKTIONARY else f"{STARDICT_PREFIX}{article.source}"


def _clip(text: str) -> str:
    text = " ".join(text.split())
    if len(text) > MAX_ARTICLE_SENSE_CHARS:
        return text[: MAX_ARTICLE_SENSE_CHARS - 1].rstrip() + "…"
    return text


def articles_text(articles: Sequence[Article], skip: Sequence[str] = ()) -> str:
    """Разделы словарей без номеров (5.6) или пустая строка.

    Раздел, значения которого совпадают с ``skip`` (``senses`` запроса), пропускается.
    В разделе не больше 20 значений по 300 символов; все разделы вместе — до 4000
    символов: лишнее отрезается с конца целыми значениями, так что первым режется
    StarDict (он идёт после Wiktionary).
    """
    skipped = [_clip(s) for s in skip]
    chunks: list[list[str]] = []  # раздел: заголовок, строка статьи, значения
    for article in articles:
        senses = [_clip(s) for s in article.senses[:MAX_ARTICLE_SENSES]]
        senses = [s for s in senses if s]
        if not senses or senses == skipped:
            continue
        chunks.append(
            [f"{_section_title(article)}:", f"Entry: {article.headword}"]
            + [f"- {s}" for s in senses]
        )
    lines: list[str] = []
    used = 0
    for chunk in chunks:
        taken: list[str] = []
        for line in chunk:
            cost = len(line) + 1
            if used + cost > MAX_ARTICLES_CHARS:
                break
            taken.append(line)
            used += cost
        if len(taken) > 2:  # заголовок и «Entry» без значений ни к чему
            lines.extend(taken)
        if len(taken) < len(chunk):
            break
    return "\n".join(lines)


def phrase_messages(req: PhraseRequest) -> list[dict[str, str]]:
    user = f"Phrase: {req.text}"
    if req.context:
        user += f"\nContext: {req.context}"
    if req.sentence:
        user += f"\nSentence: {req.sentence}"
    found = articles_text(req.articles)
    system = PHRASE_SYSTEM + (_CONTEXT_HINT if req.context else "")
    if found:
        user += "\n\n" + found
        system += _ARTICLES_HINT + (_STARDICT_HINT if _has_stardict(req.articles) else "")
        system += _BASE_HINT
    return [
        {"role": "system", "content": system},
        {"role": "user", "content": user},
    ]


def word_system(mode: str, articles: Sequence[Article] = (), context: bool = False) -> str:
    if mode == "en-en":
        lang = "English"
        what = "a short English definition (1-5 words)"
    else:
        lang = "Russian"
        what = "the Russian translation (1-5 words)"
    system = (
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
    if context:
        system += _CONTEXT_HINT
    if articles:
        system += _ARTICLES_HINT
        if mode != "en-en" and _has_stardict(articles):
            system += _STARDICT_HINT
    return system


def word_messages(req: WordRequest) -> list[dict[str, str]]:
    lines = [f"Word: {req.word}"]
    if req.lemma and req.lemma != req.word:
        lines.append(f"Lemma: {req.lemma}")
    if req.context:
        lines.append(f"Context: {req.context}")
    lines.append(f"Sentence: {req.sentence}")
    if req.senses:
        lines.append("Senses:")
        lines.extend(f"{i}: {s}" for i, s in enumerate(req.senses))
    else:
        lines.append("Senses: (none)")
    found = articles_text(req.articles, req.senses)
    if found:
        lines.append("")
        lines.append(found)
    return [
        {
            "role": "system",
            "content": word_system(req.mode, req.articles if found else (), bool(req.context)),
        },
        {"role": "user", "content": "\n".join(lines)},
    ]


def prompt_style(value: str | None) -> str:
    """Стиль промпта из ``OLLAMA_PROMPT`` или ``--prompt``: пусто — ``chat``.

    Неизвестное значение — ``ValueError`` с понятным текстом (сервис не стартует).
    """
    style = (value or "").strip() or CHAT
    if style not in PROMPT_STYLES:
        raise ValueError(
            f"OLLAMA_PROMPT: неизвестный стиль промпта {style!r}; можно: {', '.join(PROMPT_STYLES)}"
        )
    return style


def translategemma_messages(text: str, mode: str = "en-ru") -> list[dict[str, str]]:
    """Одно сообщение ``user`` по шаблону TranslateGemma, без системного промпта.

    ``mode`` ``en-en`` — шаблон с целевым английским, иначе с русским.
    """
    template = TRANSLATEGEMMA_TEMPLATE_EN if mode == "en-en" else TRANSLATEGEMMA_TEMPLATE
    return [{"role": "user", "content": template.format(text=text)}]
