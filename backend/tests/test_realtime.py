"""The WebSocket gateway: tickets, authorised joins, live events and replay."""
import hashlib

import pytest
from asgiref.sync import sync_to_async
from channels.testing import WebsocketCommunicator
from django.core.cache import cache

from config.asgi import application
from core.events.relay import claim_batch, publish
from core.events.topics import model_topic
from tests.conftest import job_body

pytestmark = [pytest.mark.django_db(transaction=True), pytest.mark.asyncio]


async def connect(member):
    raw = "ticket-" + str(member.pk)
    await cache.aset("wst:" + hashlib.sha256(raw.encode()).hexdigest(), str(member.user_id), timeout=30)
    ws = WebsocketCommunicator(application, f"/ws/?ticket={raw}")
    connected, _ = await ws.connect()
    return ws, connected


async def test_no_ticket_no_socket(garage):
    ws = WebsocketCommunicator(application, "/ws/?ticket=nope")
    connected, _ = await ws.connect()
    assert not connected


async def test_cannot_join_another_garages_topic(garage, other_garage):
    ws, _ = await connect(garage.owner)
    await ws.send_json_to({"op": "join", "topic": model_topic(other_garage.org.slug, "job"), "ref": "1"})
    reply = await ws.receive_json_from()
    assert reply["status"] == "error"
    await ws.disconnect()


async def test_events_arrive_live_and_can_be_replayed(garage, client_for):
    topic = model_topic(garage.org.slug, "job")
    ws, connected = await connect(garage.owner)
    assert connected
    await ws.send_json_to({"op": "join", "topic": topic, "ref": "1"})
    assert (await ws.receive_json_from())["status"] == "ok"

    desk = await sync_to_async(client_for)(garage.desk)
    await sync_to_async(desk.post)(f"{garage.base}/job/", job_body(), content_type="application/json")
    rows = await sync_to_async(claim_batch)()          # what the relay process does
    await publish(rows)
    event = await ws.receive_json_from(timeout=2)
    assert event["event"] == "created" and event["topic"] == topic
    await ws.disconnect()

    ws2, _ = await connect(garage.owner)               # reconnect and ask for what we missed
    await ws2.send_json_to({"op": "join", "topic": topic, "ref": "2", "since": event["seq"] - 1})
    assert (await ws2.receive_json_from())["status"] == "ok"
    replayed = await ws2.receive_json_from()
    assert replayed["seq"] == event["seq"]
    await ws2.disconnect()


def test_the_channel_layer_reads_longer_than_it_waits():
    """redis-py 8 made 5 s the default read timeout, the same as Channels' blocking wait,
    so every WebSocket dropped after about 5 s. The layer's own timeout must be longer.
    (Tests use an in-memory layer, so this reads the real setting from base.py.)"""
    from channels_redis.core import RedisChannelLayer

    from config.settings import base
    assert base.CHANNEL_REDIS["socket_timeout"] > RedisChannelLayer.brpop_timeout
