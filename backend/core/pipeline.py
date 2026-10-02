"""The request pipeline, borrowed from Elixir's Plug.

One `Conn` value travels through an ordered list of small functions ("plugs"). Each plug
may add something to the Conn or stop the request ("halt"). Cheap checks run first:
rate limit -> who are you -> which garage -> are you allowed.
"""
from __future__ import annotations

import asyncio
import time
import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from functools import wraps

from django.core.cache import cache
from django.http import HttpRequest, JsonResponse

from core.policies import allows
from core.result import ERRORS, ErrorCode
from core.tenancy import resolve_membership


@dataclass(slots=True)
class Conn:
    request: HttpRequest
    request_id: str
    started: float
    user: object | None = None
    member: object | None = None           # the Membership: user + garage + role
    halted: JsonResponse | None = None
    assigns: dict = field(default_factory=dict)

    @property
    def tenant_id(self):
        return self.member.tenant_id

    def halt(self, code: ErrorCode, detail: str = "") -> Conn:
        info = ERRORS[code]
        self.halted = JsonResponse({"code": code, "detail": detail or info["message"],
                                    "fields": {}, "retryable": info["retryable"]},
                                   status=info["status"])
        return self


Plug = Callable[[Conn], Awaitable[Conn]]


def rate_limit(bucket: str, limit: int, window: int = 60) -> Plug:
    async def plug(conn: Conn) -> Conn:
        ip = conn.request.META.get("HTTP_X_FORWARDED_FOR", conn.request.META.get("REMOTE_ADDR", "?"))
        key = f"rl:{bucket}:{ip.split(',')[0].strip()}:{int(time.time()) // window}"
        await cache.aadd(key, 0, timeout=window)          # atomic: only creates if missing
        count = await cache.aincr(key)                    # atomic in Redis
        return conn.halt(ErrorCode.RATE_LIMITED) if count > limit else conn
    return plug


async def authenticate(conn: Conn) -> Conn:
    user = await conn.request.auser()                     # the async-safe way to read the user
    if not user.is_authenticated:
        return conn.halt(ErrorCode.UNAUTHENTICATED)
    conn.user = user
    return conn


async def tenant(conn: Conn) -> Conn:
    slug = conn.assigns.get("tenant")
    member = await resolve_membership(conn.user, slug)
    if member is None:
        return conn.halt(ErrorCode.NOT_FOUND)             # do not even confirm the garage exists
    conn.member = member
    return conn


METHOD_TO_OPERATION = {"GET": "list", "POST": "create"}
ITEM_METHOD_TO_OPERATION = {"GET": "get", "PATCH": "update", "DELETE": "archive"}


async def model_policy(conn: Conn) -> Conn:
    """Derive the permission name from the URL and method. No view types it by hand."""
    from core.operations.registry import is_registered, spec_for
    model = conn.assigns.get("model")
    if not is_registered(model):
        return conn.halt(ErrorCode.NOT_FOUND)
    method = conn.request.method
    if "command" in conn.assigns:
        operation = conn.assigns["command"]
    elif "pk" in conn.assigns:
        operation = ITEM_METHOD_TO_OPERATION.get(method, "get")
    else:
        operation = METHOD_TO_OPERATION.get(method, "list")
    if operation == "get":
        operation = "list"                                # reading one == reading the list
    if operation == "create" and not spec_for(model).creatable:
        return conn.halt(ErrorCode.FORBIDDEN, "These records are not created directly.")
    if not allows(conn.member, f"{model}.{operation}"):
        return conn.halt(ErrorCode.FORBIDDEN)
    return conn


def pipeline(*plugs: Plug, deadline: float = 15.0):
    def decorator(handler: Callable[[Conn], Awaitable[JsonResponse]]):
        @wraps(handler)
        async def view(request: HttpRequest, **kwargs) -> JsonResponse:
            conn = Conn(request=request,
                        request_id=request.headers.get("X-Request-ID", str(uuid.uuid4())),
                        started=time.perf_counter(), assigns=dict(kwargs))
            for plug in plugs:
                conn = await plug(conn)
                if conn.halted is not None:
                    return conn.halted
            try:
                async with asyncio.timeout(deadline):     # every request has a deadline
                    response = await handler(conn)
            except TimeoutError:
                response = conn.halt(ErrorCode.UNAVAILABLE).halted
            response["X-Request-ID"] = conn.request_id
            return response
        return view
    return decorator


# Named pipelines: declared once, reused by every endpoint of the same kind.
public = (rate_limit("public", 20),)
signed_in = (rate_limit("api", 300), authenticate)
tenant_api = (rate_limit("api", 300), authenticate, tenant, model_policy)
