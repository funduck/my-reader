"""`python -m translate try|eval`: запросы к настоящей Ollama."""

from __future__ import annotations

import argparse
import os
import sys
import time

from translate import prompts
from translate.base import PhraseRequest, ProviderError, WordRequest
from translate.cases import load_cases, phrase_matches, word_matches
from translate.ollama import DEFAULT_MODEL, DEFAULT_URL, OllamaProvider


def _provider(args: argparse.Namespace) -> OllamaProvider:
    url = args.url or os.environ.get("OLLAMA_URL") or DEFAULT_URL
    model = args.model or os.environ.get("OLLAMA_MODEL") or DEFAULT_MODEL
    return OllamaProvider(url=url, model=model)


def _try(args: argparse.Namespace) -> int:
    provider = _provider(args)
    started = time.monotonic()
    try:
        if args.what == "phrase":
            answer = provider.phrase(PhraseRequest(args.text, args.sentence or ""))
        else:
            answer = provider.word(
                WordRequest(args.text, args.sentence or "", senses=tuple(args.senses or ()))
            )
    except ProviderError as e:
        print(f"ошибка: {e}", file=sys.stderr)
        return 1
    print(answer)
    print(f"{time.monotonic() - started:.1f} с, модель {provider.model}")
    return 0


def _eval(args: argparse.Namespace) -> int:
    provider = _provider(args)
    if not provider.available():
        print(f"Ollama {provider.url} не отвечает или нет модели {provider.model}", file=sys.stderr)
        return 1
    cases = load_cases()
    passed = 0
    for case in cases:
        started = time.monotonic()
        try:
            if case["kind"] == "word":
                answer = provider.word(
                    WordRequest(case["word"], case["sentence"], senses=tuple(case["senses"]))
                )
                ok = word_matches(case, answer)
                label = case["word"]
            else:
                answer = provider.phrase(PhraseRequest(case["text"], case["sentence"]))
                ok = phrase_matches(case, answer)
                label = case["text"]
            detail = str(answer)
        except ProviderError as e:
            ok, label, detail = False, case.get("word") or case["text"], f"ошибка: {e}"
        passed += ok
        print(f"{'ok  ' if ok else 'FAIL'} {label} ({time.monotonic() - started:.1f} с) {detail}")
    print(
        f"совпало {passed} из {len(cases)} ({passed / len(cases):.0%}), "
        f"модель {provider.model}, промпт {prompts.PROMPT_VERSION}"
    )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="translate", description="Проверка перевода через Ollama")
    parser.add_argument("--url", help="адрес Ollama (OLLAMA_URL)")
    parser.add_argument("--model", help="модель (OLLAMA_MODEL)")
    sub = parser.add_subparsers(dest="command", required=True)

    try_p = sub.add_parser("try", help="один запрос к Ollama")
    try_p.add_argument("what", choices=["phrase", "word"])
    try_p.add_argument("text", help="фраза или слово")
    try_p.add_argument("--sentence", help="предложение")
    try_p.add_argument("--senses", nargs="*", help="значения слова из словаря")
    try_p.set_defaults(func=_try)

    eval_p = sub.add_parser("eval", help="прогон fixtures/translate/cases.json")
    eval_p.set_defaults(func=_eval)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
