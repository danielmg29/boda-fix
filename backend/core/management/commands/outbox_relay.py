import asyncio

from django.core.management.base import BaseCommand

from core.events.relay import run_forever


class Command(BaseCommand):
    help = "Publish outbox events to WebSocket subscribers, forever."

    def handle(self, *args, **opts):
        asyncio.run(run_forever())
