"""Statistics declared once on the backend and rendered by any dashboard.

    @statistic("job.today", model="job", items=[...])
    def today(qs): return {...}

`qs` is already scoped to the member's garage AND role, because it comes from the same
scoped_queryset the list uses.
"""
from collections.abc import Callable
from dataclasses import dataclass

from asgiref.sync import sync_to_async

from core.http import respond
from core.pipeline import authenticate, pipeline, rate_limit, tenant
from core.policies import allows
from core.result import Ok


@dataclass(frozen=True)
class Statistic:
    name: str
    model: str
    label: str
    items: tuple[dict, ...]
    fn: Callable

    def to_contract(self) -> dict:
        return {"name": self.name, "model": self.model, "label": self.label, "items": list(self.items)}


STATISTICS: dict[str, Statistic] = {}


def statistic(name: str, *, model: str, label: str, items: list[dict]):
    def decorator(fn):
        STATISTICS[name] = Statistic(name, model, label, tuple(items), fn)
        return fn
    return decorator


def _compute(member) -> dict:
    from core.operations.registry import spec_for
    out = {}
    for s in STATISTICS.values():
        if allows(member, f"{s.model}.list"):
            values = s.fn(spec_for(s.model).scoped_queryset(member))
            out[s.name] = {k: (str(v) if v is not None else "0") for k, v in values.items()}
    return out


@pipeline(rate_limit("api", 300), authenticate, tenant)
async def stats_view(conn):
    return respond(Ok(await sync_to_async(_compute)(conn.member)))
