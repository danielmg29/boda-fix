"""The operation registry: the backend's single list of what is exposed.

A model that is not registered has no routes, no contract entry and no events.
`register(Model)` reads the model's inner `Adaptive` class once and builds a ModelSpec.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from functools import cached_property

from django.db import models
from django.db.models import Q

from core.operations.fields import FieldAdapter

_REGISTRY: dict[str, ModelSpec] = {}


@dataclass(frozen=True)
class ModelSpec:
    key: str
    model: type[models.Model]
    adaptive: type
    label: str
    label_plural: str
    display_field: str
    list_fields: tuple[str, ...]
    ordering: tuple[str, ...]
    filters: dict[str, tuple[str, ...]]
    search: tuple[str, ...]
    default_page_size: int = 25
    max_page_size: int = 100
    append_only: bool = False
    creatable: bool = True
    exportable: bool = False
    icon: str = "circle"
    nav_weight: int = 50
    select_related: tuple[str, ...] = ()
    max_export_rows: int = 50_000
    field_policies: dict[str, dict[str, str]] = field(default_factory=dict)
    offline: bool = False                     # may a phone create/edit this with no network?
    online_actions: tuple[str, ...] = ()      # commands that are never queued on a phone

    # ---- fields --------------------------------------------------------------------
    @cached_property
    def fields(self) -> dict[str, FieldAdapter]:
        hidden = set(getattr(self.adaptive, "hidden", ())) | {"tenant"}
        order = list(getattr(self.adaptive, "field_order", ()))
        concrete = [f for f in self.model._meta.concrete_fields if f.name not in hidden]
        concrete.sort(key=lambda f: order.index(f.name) if f.name in order else len(order))
        out: dict[str, FieldAdapter] = {}
        for i, f in enumerate(concrete):
            out[f.name] = FieldAdapter.for_field(f, self.adaptive, weight=(i + 1) * 10)
        for j, (name, (source, spec)) in enumerate(getattr(self.adaptive, "computed", {}).items()):
            out[name] = FieldAdapter.computed(name, source, spec, weight=1000 + j)
        return out

    @property
    def commands(self) -> tuple[str, ...]:
        from core.operations.commands import commands_for
        return tuple(commands_for(self.key))

    def field(self, name: str) -> FieldAdapter:
        return self.fields[name]

    def can_read_field(self, member, name: str) -> bool:
        from core.policies import role_has
        need = self.field_policies.get(name, {}).get("read")
        return need is None or role_has(member.role, need)

    def writable_fields(self, member) -> set[str]:
        from core.policies import role_has
        out = set()
        for name, f in self.fields.items():
            if f.read_only or f.source:
                continue
            need = self.field_policies.get(name, {}).get("write")
            if need is None or role_has(member.role, need):
                out.add(name)
        return out

    # ---- querying ------------------------------------------------------------------
    def scoped_queryset(self, member):
        from core.operations.hooks import SCOPES
        qs = self.model._default_manager.all()
        if hasattr(self.model, "tenant_id"):
            qs = qs.filter(tenant_id=member.tenant_id)      # tenancy on EVERY query
        fks = [f.name for f in self.model._meta.concrete_fields
               if isinstance(f, models.ForeignKey) and f.name != "tenant"]
        if fks or self.select_related:
            qs = qs.select_related(*fks, *self.select_related)
        if scope := SCOPES.get(self.key):                         # e.g. a role that sees only its own rows
            qs = scope(qs, member)
        return qs.fetch_mode(models.FETCH_PEERS)                  # Django 6.1: no N+1 surprises

    def search_q(self, term: str) -> Q:
        q = Q()
        for name in self.search:
            q |= Q(**{f"{name}__icontains": term})
        return q


def register(model: type[models.Model], *, key: str | None = None) -> type[models.Model]:
    a = model.Adaptive
    k = key or model._meta.model_name
    meta = model._meta
    _REGISTRY[k] = ModelSpec(
        key=k, model=model, adaptive=a,
        label=getattr(a, "label", str(meta.verbose_name).title()),
        label_plural=getattr(a, "label_plural", str(meta.verbose_name_plural).title()),
        display_field=getattr(a, "display_field", "id"),
        list_fields=tuple(a.list_fields),
        ordering=tuple(meta.ordering or ("-pk",)),
        filters={n: tuple(ops) for n, ops in getattr(a, "filters", {}).items()},
        search=tuple(getattr(a, "search", ())),
        default_page_size=getattr(a, "default_page_size", 25),
        max_page_size=getattr(a, "max_page_size", 100),
        append_only=getattr(a, "append_only", False),
        creatable=getattr(a, "creatable", True),
        exportable=getattr(a, "exportable", False),
        icon=getattr(a, "icon", "circle"),
        nav_weight=getattr(a, "nav_weight", 50),
        select_related=tuple(getattr(a, "select_related", ())),
        field_policies=getattr(a, "field_policies", {}),
        offline=getattr(a, "offline", False),
        online_actions=tuple(getattr(a, "online_actions", ())),
    )
    return model


def is_registered(key: str | None) -> bool:
    return key in _REGISTRY


def spec_for(key: str) -> ModelSpec:
    return _REGISTRY[key]


def spec_for_model(model) -> ModelSpec | None:
    for spec in _REGISTRY.values():
        if spec.model is model:
            return spec
    return None


def all_specs() -> list[ModelSpec]:
    return sorted(_REGISTRY.values(), key=lambda s: (s.nav_weight, s.key))


def display_of(obj) -> str:
    spec = spec_for_model(type(obj))
    if spec is None:
        return str(obj)
    return str(getattr(obj, spec.display_field, obj))
