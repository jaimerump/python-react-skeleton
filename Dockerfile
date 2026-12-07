# API / worker / migrations image. One image runs all three (same package, different
# command): `uvicorn app.api.main:app`, `python -m app.worker`, `alembic upgrade head`.
# Two stages: uv builds the venv, then a slim non-root runtime carries just the venv + source.

FROM ghcr.io/astral-sh/uv:python3.12-bookworm AS builder
WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy
# Deps first (cached across source edits).
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project
# Then the project itself.
COPY src/ ./src/
COPY migrations/ ./migrations/
COPY alembic.ini ./
RUN uv sync --frozen --no-dev

FROM python:3.12-slim-bookworm
WORKDIR /app
ARG CACHE_DATE=unset          # bump to force a fresh apt layer for security patches
RUN apt-get update && apt-get dist-upgrade -y \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*
# The virtualenv (an editable install pointing at /app/src) plus the source it points to.
COPY --from=builder /app/.venv /app/.venv
COPY pyproject.toml uv.lock alembic.ini ./
COPY src/ ./src/
COPY migrations/ ./migrations/
ENV PATH="/app/.venv/bin:$PATH"
RUN useradd --create-home --uid 1000 appuser && chown -R appuser /app
USER 1000:1000
EXPOSE 8000
CMD ["uvicorn", "app.api.main:app", "--host", "0.0.0.0", "--port", "8000"]
