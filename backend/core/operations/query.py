"""Parse, don't validate: turn a raw query string into a typed ListQuery exactly once.

Only filters declared in the model's Adaptive class are accepted (so nobody can filter on
`password__startswith`), page sizes are clamped, and the cursor is signed so it cannot
be forged.
"""
from __future__ import annotations

from dataclasses import dataclass

from django.core import signing
from django.db.models import Q

from core.result import ErrorCode, Ok, Result, err

OPERATORS = {"eq": "exact", "in": "in", "gte": "gte", "lte": "lte", "isnull": "isnull"}
RESERVED = {"limit", "after", "search"}


@dataclass(frozen=True, slots=True)
class ListQuery:
    q: Q
    search: str | None
    limit: int
    after: tuple | None


def parse_query(spec, params) -> Result[ListQuery]:
    q = Q()
    for raw_key in params.keys():
        if raw_key in RESERVED:
            continue
        name, _, op = raw_key.partition("__")
        op = op or "eq"
        allowed = spec.filters.get(name, ())
        if op not in allowed:
            return err(ErrorCode.VALIDATION, f"cannot filter on {raw_key}", {raw_key: ["Filter not allowed."]})
        # ?status__in=a,b and ?status__in=a&status__in=b both work
        raw = ",".join(params.getlist(raw_key)) if hasattr(params, "getlist") else params[raw_key]
        parsed = spec.field(name).parse_filter(op, raw)
        if not isinstance(parsed, Ok):
            return parsed
        lookup = f"{name}_id" if spec.field(name).type == "relation" and op != "isnull" else name
        q &= Q(**{f"{lookup}__{OPERATORS[op]}": parsed.value})

    try:
        limit = int(params.get("limit", spec.default_page_size))
    except ValueError:
        limit = spec.default_page_size
    limit = max(1, min(limit, spec.max_page_size))                 # bounded, always

    after = None
    if token := params.get("after"):
        try:
            after = tuple(signing.loads(token, salt=f"cursor:{spec.key}", max_age=3600))
        except signing.BadSignature:
            return err(ErrorCode.VALIDATION, "invalid cursor", {"after": ["Invalid cursor."]})
    search = (params.get("search") or "").strip()[:80] or None     # search terms are bounded too
    return Ok(ListQuery(q=q, search=search, limit=limit, after=after))
