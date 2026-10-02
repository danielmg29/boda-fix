"""Named domain commands: "approve", "reject", "send".

A command is a workflow step, not a field edit. The business function only changes the
record and returns Ok(["changed", "fields"]); the kernel locks the row, checks the
version and the `when` precondition, saves, bumps the version and records the event.
"""
from collections.abc import Callable
from dataclasses import dataclass, field


@dataclass(frozen=True)
class CommandSpec:
    model: str
    name: str
    fn: Callable
    label: str
    policy: str
    when: dict[str, list[str]] = field(default_factory=dict)
    input: tuple[str, ...] = ()
    tone: str = "neutral"
    icon: str = "play"
    confirm: str | None = None

    def to_contract(self) -> dict:
        out = {"name": self.name, "kind": "command", "label": self.label, "policy": self.policy,
               "tone": self.tone, "icon": self.icon}
        if self.when:
            out["when"] = self.when
        if self.input:
            out["input"] = list(self.input)
        if self.confirm:
            out["confirm"] = self.confirm
        return out


_COMMANDS: dict[tuple[str, str], CommandSpec] = {}


def command(model: str, name: str, *, label: str | None = None, when: dict | None = None,
            input: list[str] | None = None, tone: str = "neutral", icon: str = "play",
            confirm: str | None = None):
    def decorator(fn):
        _COMMANDS[(model, name)] = CommandSpec(
            model=model, name=name, fn=fn, label=label or name.capitalize(),
            policy=f"{model}.{name}", when=when or {}, input=tuple(input or ()),
            tone=tone, icon=icon, confirm=confirm)
        return fn
    return decorator


def commands_for(model: str) -> list[str]:
    return [name for (m, name) in _COMMANDS if m == model]


def get_command(model: str, name: str) -> CommandSpec | None:
    return _COMMANDS.get((model, name))
