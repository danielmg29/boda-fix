"""Turns a model instance into the JSON the clients receive.

Every record carries `_can`: the actions THIS member may run on THIS record, decided on
the server. The UI shows buttons from `_can`; it never guesses from the role.
"""
from core.policies import allowed_actions


def serialize(spec, obj, member) -> dict:
    out: dict = {}
    for name, adapter in spec.fields.items():
        if adapter.secret or not spec.can_read_field(member, name):
            continue
        out[name] = adapter.value_of(obj)
    out["id"] = str(obj.pk)
    if hasattr(obj, "version"):
        out["version"] = obj.version
    out["_display"] = str(getattr(obj, spec.display_field, obj.pk))
    out["_can"] = allowed_actions(spec, member, obj)
    return out
