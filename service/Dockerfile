# Сервис My reader: раздача пакетов и онлайн-API (python -m serve).
# Данные (data/out, data/stardict, data/service.sqlite) не входят в образ:
# docker-compose.yml монтирует ./data в /app/data.
FROM ghcr.io/astral-sh/uv:python3.12-bookworm-slim

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    PYTHONUNBUFFERED=1

WORKDIR /app

COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --frozen --no-dev

COPY build ./build
COPY dicts ./dicts
COPY serve ./serve
COPY translate ./translate

EXPOSE 8080
CMD ["uv", "run", "--frozen", "--no-dev", "python", "-m", "serve", "--lan", "--port", "8080"]
