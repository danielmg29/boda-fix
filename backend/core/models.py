"""Kernel models: two building blocks for business models, and two kernel tables."""
from django.db import models
from django.db.models import F
from django.utils import timezone


class TenantModel(models.Model):
    """Every row belongs to exactly one garage (tenant)."""
    tenant = models.ForeignKey("accounts.Organisation", on_delete=models.CASCADE,
                               related_name="+", editable=False)

    class Meta:
        abstract = True


class VersionedModel(models.Model):
    """A number that goes up on every save. Two people cannot both save version 3."""
    version = models.PositiveIntegerField(default=1, editable=False)

    class Meta:
        abstract = True


def conditional_update(model, pk, expected_version: int, changes: dict) -> int:
    """One SQL UPDATE ... WHERE version = expected. Returns 1 on success, 0 if stale."""
    for f in model._meta.concrete_fields:              # .update() skips auto_now, so do it here
        if getattr(f, "auto_now", False):
            changes[f.name] = timezone.now()
    return (model._default_manager
            .filter(pk=pk, version=expected_version)
            .update(**changes, version=F("version") + 1))


class IdempotencyRecord(models.Model):
    """Remembers the answer to a request so a retry gets the same answer, not a duplicate."""
    scope = models.CharField(max_length=160)        # tenant + member + operation
    key = models.CharField(max_length=80)
    fingerprint = models.CharField(max_length=64)   # hash of the request body
    status = models.PositiveSmallIntegerField(null=True)
    body = models.JSONField(null=True)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["scope", "key"], name="uniq_idempotency")]


class OutboxEvent(models.Model):
    """A real-time event, saved in the same transaction as the change that caused it."""
    id = models.BigAutoField(primary_key=True)      # also the sequence number clients replay from
    topic = models.CharField(max_length=160, db_index=True)
    event = models.CharField(max_length=40)
    payload = models.JSONField()
    published_at = models.DateTimeField(null=True, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)
