"""Small, named places where business rules plug into the shared operations.

    @scope("delivery")          -> narrow what a member may see
    @before_create("delivery")  -> fill in defaults (reference number, price) before saving
    @after_create("payout")     -> link related rows after saving
    @validate("delivery")       -> cross-field business rules, on create AND update

Each registry maps a model key to ONE function, so a rule always has exactly one home.
"""
from collections.abc import Callable

SCOPES: dict[str, Callable] = {}
BEFORE_CREATE: dict[str, Callable] = {}
AFTER_CREATE: dict[str, Callable] = {}
VALIDATORS: dict[str, Callable] = {}


def _registrar(table: dict):
    def factory(key: str):
        def decorator(fn):
            if key in table:
                raise RuntimeError(f"{fn.__name__}: {key} already has a hook here")
            table[key] = fn
            return fn
        return decorator
    return factory


scope = _registrar(SCOPES)
before_create = _registrar(BEFORE_CREATE)
after_create = _registrar(AFTER_CREATE)
validate = _registrar(VALIDATORS)
