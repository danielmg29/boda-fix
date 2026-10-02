"""Idempotency keys, borrowed from Stripe's API.

A phone on a weak network sends "record delivery", times out, and sends it again. Both
requests carry the same Idempotency-Key header, so the second one gets the first one's
answer instead of creating a second delivery.
"""
import hashlib
import json
from datetime import timedelta

from django.db import IntegrityError, transaction
from django.utils import timezone

from core.models import IdempotencyRecord


def fingerprint(payload) -> str:
    return hashlib.sha256(json.dumps(payload, sort_keys=True, default=str).encode()).hexdigest()


def scope_for(member, model_key: str, operation: str) -> str:
    return f"{member.tenant_id}:{member.pk}:{model_key}.{operation}"


def claim(scope: str, key: str, payload):
    """Call inside the write transaction. Returns (record, None) or (None, (status, body))."""
    fp = fingerprint(payload)
    try:
        with transaction.atomic():                 # a savepoint: a clash must not
            rec = IdempotencyRecord.objects.create(scope=scope, key=key[:80], fingerprint=fp)
        return rec, None                           # break the outer transaction
    except IntegrityError:
        rec = IdempotencyRecord.objects.select_for_update().get(scope=scope, key=key[:80])
        if rec.fingerprint != fp:
            return None, (422, {"code": "VALIDATION", "detail": "Idempotency-Key reused with a different body",
                                "fields": {}, "retryable": False})
        if rec.status is None:
            return None, (409, {"code": "CONFLICT", "detail": "This request is still in progress.",
                                "fields": {}, "retryable": True})
        return None, (rec.status, rec.body)


def complete(rec, status: int, body) -> None:
    if rec is not None:
        rec.status, rec.body = status, body
        rec.save(update_fields=["status", "body"])


def purge_expired() -> int:
    deleted, _ = IdempotencyRecord.objects.filter(
        created_at__lt=timezone.now() - timedelta(hours=24)).delete()
    return deleted
