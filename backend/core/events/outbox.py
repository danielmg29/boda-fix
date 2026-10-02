"""The transactional outbox.

Instead of shouting "a delivery was approved!" straight to the WebSocket (and losing the
message if the server dies a millisecond later), we write the event into a table in the
SAME database transaction as the approval. Either both are saved or neither is. A relay
process then reads the table and publishes.
"""
from django.db import transaction

from core.events.topics import model_topic
from core.models import OutboxEvent


def record_event(tenant_slug: str, model_key: str, event: str, payload: dict) -> None:
    assert transaction.get_connection().in_atomic_block, "outbox write outside a transaction"
    OutboxEvent.objects.create(topic=model_topic(tenant_slug, model_key), event=event, payload=payload)
