"""Builds the contract: one JSON document that describes everything a client needs.

The output is deterministic (sorted keys, no timestamps) so `git diff` shows only real
changes. Only REGISTERED models appear.
"""
from django.conf import settings

from core.operations.commands import get_command
from core.operations.registry import all_specs, spec_for_model
from core.policies import export_policies
from core.result import ERRORS
from core.stats import STATISTICS


def _key_for_model(model) -> str | None:
    spec = spec_for_model(model)
    return spec.key if spec else None


def model_contract(spec) -> dict:
    fields = []
    for name, f in spec.fields.items():
        entry = f.to_contract(_key_for_model)
        if name in spec.filters:
            entry["filter"] = list(spec.filters[name])
        fields.append(entry)

    actions = []
    if spec.creatable:
        actions.append({"name": "create", "kind": "create", "label": f"New {spec.label.lower()}",
                        "policy": f"{spec.key}.create", "tone": "primary", "icon": "plus"})
    if not spec.append_only:
        actions.append({"name": "update", "kind": "update", "label": "Edit",
                        "policy": f"{spec.key}.update", "tone": "neutral", "icon": "pencil"})
    for name in spec.commands:
        entry = get_command(spec.key, name).to_contract()
        if name in spec.online_actions:
            entry["online"] = True                    # a phone must never queue this one
        actions.append(entry)
    if spec.exportable:
        actions.append({"name": "export", "kind": "export", "label": "Export CSV",
                        "policy": f"{spec.key}.list", "tone": "neutral", "icon": "download"})

    return {
        "key": spec.key,
        "label": spec.label,
        "labelPlural": spec.label_plural,
        "displayField": spec.display_field,
        "icon": spec.icon,
        "navWeight": spec.nav_weight,
        "appendOnly": spec.append_only,
        "offline": spec.offline,
        "list": {"fields": list(spec.list_fields), "defaultPageSize": spec.default_page_size,
                 "maxPageSize": spec.max_page_size},
        "ordering": list(spec.ordering),
        "search": list(spec.search),
        "fields": fields,
        "actions": actions,
        "events": {"topic": f"t:{{tenant}}:m:{spec.key}", "kinds": ["created", "updated"]},
    }


def build_contract() -> dict:
    return {
        "meta": {"contractVersion": settings.AC_CONTRACT_VERSION, "apiBase": "/api/v1",
                 "mediaBase": settings.MEDIA_URL, "generatedBy": "manage.py contract export"},
        "auth": {"mode": settings.AC_AUTH["mode"], "verification": list(settings.AC_AUTH["verification"]),
                 "tokens": {"accessSeconds": settings.AC_TOKENS["access_seconds"],
                            "refreshDays": settings.AC_TOKENS["refresh_days"]}},
        "limits": {"maxBodyBytes": settings.DATA_UPLOAD_MAX_MEMORY_SIZE,
                   "maxUploadBytes": settings.AC_MAX_UPLOAD_BYTES},
        "errors": {code.value: dict(info) for code, info in ERRORS.items()},
        "policies": export_policies(),
        "models": {spec.key: model_contract(spec) for spec in all_specs()},
        "stats": {name: s.to_contract() for name, s in sorted(STATISTICS.items())},
    }
