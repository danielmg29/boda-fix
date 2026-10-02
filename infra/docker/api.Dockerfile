# The backend image. ONE image runs the API, the WebSocket gateway, the outbox relay and
# the task worker; only the command differs. Same code, same contract, everywhere.
FROM python:3.13-slim AS base
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/opt/venv
# The virtual environment lives OUTSIDE /app, so mounting your code over /app in development
# (compose.yaml) does not hide the installed packages.
COPY --from=ghcr.io/astral-sh/uv:0.9 /uv /usr/local/bin/uv
WORKDIR /app

# 1. dependencies first, so Docker can cache this layer until pyproject.toml/uv.lock change
FROM base AS deps
COPY backend/pyproject.toml backend/uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project

# 2. the application
FROM base AS runtime
RUN useradd --create-home app
COPY --from=deps /opt/venv /opt/venv
COPY backend/ ./
COPY contract/ /contract/
ENV PATH="/opt/venv/bin:$PATH" DJANGO_SETTINGS_MODULE=config.settings.prod
RUN SECRET_KEY=build-only python manage.py collectstatic --noinput
RUN chmod +x /app/start.sh && mkdir -p /media && chown app /media   # uploaded photos live here
USER app
EXPOSE 8000
CMD ["/app/start.sh"]
