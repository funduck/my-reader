"""``python -m serve [--dir PATH] [--port 8080] [--lan]``: раздача корня сервиса.

``python -m serve cache clear [--db PATH]`` - очистить кэш переводов.

``python -m serve stats [--db PATH]`` - сводка журнала онлайн-запросов.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from serve.api import ApiConfig
from serve.cache import clear_cache
from serve.requestlog import format_stats
from serve.server import make_server
from serve.translate_api import load_dicts

DEFAULT_DIR = Path(__file__).resolve().parent.parent / "data" / "out"
DEFAULT_DB = Path(__file__).resolve().parent.parent / "data" / "service.sqlite"


def main(argv: list[str] | None = None) -> int:
    args_list = sys.argv[1:] if argv is None else argv
    if args_list[:1] == ["stats"]:
        stats = argparse.ArgumentParser(prog="serve stats", description="Сводка журнала запросов")
        stats.add_argument("--db", type=Path, default=DEFAULT_DB)
        print(format_stats(stats.parse_args(args_list[1:]).db))
        return 0
    if args_list[:2] == ["cache", "clear"]:
        clear = argparse.ArgumentParser(prog="serve cache clear", description="Очистить кэш")
        clear.add_argument("--db", type=Path, default=DEFAULT_DB)
        print(f"удалено записей: {clear_cache(clear.parse_args(args_list[2:]).db)}")
        return 0
    parser = argparse.ArgumentParser(prog="serve", description="Раздача пакетов по HTTP")
    parser.add_argument(
        "--dir", type=Path, default=DEFAULT_DIR, help="корень: manifest.json, packs/"
    )
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--db", type=Path, default=DEFAULT_DB, help="журнал запросов (sqlite)")
    parser.add_argument("--lan", action="store_true", help="слушать 0.0.0.0 вместо 127.0.0.1")
    args = parser.parse_args(args_list)
    manifest = args.dir / "manifest.json"
    if not manifest.is_file():
        print(f"нет {manifest}: сначала python -m build.manifest all", file=sys.stderr)
        return 1
    host = "0.0.0.0" if args.lan else "127.0.0.1"
    dicts, summary = load_dicts(args.dir)
    print(summary)
    try:
        config = ApiConfig.from_env(args.db, dicts)
    except ValueError as e:  # неизвестный OLLAMA_PROMPT
        print(f"ошибка: {e}", file=sys.stderr)
        return 1
    server = make_server(args.dir, host, args.port, config)
    setattr(server, "verbose", True)  # noqa: B010
    if not server.api.config.token:  # type: ignore[attr-defined]
        print("MY_READER_TOKEN не задан: /api/v1/* отвечает 503 api_disabled")
    print(f"раздаю {args.dir} на http://{host}:{args.port}/ (Ctrl+C - стоп)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
