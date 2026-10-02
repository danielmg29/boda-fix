"""Changesets, borrowed from Elixir's Ecto: ONE validation pipeline for every write.

cast   -> drop nothing silently: unknown or forbidden fields are errors
apply  -> put parsed values onto a fresh or existing instance (nothing saved yet)
check  -> Django's own validators, then the model's business rules
"""
from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass

from django.core.exceptions import ValidationError

from core.operations.hooks import VALIDATORS
from core.result import ErrorCode, Ok, Result, err


@dataclass(frozen=True, slots=True)
class Changeset:
    instance: object
    changed: list[str]


def changeset(spec, member, data: dict, instance=None,
              prepare: Callable | None = None) -> Result[Changeset]:
    if not isinstance(data, dict):
        return err(ErrorCode.VALIDATION, "expected a JSON object")

    # 1. cast
    unknown = sorted(set(data) - set(spec.fields))
    if unknown:
        return err(ErrorCode.VALIDATION, "unknown fields", {k: ["Unknown field."] for k in unknown})
    writable = spec.writable_fields(member)
    forbidden = sorted(k for k in data if k not in writable)
    if forbidden:
        return err(ErrorCode.FORBIDDEN, "fields not writable",
                   {k: ["You cannot change this field."] for k in forbidden})

    # 2. apply
    obj = instance if instance is not None else spec.model()
    before = _snapshot(obj)
    errors: dict[str, list[str]] = {}
    for name, raw in data.items():
        adapter = spec.field(name)
        parsed = adapter.parse(raw)
        if not isinstance(parsed, Ok):
            errors.update(parsed.error.fields or {})
            continue
        value = parsed.value
        if adapter.type == "relation":
            if value is None:
                setattr(obj, name, None)
                continue
            related = _resolve_relation(adapter, member, value)
            if related is None:
                errors[name] = ["Choose a valid option."]
                continue
            setattr(obj, name, related)
        else:
            setattr(obj, name, value)
    if errors:
        return err(ErrorCode.VALIDATION, "invalid input", errors)
    if hasattr(obj, "tenant_id") and instance is None:
        obj.tenant_id = member.tenant_id

    # 3. check — collect EVERY problem so the form can show them all at once
    problems: dict[str, list[str]] = {}
    trusted = [f.name for f in obj._meta.concrete_fields if not f.editable]   # set by the kernel
    for step in (lambda: prepare and prepare(obj),       # before_create: reference, price...
                 lambda: obj.full_clean(exclude=trusted)):
        try:
            step()
        except ValidationError as exc:
            for k, msgs in _messages(exc).items():
                problems.setdefault(k, []).extend(msgs)
    if not problems and (rule := VALIDATORS.get(spec.key)):
        try:
            rule(obj, member)                      # cross-field business rules
        except ValidationError as exc:
            problems = _messages(exc)
    if problems:
        return err(ErrorCode.VALIDATION, "invalid input", problems)
    after = _snapshot(obj)
    return Ok(Changeset(instance=obj, changed=sorted(k for k in after if after[k] != before[k])))


def _messages(exc: ValidationError) -> dict[str, list[str]]:
    raw = exc.message_dict if hasattr(exc, "error_dict") else {"__all__": exc.messages}
    friendly = {"This field cannot be null.": "This field is required.",
                "This field cannot be blank.": "This field is required."}
    return {k: [friendly.get(m, m) for m in v] for k, v in raw.items()}


def _snapshot(obj) -> dict:
    """Field values before and after, so business rules that update other fields
    (an amount recalculated from a new weight) are saved too."""
    return {f.name: getattr(obj, f.attname) for f in obj._meta.concrete_fields}


def _resolve_relation(adapter, member, pk):
    """Relations are looked up INSIDE the member's garage, never globally."""
    from core.operations.registry import spec_for_model
    related_model = adapter.django_field.related_model
    related_spec = spec_for_model(related_model)
    if related_spec is not None:
        qs = related_spec.scoped_queryset(member)
    else:
        qs = related_model._default_manager.all()
    return qs.filter(pk=pk).first()
