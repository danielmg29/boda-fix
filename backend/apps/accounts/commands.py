"""Workflow steps for members. Each returns the list of fields it changed."""
from apps.accounts.models import Membership
from core.operations.commands import command
from core.result import ErrorCode, Ok, err


@command("member", "deactivate", label="Deactivate", when={"is_active": ["True"]},
         tone="danger", icon="user-x", confirm="They will lose access to this garage.")
def deactivate(target: Membership, member: Membership, data: dict):
    if target.pk == member.pk:
        return err(ErrorCode.VALIDATION, "You cannot deactivate yourself.")
    target.is_active = False
    return Ok(["is_active"])


@command("member", "reactivate", label="Reactivate", when={"is_active": ["False"]},
         tone="success", icon="user-check")
def reactivate(target: Membership, member: Membership, data: dict):
    target.is_active = True
    return Ok(["is_active"])
