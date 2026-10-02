"""FieldAdapter: one object per model field that knows how to describe, parse and show it.

This is where a Django field becomes a contract entry. Nothing here knows about deliveries
or payouts; it only knows about field *kinds*.
"""
from __future__ import annotations

import uuid
from dataclasses import dataclass, field
from datetime import date, datetime
from decimal import Decimal, InvalidOperation

from django.core.validators import MaxValueValidator, MinValueValidator, RegexValidator
from django.db import models
from django.utils.dateparse import parse_date, parse_datetime

from core.result import ErrorCode, Ok, Result, err

DEFAULT_WIDGETS = {
    "uuid": "hidden", "string": "text", "text": "textarea", "email": "email",
    "integer": "number", "decimal": "decimal", "boolean": "switch", "date": "date",
    "datetime": "datetime", "enum": "select", "relation": "relation",
}


def field_type(f: models.Field) -> str:
    if f.choices:
        return "enum"
    if isinstance(f, models.ForeignKey):
        return "relation"
    if isinstance(f, models.UUIDField):
        return "uuid"
    if isinstance(f, models.EmailField):
        return "email"
    if isinstance(f, models.TextField):
        return "text"
    if isinstance(f, models.CharField):
        return "string"
    if isinstance(f, models.BooleanField):
        return "boolean"
    if isinstance(f, models.DecimalField):
        return "decimal"
    if isinstance(f, (models.IntegerField, models.BigAutoField)):
        return "integer"
    if isinstance(f, models.DateTimeField):
        return "datetime"
    if isinstance(f, models.DateField):
        return "date"
    return "string"


@dataclass
class FieldAdapter:
    name: str
    type: str
    widget: str
    label: str
    required: bool
    read_only: bool
    secret: bool = False
    django_field: models.Field | None = None
    source: str | None = None              # computed fields: "user.email"
    extra: dict = field(default_factory=dict)

    # ---- construction -------------------------------------------------------------
    @classmethod
    def for_field(cls, f: models.Field, adaptive, weight: int) -> FieldAdapter:
        t = field_type(f)
        read_only = (not f.editable or f.primary_key or getattr(f, "auto_now", False)
                     or getattr(f, "auto_now_add", False) or f.name in getattr(adaptive, "read_only", ()))
        has_default = f.has_default() or f.null or getattr(f, "blank", False)
        widget = getattr(adaptive, "widgets", {}).get(f.name, DEFAULT_WIDGETS[t])
        extra: dict = {"weight": weight}
        if getattr(f, "max_length", None) and t in ("string", "text", "email"):
            extra["maxLength"] = f.max_length
        if t == "decimal":
            extra["maxDigits"], extra["decimalPlaces"] = f.max_digits, f.decimal_places
        for v in f.validators:
            if isinstance(v, MinValueValidator):
                extra["min"] = str(v.limit_value)
            if isinstance(v, MaxValueValidator):
                extra["max"] = str(v.limit_value)
            if isinstance(v, RegexValidator):        # clients mirror the rule for instant feedback
                extra["pattern"] = v.regex.pattern
                extra["patternMessage"] = str(v.message)
        if t == "enum":
            tones = getattr(adaptive, "tones", {}).get(f.name, {})
            extra["choices"] = [{"value": str(v), "label": str(lbl), "tone": tones.get(str(v), "neutral")}
                                for v, lbl in f.choices]
        if f.has_default() and not callable(f.default):
            d = f.default
            extra["default"] = str(d) if isinstance(d, Decimal) else d
        if t == "relation":
            extra["relationModel"] = f.related_model     # resolved to a key at export time
            if f.name in getattr(adaptive, "relation_filters", {}):
                extra["relationFilter"] = adaptive.relation_filters[f.name]
        help_text = getattr(adaptive, "help", {}).get(f.name) or str(f.help_text or "")
        if help_text:
            extra["help"] = help_text
        if f.name in getattr(adaptive, "units", {}):
            extra["unit"] = adaptive.units[f.name]
        if widget == "currency":
            extra["currency"] = getattr(adaptive, "currency", "KES")
        for group, names in getattr(adaptive, "groups", {}).items():
            if f.name in names:
                extra["group"] = group
        if f.name in getattr(adaptive, "field_policies", {}):
            extra["fieldPolicy"] = adaptive.field_policies[f.name]
        if f.name in getattr(adaptive, "roles", {}):
            extra["role"] = adaptive.roles[f.name]       # "subtitle", "owner", ... (slot hints)
        return cls(name=f.name, type=t, widget=widget,
                   label=str(f.verbose_name)[:1].upper() + str(f.verbose_name)[1:],
                   required=not read_only and not has_default,
                   read_only=read_only, secret=f.name in getattr(adaptive, "secret", ()),
                   django_field=f, extra=extra)

    @classmethod
    def computed(cls, name: str, source: str, spec: dict, weight: int) -> FieldAdapter:
        t = spec.get("type", "string")
        return cls(name=name, type=t, widget=spec.get("widget", DEFAULT_WIDGETS[t]),
                   label=spec.get("label", name.replace("_", " ").capitalize()),
                   required=False, read_only=True, source=source, extra={"weight": weight})

    # ---- reading values out of a model instance --------------------------------------
    def value_of(self, obj):
        if self.source:                                  # "user.email" -> obj.user.email
            v = obj
            for part in self.source.split("."):
                v = getattr(v, part, None) if v is not None else None
            return self.to_json(v)
        if self.type == "relation":
            related = getattr(obj, self.name, None)
            if related is None:
                return None
            from core.operations.registry import display_of
            return {"id": str(related.pk), "display": display_of(related)}
        return self.to_json(getattr(obj, self.name))

    @staticmethod
    def to_json(v):
        if isinstance(v, Decimal):
            return str(v)                                 # money never becomes a float
        if isinstance(v, (datetime, date)):
            return v.isoformat()
        if isinstance(v, uuid.UUID):
            return str(v)
        return v

    # ---- parsing untrusted input (parse, don't validate) -----------------------------
    def parse(self, raw) -> Result:
        if raw is None or (raw == "" and self.type not in ("string", "text", "email")):
            return Ok(None)                               # an empty number/date means "no value"
        try:
            match self.type:
                case "string" | "text" | "email" | "enum":
                    return Ok(str(raw).strip())
                case "integer":
                    return Ok(int(raw))
                case "decimal":
                    if isinstance(raw, float):
                        raw = repr(raw)
                    return Ok(Decimal(str(raw)))
                case "boolean":
                    if isinstance(raw, bool):
                        return Ok(raw)
                    return Ok(str(raw).lower() in ("1", "true", "yes", "on"))
                case "datetime":
                    v = parse_datetime(str(raw))
                    return Ok(v) if v else err(ErrorCode.VALIDATION, "bad datetime",
                                               {self.name: ["Enter a valid date and time."]})
                case "date":
                    v = parse_date(str(raw))
                    return Ok(v) if v else err(ErrorCode.VALIDATION, "bad date",
                                               {self.name: ["Enter a valid date."]})
                case "relation" | "uuid":
                    return Ok(str(uuid.UUID(str(raw))))
        except (ValueError, InvalidOperation, TypeError):
            pass
        return err(ErrorCode.VALIDATION, f"invalid {self.name}", {self.name: ["Enter a valid value."]})

    def parse_filter(self, op: str, raw: str) -> Result:
        if op == "in":
            values = []
            for part in raw.split(","):
                parsed = self.parse(part)
                if not isinstance(parsed, Ok):
                    return parsed
                values.append(parsed.value)
            return Ok(values)
        if op == "isnull":
            return Ok(raw.lower() in ("1", "true", "yes"))
        if self.type == "relation":
            return self.parse(raw)
        return self.parse(raw)

    # ---- describing the field in the contract ----------------------------------------
    def to_contract(self, key_for_model) -> dict:
        out = {"name": self.name, "type": self.type, "widget": self.widget, "label": self.label}
        if self.required:
            out["required"] = True
        if self.read_only:
            out["readOnly"] = True
        for k, v in self.extra.items():
            if k == "relationModel":
                out.setdefault("relation", {})["model"] = key_for_model(v)
            elif k == "relationFilter":
                out.setdefault("relation", {})["filter"] = v
            else:
                out[k] = v
        return out
