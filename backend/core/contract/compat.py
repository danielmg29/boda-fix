"""Decides how big a contract change is, using the rules of semantic versioning.

BREAKING (major): something an old app relies on disappeared or got stricter.
ADDITIVE (minor): something new appeared; old apps simply ignore it.
PRESENTATIONAL (patch): only words, colours or icons changed.
"""
from dataclasses import dataclass
from enum import IntEnum


class Change(IntEnum):
    PRESENTATIONAL = 1
    ADDITIVE = 2
    BREAKING = 3


@dataclass(frozen=True)
class Diff:
    kind: Change
    path: str
    detail: str


def _by(items: list[dict], key: str = "name") -> dict:
    return {i[key]: i for i in items}


def classify(old: dict, new: dict) -> list[Diff]:
    out: list[Diff] = []
    old_models, new_models = old.get("models", {}), new.get("models", {})
    for m in old_models.keys() - new_models.keys():
        out.append(Diff(Change.BREAKING, f"models.{m}", "model removed"))
    for m in new_models.keys() - old_models.keys():
        out.append(Diff(Change.ADDITIVE, f"models.{m}", "model added"))
    for m in old_models.keys() & new_models.keys():
        a, b = old_models[m], new_models[m]
        fa, fb = _by(a["fields"]), _by(b["fields"])
        for f in fa.keys() - fb.keys():
            out.append(Diff(Change.BREAKING, f"models.{m}.fields.{f}", "field removed"))
        for f in fb.keys() - fa.keys():
            kind = Change.BREAKING if fb[f].get("required") else Change.ADDITIVE
            out.append(Diff(kind, f"models.{m}.fields.{f}", "field added"))
        for f in fa.keys() & fb.keys():
            x, y = fa[f], fb[f]
            if x["type"] != y["type"]:
                out.append(Diff(Change.BREAKING, f"models.{m}.fields.{f}", "type changed"))
            if y.get("required") and not x.get("required"):
                out.append(Diff(Change.BREAKING, f"models.{m}.fields.{f}", "became required"))
            if (y.get("maxLength") or 10**9) < (x.get("maxLength") or 10**9):
                out.append(Diff(Change.BREAKING, f"models.{m}.fields.{f}", "maxLength narrowed"))
            old_choices = {c["value"] for c in x.get("choices", [])}
            new_choices = {c["value"] for c in y.get("choices", [])}
            if old_choices - new_choices:
                out.append(Diff(Change.BREAKING, f"models.{m}.fields.{f}", "choice removed"))
            if new_choices - old_choices:
                out.append(Diff(Change.ADDITIVE, f"models.{m}.fields.{f}", "choice added"))
            rest_x = {k: v for k, v in x.items() if k not in ("type", "required", "maxLength", "choices")}
            rest_y = {k: v for k, v in y.items() if k not in ("type", "required", "maxLength", "choices")}
            if rest_x != rest_y or x.get("choices") != y.get("choices") and old_choices == new_choices:
                out.append(Diff(Change.PRESENTATIONAL, f"models.{m}.fields.{f}", "presentation changed"))
        aa, ab = _by(a["actions"]), _by(b["actions"])
        for n in aa.keys() - ab.keys():
            out.append(Diff(Change.BREAKING, f"models.{m}.actions.{n}", "action removed"))
        for n in ab.keys() - aa.keys():
            out.append(Diff(Change.ADDITIVE, f"models.{m}.actions.{n}", "action added"))
        rest_a = {k: v for k, v in a.items() if k not in ("fields", "actions")}
        rest_b = {k: v for k, v in b.items() if k not in ("fields", "actions")}
        if rest_a != rest_b or [aa[n] for n in aa.keys() & ab.keys()] != [ab[n] for n in aa.keys() & ab.keys()]:
            out.append(Diff(Change.PRESENTATIONAL, f"models.{m}", "model settings changed"))
    for block in ("auth", "limits", "errors", "policies", "stats"):
        if old.get(block) != new.get(block):
            out.append(Diff(Change.ADDITIVE, block, f"{block} changed"))
    return out


def required_version(old_version: str, diffs: list[Diff]) -> str:
    major, minor, patch = (int(p) for p in old_version.split("."))
    worst = max((d.kind for d in diffs), default=None)
    if worst is Change.BREAKING:
        return f"{major + 1}.0.0"
    if worst is Change.ADDITIVE:
        return f"{major}.{minor + 1}.0"
    if worst is Change.PRESENTATIONAL:
        return f"{major}.{minor}.{patch + 1}"
    return old_version


def version_tuple(v: str) -> tuple[int, ...]:
    return tuple(int(p) for p in v.split("."))
