"""Keyset ("cursor") pagination.

Offset pagination says "skip 10,000 rows, then give me 25" and the database must walk
past all 10,000. Keyset pagination says "give me 25 rows that come after this one",
which costs the same on page 1 and page 400.
"""
from django.core import signing
from django.db.models import Q


def _name_and_desc(term: str) -> tuple[str, bool]:
    return (term[1:], True) if term.startswith("-") else (term, False)


def after_q(ordering: tuple[str, ...], values: tuple) -> Q:
    """(a < x) OR (a = x AND b < y) ... for descending terms (> for ascending)."""
    q = Q()
    for i, term in enumerate(ordering):
        name, desc = _name_and_desc(term)
        clause = Q(**{f"{name}__{'lt' if desc else 'gt'}": values[i]})
        for j in range(i):
            prev, _ = _name_and_desc(ordering[j])
            clause &= Q(**{prev: values[j]})
        q |= clause
    return q


def encode_cursor(spec, obj) -> str:
    values = [str(getattr(obj, _name_and_desc(t)[0])) for t in spec.ordering]
    return signing.dumps(values, salt=f"cursor:{spec.key}")


def decode_values(spec, raw: tuple) -> tuple:
    """Turn the strings in a cursor back into typed values (datetimes, UUIDs...)."""
    out = []
    for term, value in zip(spec.ordering, raw, strict=True):
        name, _ = _name_and_desc(term)
        parsed = spec.field(name).parse(value)
        out.append(parsed.value)
    return tuple(out)
