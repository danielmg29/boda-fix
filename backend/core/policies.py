"""The policy registry: who may do what, written once, as data.

Permissions are strings like "delivery.approve". A role holds a set of them; "delivery.*"
means every delivery permission and "*" means everything. Object rules refine a
permission for one specific record ("a clerk may edit a delivery only while it is
still recorded").
"""
from collections.abc import Callable

ROLE_PERMISSIONS: dict[str, set[str]] = {}
ROLE_LABELS: dict[str, str] = {}
OBJECT_RULES: dict[str, Callable[[object, object], bool]] = {}


def define_roles(roles: dict[str, dict]) -> None:
    """Called once by the accounts app: {"manager": {"label": ..., "permissions": {...}}}."""
    ROLE_PERMISSIONS.clear()
    ROLE_LABELS.clear()
    for name, spec in roles.items():
        ROLE_PERMISSIONS[name] = set(spec["permissions"])
        ROLE_LABELS[name] = spec["label"]


def object_rule(*permissions: str):
    def decorator(fn):
        for p in permissions:
            OBJECT_RULES[p] = fn
        return fn
    return decorator


def role_has(role: str, permission: str) -> bool:
    perms = ROLE_PERMISSIONS.get(role, set())
    prefix = permission.split(".")[0] + ".*"
    return "*" in perms or permission in perms or prefix in perms


def allows(membership, permission: str, obj=None) -> bool:
    """The one question every part of the backend asks."""
    if membership is None or not role_has(membership.role, permission):
        return False
    rule = OBJECT_RULES.get(permission)
    return True if (rule is None or obj is None) else bool(rule(membership, obj))


def allowed_actions(spec, membership, obj) -> list[str]:
    """Which actions may this member run on this record NOW? Sent to the UI as `_can`."""
    from core.operations.commands import get_command
    names = [*spec.commands] if spec.append_only else ["update", *spec.commands]
    out = []
    for n in names:
        cmd = get_command(spec.key, n)
        if cmd and any(str(getattr(obj, f)) not in values for f, values in cmd.when.items()):
            continue                                  # the precondition says "not in this state"
        if allows(membership, f"{spec.key}.{n}", obj):
            out.append(n)
    return out


def export_policies() -> dict:
    return {
        "roles": [{"name": r, "label": ROLE_LABELS[r], "permissions": sorted(p)}
                  for r, p in ROLE_PERMISSIONS.items()],
    }
