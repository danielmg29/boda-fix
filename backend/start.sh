#!/bin/sh
# Start-up for a single small container (Render's free plan has no separate workers):
# migrate, then run the outbox relay and the task worker in the background, then the server.
# On a bigger plan, run each of these as its own service with the same image instead.
set -e
python manage.py migrate --noinput
python manage.py outbox_relay &
python manage.py db_worker &
exec uvicorn config.asgi:application --host 0.0.0.0 --port "${PORT:-8000}" --proxy-headers --forwarded-allow-ips="*"
