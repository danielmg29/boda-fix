"""The steps a job goes through. Each one changes the job and says which fields changed.

The kernel does the rest: it locks the row, checks the version and the `when`
precondition, saves, bumps the version and records the real-time event.
"""
from django.db import transaction
from django.utils import timezone

from apps.accounts.models import Membership
from apps.garage.models import Job
from core.operations.commands import command
from core.result import ErrorCode, Ok, err

S = Job.Status


@command("job", "diagnose", label="Start diagnosis", when={"status": [S.RECEIVED]},
         tone="info", icon="search")
def diagnose(job: Job, member: Membership, data: dict):
    job.status = S.DIAGNOSING
    changed = ["status"]
    if job.mechanic_id is None and member.role == Membership.Role.MECHANIC:
        job.mechanic = member                    # whoever starts the diagnosis owns the job
        changed.append("mechanic")
    return Ok(changed)


@command("job", "need_parts", label="Waiting for parts", when={"status": [S.DIAGNOSING, S.FIXING]},
         tone="warning", icon="package")
def need_parts(job: Job, member, data: dict):
    job.status = S.WAITING_PARTS
    return Ok(["status"])


@command("job", "fix", label="Start fixing", when={"status": [S.DIAGNOSING, S.WAITING_PARTS]},
         tone="primary", icon="wrench")
def fix(job: Job, member, data: dict):
    job.status = S.FIXING
    return Ok(["status"])


@command("job", "ready", label="Mark ready", when={"status": [S.FIXING]},
         tone="success", icon="check")
def ready(job: Job, member, data: dict):
    if job.total <= 0:
        return err(ErrorCode.VALIDATION, "Add the labour or parts before marking the job ready.",
                   {"labour": ["Enter the labour charge."]})
    job.status = S.READY
    return Ok(["status"])


@command("job", "collect", label="Rider collected", when={"status": [S.READY]},
         input=["paid_via"], tone="success", icon="hand-coins",
         confirm="The bike leaves the garage and the job is closed.")
def collect(job: Job, member, data: dict):
    if not data.get("paid_via"):
        return err(ErrorCode.VALIDATION, "How did the rider pay?", {"paid_via": ["Choose cash or M-Pesa."]})
    job.status = S.COLLECTED
    job.paid_via = data["paid_via"]
    return Ok(["status", "paid_via"])


@command("job", "cancel", label="Cancel job", when={"status": [S.RECEIVED, S.DIAGNOSING, S.WAITING_PARTS]},
         tone="danger", icon="x", confirm="The job is closed without any work charged.")
def cancel(job: Job, member, data: dict):
    job.status = S.CANCELLED
    return Ok(["status"])


@command("job", "notify", label="Tell the rider", when={"status": [S.READY]},
         tone="primary", icon="message-square")
def notify(job: Job, member: Membership, data: dict):
    if not job.rider_phone:
        return err(ErrorCode.VALIDATION, "There is no phone number for this rider.",
                   {"rider_phone": ["Add the rider's phone first."]})
    from apps.garage.tasks import send_sms
    text = (f"{member.tenant.name}: your bike {job.plate} is ready. "
            f"Total KES {job.total:,.0f}. Job {job.number}.")
    transaction.on_commit(lambda: send_sms.enqueue(job.rider_phone, text))
    job.notified_at = timezone.now()
    return Ok(["notified_at"])
