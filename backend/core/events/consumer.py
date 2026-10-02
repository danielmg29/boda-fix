"""The WebSocket gateway, shaped like a Phoenix Channel.

1. The browser connects with a single-use ticket (never a password or session token).
2. It JOINS topics such as "t:kahawa-coop:m:delivery". Every join is authorised.
3. Events arrive with a sequence number (`seq`). After a reconnect the browser joins again
   with `since`, and missed events are replayed from the outbox.
4. Each socket has a BOUNDED queue. A slow phone that cannot keep up gets one "resync"
   message and refetches, instead of making the server's memory grow forever.
"""
import asyncio
import hashlib
from urllib.parse import parse_qs

from asgiref.sync import sync_to_async
from channels.generic.websocket import AsyncJsonWebsocketConsumer
from django.conf import settings
from django.core.cache import cache

from core.events.topics import group_name, parse_topic
from core.models import OutboxEvent
from core.policies import allows

QUEUE_SIZE = 256
REPLAY_LIMIT = 100


@sync_to_async
def _user(user_id):
    from apps.accounts.models import User
    return User.objects.filter(pk=user_id, is_active=True).first()


@sync_to_async
def _missed(topic: str, since: int) -> list[dict]:
    return list(OutboxEvent.objects.filter(topic=topic, id__gt=since, published_at__isnull=False)
                .order_by("id").values("id", "event", "payload")[: REPLAY_LIMIT + 1])


class TopicConsumer(AsyncJsonWebsocketConsumer):
    async def connect(self):
        headers = dict(self.scope.get("headers", []))
        origin = headers.get(b"origin", b"").decode()
        if origin and origin not in settings.WEB_ORIGINS:
            await self.close(code=4403)
            return
        ticket = parse_qs(self.scope.get("query_string", b"").decode()).get("ticket", [""])[0]
        key = "wst:" + hashlib.sha256(ticket.encode()).hexdigest()
        user_id = await cache.aget(key)
        await cache.adelete(key)                                   # single use
        self.user = await _user(user_id) if user_id else None
        if self.user is None:
            await self.close(code=4401)
            return
        self.groups_joined: set[str] = set()
        self.queue: asyncio.Queue = asyncio.Queue(maxsize=QUEUE_SIZE)
        self.writer = asyncio.create_task(self._drain())
        await self.accept()

    async def disconnect(self, code):
        for g in getattr(self, "groups_joined", set()):
            await self.channel_layer.group_discard(g, self.channel_name)
        if getattr(self, "writer", None):
            self.writer.cancel()                                   # every task has a destructor

    async def _drain(self):
        while True:
            message = await self.queue.get()
            await self.send_json(message)

    def _offer(self, message: dict) -> None:
        try:
            self.queue.put_nowait(message)
        except asyncio.QueueFull:                                  # the overflow policy
            while not self.queue.empty():
                self.queue.get_nowait()
            self.queue.put_nowait({"event": "resync", "topic": message.get("topic")})

    async def receive_json(self, content, **kwargs):
        op, ref = content.get("op"), content.get("ref")
        if op == "ping":
            self._offer({"event": "pong", "ref": ref})
            return
        topic = content.get("topic", "")
        if op == "leave":
            g = group_name(topic)
            self.groups_joined.discard(g)
            await self.channel_layer.group_discard(g, self.channel_name)
            return
        if op != "join":
            self._offer({"event": "reply", "ref": ref, "status": "error", "reason": "unknown op"})
            return
        parsed = parse_topic(topic)
        from core.tenancy import resolve_membership
        member = await resolve_membership(self.user, parsed[0]) if parsed else None
        if member is None or not allows(member, f"{parsed[1]}.list"):
            self._offer({"event": "reply", "ref": ref, "topic": topic, "status": "error",
                         "reason": "forbidden"})
            return
        g = group_name(topic)
        await self.channel_layer.group_add(g, self.channel_name)
        self.groups_joined.add(g)
        self._offer({"event": "reply", "ref": ref, "topic": topic, "status": "ok"})
        since = content.get("since")
        if isinstance(since, int) and since > 0:
            missed = await _missed(topic, since)
            if len(missed) > REPLAY_LIMIT:
                self._offer({"event": "resync", "topic": topic})
            else:
                for r in missed:
                    self._offer({"topic": topic, "event": r["event"], "seq": r["id"], "payload": r["payload"]})

    async def topic_event(self, message):
        """Called by Channels for every group_send from the relay."""
        self._offer({"topic": message["topic"], "event": message["event"],
                     "seq": message["seq"], "payload": message["payload"]})
