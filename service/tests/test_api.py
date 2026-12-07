"""T-154: онлайн-API ``/api/v1/*`` на настоящем сервере, свободный порт 127.0.0.1."""

from __future__ import annotations

import http.client
import json
import shutil
import sqlite3
import threading
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from pathlib import Path

import pytest

from build import manifest
from serve.__main__ import main as serve_main
from serve.api import MAX_BODY, ROUTES, ApiConfig, Reply
from serve.requestlog import RequestLog
from serve.server import make_server

FIXTURES = Path(__file__).resolve().parent.parent / "fixtures"
TOKEN = "s3cret-token"
AUTH = {"Authorization": f"Bearer {TOKEN}"}


class Clock:
    def __init__(self) -> None:
        self.now = 1000.0

    def __call__(self) -> float:
        return self.now


@pytest.fixture
def root(tmp_path: Path) -> Path:
    served = tmp_path / "root"
    shutil.copytree(FIXTURES / "packs", served / "packs")
    manifest.write_root_manifest(served)
    return served


@contextmanager
def running(root: Path, config: ApiConfig) -> Iterator[int]:
    server = make_server(root, "127.0.0.1", 0, config)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield server.server_address[1]
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)


@pytest.fixture
def db(tmp_path: Path) -> Path:
    return tmp_path / "data" / "service.sqlite"


@pytest.fixture
def clock() -> Clock:
    return Clock()


@pytest.fixture
def port(root: Path, db: Path, clock: Clock) -> Iterator[int]:
    config = _custom(db, clock, 60)
    with running(root, config) as p:
        yield p


def _req(
    port: int,
    path: str,
    method: str = "GET",
    headers: dict[str, str] | None = None,
    body: bytes | None = None,
) -> tuple[int, dict]:
    con = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    try:
        con.request(method, path, body=body, headers=headers or {})
        resp = con.getresponse()
        raw = resp.read()
        return resp.status, json.loads(raw) if raw.startswith(b"{") else {}
    finally:
        con.close()


def test_health_ok(port: int) -> None:
    status, body = _req(port, "/api/v1/health", headers=AUTH)
    assert status == 200
    assert body == {"ok": True, "providers": {"ollama": False, "deepl": False}}


@pytest.mark.parametrize(
    "headers",
    [{}, {"Authorization": "Bearer wrong"}, {"Authorization": "Bearer "}, {"Authorization": TOKEN}],
)
def test_bad_token(port: int, headers: dict[str, str]) -> None:
    assert _req(port, "/api/v1/health", headers=headers) == (401, {"error": "bad_token"})


def test_api_disabled_without_token(root: Path) -> None:
    with running(root, ApiConfig(token=None)) as port:
        assert _req(port, "/api/v1/health", headers=AUTH) == (503, {"error": "api_disabled"})
        assert _req(port, "/api/v1/health") == (503, {"error": "api_disabled"})


def test_token_from_env(root: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("MY_READER_TOKEN", TOKEN)
    monkeypatch.setenv("MY_READER_RATE_LIMIT", "2")
    server = make_server(root, "127.0.0.1", 0)
    try:
        assert server.api.config.token == TOKEN  # type: ignore[attr-defined]
        assert server.api.config.rate_limit == 2  # type: ignore[attr-defined]
    finally:
        server.server_close()


def test_body_too_large(port: int) -> None:
    ok = json.dumps({"text": "x" * (MAX_BODY - 100)}).encode()
    assert len(ok) <= MAX_BODY
    big = b'{"text": "' + b"x" * MAX_BODY + b'"}'
    with_post = {**AUTH, "Content-Type": "application/json"}
    status, body = _req(port, "/api/v1/echo", "POST", with_post, big)
    assert (status, body) == (413, {"error": "too_long"})


def test_not_json(port: int, tmp_path: Path) -> None:
    assert _req(port, "/api/v1/echo", "POST", AUTH, b"not json") == (400, {"error": "bad_request"})
    assert _req(port, "/api/v1/echo", "POST", AUTH, b"[1]") == (400, {"error": "bad_request"})
    assert _req(port, "/api/v1/echo", "POST", AUTH, b"\xff\xfe") == (400, {"error": "bad_request"})
    assert _req(port, "/api/v1/echo", "POST", AUTH, b"") == (400, {"error": "bad_request"})


def test_unknown_path(port: int) -> None:
    assert _req(port, "/api/v1/nope", headers=AUTH) == (404, {"error": "not_found"})
    assert _req(port, "/api/v1/health", "POST", AUTH, b"{}") == (404, {"error": "not_found"})


def test_rate_limit_and_window(port: int, clock: Clock) -> None:
    for _ in range(60):
        assert _req(port, "/api/v1/health", headers=AUTH)[0] == 200
    assert _req(port, "/api/v1/health", headers=AUTH) == (429, {"error": "rate_limit"})
    clock.now += 61
    assert _req(port, "/api/v1/health", headers=AUTH)[0] == 200


def test_packs_without_token(port: int) -> None:
    con = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    try:
        con.request("GET", "/manifest.json")
        resp = con.getresponse()
        assert resp.status == 200
        resp.read()
    finally:
        con.close()


def _custom(db: Path, clock: Clock, rate_limit: int = 2) -> ApiConfig:
    def echo(body: dict) -> tuple[int, dict]:
        return 200, {"got": body}

    def boom(_body: dict) -> tuple[int, dict]:
        raise RuntimeError("boom")

    def cached(body: dict) -> Reply:
        return Reply(200, {"ok": True}, provider="ollama", cached=bool(body.get("cached")))

    routes = {
        **ROUTES,
        ("POST", "/api/v1/echo"): echo,
        ("POST", "/api/v1/boom"): boom,
        ("POST", "/api/v1/cached"): cached,
    }
    return ApiConfig(
        token=TOKEN, rate_limit=rate_limit, log=RequestLog(db), clock=clock, routes=routes
    )


def test_custom_routes_errors_and_cached(
    root: Path, db: Path, clock: Clock, caplog: pytest.LogCaptureFixture
) -> None:
    with running(root, _custom(db, clock)) as port:
        status, body = _req(port, "/api/v1/echo", "POST", AUTH, '{"текст": "да"}'.encode())
        assert (status, body) == (200, {"got": {"текст": "да"}})
        with caplog.at_level("ERROR", logger="serve.api"):
            assert _req(port, "/api/v1/boom", "POST", AUTH, b"{}") == (500, {"error": "internal"})
        assert "RuntimeError" in caplog.text  # стек в логе
        assert TOKEN not in caplog.text
        # лимит 2 уже выбран; ответы «из кэша» слот возвращают
        clock.now += 61
        for _ in range(5):
            assert _req(port, "/api/v1/cached", "POST", AUTH, b'{"cached": true}')[0] == 200
        assert _req(port, "/api/v1/cached", "POST", AUTH, b"{}")[0] == 200
        assert _req(port, "/api/v1/cached", "POST", AUTH, b"{}")[0] == 200
        assert _req(port, "/api/v1/cached", "POST", AUTH, b"{}")[0] == 429


def test_request_log(
    root: Path, db: Path, clock: Clock, capsys: pytest.CaptureFixture[str]
) -> None:
    with running(root, _custom(db, clock, 60)) as port:
        _req(port, "/api/v1/health", headers=AUTH)
        _req(port, "/api/v1/echo", "POST", AUTH, b'{"text": "SECRET-BOOK-TEXT"}')
        _req(port, "/api/v1/cached", "POST", AUTH, b'{"cached": true}')
        _req(port, "/api/v1/health", headers={"Authorization": "Bearer wrong-token"})
    con = sqlite3.connect(db)
    try:
        rows = con.execute(
            "SELECT path, status, provider, cached, duration_ms FROM request_log ORDER BY id"
        ).fetchall()
        dump = "\n".join(con.iterdump())
    finally:
        con.close()
    assert [r[:4] for r in rows] == [
        ("/api/v1/health", 200, None, 0),
        ("/api/v1/echo", 200, None, 0),
        ("/api/v1/cached", 200, "ollama", 1),
        ("/api/v1/health", 401, None, 0),
    ]
    assert all(r[4] >= 0 for r in rows)
    for secret in ("SECRET-BOOK-TEXT", TOKEN, "wrong-token"):
        assert secret not in dump

    assert serve_main(["stats", "--db", str(db)]) == 0
    out = capsys.readouterr().out
    assert "/api/v1/health" in out
    assert "/api/v1/cached" in out
    assert "100%" in out  # кэш


def test_stats_without_log(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    assert serve_main(["stats", "--db", str(tmp_path / "none.sqlite")]) == 0
    assert "нет журнала" in capsys.readouterr().out


def test_routes_type() -> None:
    handler: Callable[[dict], object] = ROUTES[("GET", "/api/v1/health")]
    assert handler({}) == (200, {"ok": True, "providers": {"ollama": False, "deepl": False}})
