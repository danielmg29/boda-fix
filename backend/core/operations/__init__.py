"""The shared operations: list, get, create, update and run_command.

ONE implementation serves every registered model. Reads use Django's async ORM. Writes put
all their database work in one synchronous function inside one transaction, and cross
into it once with sync_to_async, because Django transactions are synchronous.
"""
from __future__ import annotations

import uuid

from asgiref.sync import sync_to_async
from django.db import IntegrityError, transaction

from core.events.outbox import record_event
from core.models import conditional_update
from core.operations import idempotency as idem
from core.operations.changeset import changeset
from core.operations.commands import get_command
from core.operations.hooks import AFTER_CREATE, BEFORE_CREATE
from core.operations.keyset import after_q, decode_values, encode_cursor
from core.operations.query import parse_query
from core.operations.registry import spec_for
from core.operations.serialize import serialize
from core.policies import allows
from core.result import Err, ErrorCode, Ok, Result, err

STALE = "Someone else changed this record. Reload and try again."


# ---------------------------------------------------------------- reads
async def list_(key: str, member, params) -> Result[dict]:
    spec = spec_for(key)
    parsed = parse_query(spec, params)
    if isinstance(parsed, Err):
        return parsed
    q = parsed.value
    qs = spec.scoped_queryset(member).filter(q.q).order_by(*spec.ordering)
    if q.search and spec.search:
        qs = qs.filter(spec.search_q(q.search))
    if q.after:
        qs = qs.filter(after_q(spec.ordering, decode_values(spec, q.after)))
    rows = [r async for r in qs[: q.limit + 1]]       # one extra row tells us "there is more"
    has_more = len(rows) > q.limit
    rows = rows[: q.limit]
    return Ok({
        "data": [serialize(spec, r, member) for r in rows],
        "next": encode_cursor(spec, rows[-1]) if has_more and rows else None,
        "limit": q.limit,
    })


async def get(key: str, member, pk) -> Result[dict]:
    spec = spec_for(key)
    obj = await spec.scoped_queryset(member).filter(pk=pk).afirst()
    if obj is None:
        return err(ErrorCode.NOT_FOUND, f"{spec.label} not found")
    return Ok(serialize(spec, obj, member))


# ---------------------------------------------------------------- create
def _client_id(spec, data):
    """Offline-capable models accept an `id` chosen by the phone (a UUID), so a record made
    with no network keeps the same ID forever, and a retried create cannot make a twin."""
    if not isinstance(data, dict) or "id" not in data:
        return data, None
    if not spec.offline:
        return data, err(ErrorCode.VALIDATION, "id is chosen by the server", {"id": ["Unknown field."]})
    data = dict(data)
    raw = data.pop("id")
    try:
        return data, str(uuid.UUID(str(raw)))
    except (ValueError, TypeError):
        return data, err(ErrorCode.VALIDATION, "invalid id", {"id": ["Enter a valid UUID."]})


def _create_sync(spec, member, data, idempotency_key):
    with transaction.atomic():
        rec = None
        if idempotency_key:
            rec, replay = idem.claim(idem.scope_for(member, spec.key, "create"), idempotency_key, data)
            if replay:
                return ("replay", replay)
        data, client_id = _client_id(spec, data)
        if isinstance(client_id, Err):
            transaction.set_rollback(True)
            return ("result", client_id)
        hook = BEFORE_CREATE.get(spec.key)

        def prepare(obj):
            if client_id:
                obj.pk = client_id                  # the phone chose the ID while offline
            if hook:
                hook(obj, member)
        cs = changeset(spec, member, data, prepare=prepare)
        if isinstance(cs, Err):
            transaction.set_rollback(True)          # also forgets the idempotency claim
            return ("result", cs)
        obj = cs.value.instance
        try:
            with transaction.atomic():
                obj.save()
        except IntegrityError:
            transaction.set_rollback(True)
            return ("result", err(ErrorCode.DUPLICATE, "a record with these values exists"))
        if after := AFTER_CREATE.get(spec.key):
            after(obj, member)
        body = serialize(spec, obj, member)
        record_event(member.tenant.slug, spec.key, "created",
                     {"id": body["id"], "version": body.get("version", 1)})
        idem.complete(rec, 201, body)
        return ("result", Ok(body))


async def create(key: str, member, data: dict, idempotency_key: str | None = None) -> Result[dict] | tuple:
    spec = spec_for(key)
    kind, value = await sync_to_async(_create_sync)(spec, member, data, idempotency_key)
    return value if kind == "result" else ("replay", value)


# ---------------------------------------------------------------- update
def _locked(spec, member, pk):
    return (spec.scoped_queryset(member).select_for_update(of=("self",)).filter(pk=pk).first())


def _save_changes(spec, member, obj, expected_version: int, changed: list[str], event: str):
    changes = {name: getattr(obj, name) for name in changed}
    if conditional_update(spec.model, obj.pk, expected_version, changes) == 0:
        return err(ErrorCode.CONFLICT, STALE)
    obj = spec.scoped_queryset(member).get(pk=obj.pk)          # fresh copy, new version
    body = serialize(spec, obj, member)
    record_event(member.tenant.slug, spec.key, event,
                 {"id": body["id"], "version": body.get("version"), "changed": changed})
    return Ok(body)


def _update_sync(spec, member, pk, data, expected_version):
    with transaction.atomic():
        obj = _locked(spec, member, pk)
        if obj is None:
            return err(ErrorCode.NOT_FOUND, f"{spec.label} not found")
        if not allows(member, f"{spec.key}.update", obj):
            return err(ErrorCode.FORBIDDEN, "You cannot edit this record now.")
        if obj.version != expected_version:
            return err(ErrorCode.CONFLICT, STALE)
        cs = changeset(spec, member, data, instance=obj)
        if isinstance(cs, Err):
            return cs
        return _save_changes(spec, member, obj, expected_version, cs.value.changed, "updated")


async def update(key: str, member, pk, data: dict, expected_version: int) -> Result[dict]:
    spec = spec_for(key)
    if spec.append_only:
        return err(ErrorCode.FORBIDDEN, f"{spec.label} records cannot be edited")
    return await sync_to_async(_update_sync)(spec, member, pk, data, expected_version)


# ---------------------------------------------------------------- commands
def _command_sync(spec, member, pk, name, data, expected_version, idempotency_key):
    cmd = get_command(spec.key, name)
    with transaction.atomic():
        rec = None
        if idempotency_key:
            rec, replay = idem.claim(idem.scope_for(member, spec.key, name), idempotency_key,
                                     {"pk": str(pk), "data": data})
            if replay:
                return ("replay", replay)
        obj = _locked(spec, member, pk)
        if obj is None:
            return ("result", err(ErrorCode.NOT_FOUND, f"{spec.label} not found"))
        if not allows(member, cmd.policy, obj):
            return ("result", err(ErrorCode.FORBIDDEN, "You cannot do that to this record."))
        if obj.version != expected_version:
            return ("result", err(ErrorCode.CONFLICT, STALE))
        for field_name, allowed_values in cmd.when.items():        # the precondition
            if str(getattr(obj, field_name)) not in allowed_values:
                return ("result", err(ErrorCode.CONFLICT, f"{cmd.label} is not possible right now."))
        inputs = {}
        for field_name in cmd.input:
            parsed = spec.field(field_name).parse((data or {}).get(field_name))
            if isinstance(parsed, Err):
                return ("result", parsed)
            inputs[field_name] = parsed.value
        outcome = cmd.fn(obj, member, inputs)
        if isinstance(outcome, Err):
            return ("result", outcome)
        value = outcome.value
        changed, extra = (value, {}) if isinstance(value, list) else (value["changed"], value.get("extra", {}))
        result = _save_changes(spec, member, obj, expected_version, changed, "updated")
        if isinstance(result, Ok) and extra:
            result = Ok({**result.value, "_extra": extra})
        if isinstance(result, Ok):
            idem.complete(rec, 200, result.value)
        else:
            transaction.set_rollback(True)                          # undo the command's side effects
        return ("result", result)


async def run_command(key: str, member, pk, name: str, data: dict, expected_version: int,
                      idempotency_key: str | None = None):
    spec = spec_for(key)
    if get_command(key, name) is None:
        return err(ErrorCode.NOT_FOUND, f"{spec.label} has no command {name}")
    kind, value = await sync_to_async(_command_sync)(spec, member, pk, name, data, expected_version,
                                                     idempotency_key)
    return value if kind == "result" else ("replay", value)
