"""Словарные разделы в промптах (T-165, Architecture-service.md 5.6)."""

from __future__ import annotations

import json
from dataclasses import replace

import httpx

from dicts import Article
from translate import OllamaProvider, PhraseRequest, WordRequest
from translate.prompts import MAX_ARTICLES_CHARS, articles_text, phrase_messages, word_messages

WIKI = Article("bank", "Wiktionary (English)", ["An institution.", "The land by a river."])
STAR = Article("bank", "Mini EN-RU", ["банк", "берег (реки)"])


def _user(messages: list[dict[str, str]]) -> str:
    return messages[1]["content"]


def test_no_articles_prompt_is_plain() -> None:
    req = WordRequest("bank", "On the bank.", senses=("банк", "берег"))
    messages = word_messages(req)
    assert _user(messages).endswith("1: берег")
    assert "dictionary entries" not in messages[0]["content"]
    phrase = phrase_messages(PhraseRequest("gave it up", "He gave it up."))
    assert "dictionary entries" not in phrase[0]["content"]
    assert _user(phrase) == "Phrase: gave it up\nSentence: He gave it up."


CONTEXT = "Maria moved to Madrid. She picked it up in a month."


def test_phrase_context_before_sentence() -> None:
    plain = phrase_messages(PhraseRequest("picked it up", "She picked it up in a month."))
    req = PhraseRequest("picked it up", "She picked it up in a month.", context=CONTEXT)
    messages = phrase_messages(req)
    user = _user(messages)
    assert user == (
        f"Phrase: picked it up\nContext: {CONTEXT}\nSentence: She picked it up in a month."
    )
    assert "use the Context only" in messages[0]["content"]
    assert "Context" not in plain[0]["content"] and "Context" not in _user(plain)


def test_word_context_before_sentence() -> None:
    base = WordRequest("bank", "We reached the bank.", senses=("банк", "берег"))
    plain = word_messages(base)
    messages = word_messages(replace(base, context="The boat drifted. We reached the bank."))
    user = _user(messages)
    assert "Context: The boat drifted. We reached the bank.\nSentence: We reached" in user
    assert user.replace("Context: The boat drifted. We reached the bank.\n", "") == _user(plain)
    assert messages[0]["content"].startswith(plain[0]["content"])
    assert "use the Context only" in messages[0]["content"]
    assert "Context" not in plain[0]["content"]


def test_empty_context_is_plain() -> None:
    req = WordRequest("bank", "On the bank.", senses=("банк",))
    assert word_messages(replace(req, context="")) == word_messages(req)
    phrase = PhraseRequest("gave it up", "He gave it up.")
    assert phrase_messages(replace(phrase, context="")) == phrase_messages(phrase)


def test_sections_order_and_no_numbers() -> None:
    req = WordRequest("bank", "On the bank.", senses=("банк", "берег"), articles=(WIKI, STAR))
    messages = word_messages(req)
    user = _user(messages)
    assert user.index("1: берег") < user.index("Wiktionary (English):")
    assert user.index("Wiktionary (English):") < user.index("StarDict EN-RU: Mini EN-RU:")
    assert "- An institution." in user and "- берег (реки)" in user
    assert "0: An institution." not in user
    assert "StarDict EN-RU section" in messages[0]["content"]


def test_section_equal_to_senses_is_skipped() -> None:
    req = WordRequest(
        "bank", "On the bank.", senses=tuple(WIKI.senses), mode="en-en", articles=(WIKI, STAR)
    )
    user = _user(word_messages(req))
    assert "Wiktionary (English):" not in user
    assert "StarDict EN-RU: Mini EN-RU:" in user
    only = WordRequest("bank", "x", senses=tuple(WIKI.senses), articles=(WIKI,))
    messages = word_messages(only)
    assert "Wiktionary" not in _user(messages)
    assert "dictionary entries" not in messages[0]["content"]


def test_phrase_articles_and_base_hint() -> None:
    art = Article("give up", "Wiktionary (English)", ["To surrender."])
    messages = phrase_messages(PhraseRequest("gave it up", "He gave it up.", articles=(art,)))
    assert "Wiktionary (English):\nEntry: give up\n- To surrender." in _user(messages)
    assert 'The "base" may be taken from the heading' in messages[0]["content"]


def test_limits_per_section() -> None:
    long = Article("w", "Wiktionary (English)", ["x" * 400])
    values = [ln for ln in articles_text([long]).splitlines() if ln.startswith("- ")]
    assert len(values) == 1 and len(values[0]) == 2 + 300
    many = Article("w", "Wiktionary (English)", [f"v{i}" for i in range(30)])
    values = [ln for ln in articles_text([many]).splitlines() if ln.startswith("- ")]
    assert len(values) == 20


def test_total_limit_cuts_stardict_first() -> None:
    wiki = Article("w", "Wiktionary (English)", ["a" * 250 for _ in range(10)])
    star1 = Article("w", "S1", ["b" * 250 for _ in range(10)])
    star2 = Article("w", "S2", ["c" * 250 for _ in range(10)])
    text = articles_text([wiki, star1, star2])
    assert len(text) <= MAX_ARTICLES_CHARS
    assert text.count("a" * 250) == 10
    assert 0 < text.count("b" * 250) < 10
    assert "S2" not in text
    assert text.index("Wiktionary") < text.index("S1")


def test_total_limit_cuts_wiktionary_when_alone() -> None:
    wiki = Article("w", "Wiktionary (English)", ["a" * 300 for _ in range(20)])
    text = articles_text([wiki])
    assert len(text) <= MAX_ARTICLES_CHARS
    assert 0 < text.count("a" * 300) < 20


def test_ollama_body_has_articles_and_num_ctx() -> None:
    seen: dict = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["body"] = json.loads(req.content)
        content = json.dumps({"translation": "берег", "note": None, "sense": 1})
        return httpx.Response(200, json={"message": {"content": content}})

    client = httpx.Client(transport=httpx.MockTransport(handler))
    provider = OllamaProvider("http://o", "m", client=client)
    provider.word(WordRequest("bank", "On the bank.", senses=("банк", "берег"), articles=(STAR,)))
    assert "- берег (реки)" in seen["body"]["messages"][1]["content"]
    assert seen["body"]["options"]["num_ctx"] == 8192
