"""The outbox relay: reads unpublished events in order and publishes them to Channels.

It runs as its own long-lived process. Like an Erlang supervisor, it never lets one bad
iteration kill it: it logs, pauses and carries on.
"""
import asyncio
import logging

from asgiref.sync import sync_to_async
from channels.layers import get_channel_layer
from django.db import transaction
from django.utils import timezone

from core.events.topics import group_name
from core.models import OutboxEvent

log = logging.getLogger("relay")
BATCH = 200                                   # bounded: never more than 200 rows in memory


def claim_batch() -> list[dict]:
    with transaction.atomic():
        rows = list(OutboxEvent.objects
                    .select_for_update(skip_locked=True)           # two relays can run safely
                    .filter(published_at__isnull=True)
                    .order_by("id")[:BATCH]
                    .values("id", "topic", "event", "payload"))
        if rows:
            OutboxEvent.objects.filter(id__in=[r["id"] for r in rows]).update(published_at=timezone.now())
        return rows


async def publish(rows: list[dict]) -> None:
    layer = get_channel_layer()
    for r in rows:
        await layer.group_send(group_name(r["topic"]), {
            "type": "topic.event", "topic": r["topic"], "event": r["event"],
            "seq": r["id"], "payload": r["payload"],
        })


async def run_forever() -> None:
    backoff = 0.05
    log.info("outbox relay started")
    while True:
        try:
            rows = await sync_to_async(claim_batch)()
            await publish(rows)
            backoff = 0.05 if rows else min(backoff * 2, 1.0)       # idle: slow down to 1 s
            await asyncio.sleep(0 if rows else backoff)
        except Exception:
            log.exception("relay iteration failed")
            await asyncio.sleep(2)
