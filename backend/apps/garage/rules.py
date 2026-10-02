"""Business rules for the garage. Every rule has exactly one home, and this is it."""
import re
from decimal import Decimal

from django.core.exceptions import ValidationError
from django.db import transaction
from django.db.models import F, Sum
from django.utils import timezone

from apps.accounts.models import Membership
from apps.garage.models import Job, JobPart
from core.events.outbox import record_event
from core.operations.hooks import after_create, before_create, validate
from core.policies import object_rule

PHONE = re.compile(r"^(0[17]\d{8}|254[17]\d{8})$")
CLOSED = (Job.Status.COLLECTED, Job.Status.CANCELLED)


# ---------------------------------------------------------------- jobs
@before_create("job")
def job_defaults(job: Job, member: Membership):
    job.created_by = member
    job.number = f"{member.tenant.code}-{member.tenant.next_number():04d}"


@validate("job")
def job_rules(job: Job, member: Membership):
    phone = re.sub(r"\s", "", job.rider_phone or "")
    if phone and not PHONE.match(phone):
        raise ValidationError({"rider_phone": ["Use 07XX XXX XXX or 2547XXXXXXXX."]})
    job.rider_phone = phone
    if job.opened_at > timezone.now() + timezone.timedelta(minutes=10):
        raise ValidationError({"opened_at": ["A job cannot be opened in the future."]})
    if job.mechanic_id and job.mechanic.role != Membership.Role.MECHANIC:
        raise ValidationError({"mechanic": ["Choose a mechanic."]})
    job.total = (job.labour or Decimal("0")) + job.parts_total


@object_rule("job.update")
def edit_open_jobs_only(member: Membership, job: Job) -> bool:
    return job.status not in CLOSED


# ---------------------------------------------------------------- parts used
@before_create("jobpart")
def part_used_defaults(line: JobPart, member: Membership):
    line.added_by = member
    if line.job_id and line.job.status in CLOSED:
        raise ValidationError({"job": ["This job is closed. Open a new job instead."]})
    if line.part_id:
        line.unit_price = line.part.price
        line.amount = line.part.price * (line.quantity or 1)
        if line.part.stock < (line.quantity or 1):
            raise ValidationError({"quantity": [f"Only {line.part.stock} {line.part.name} left on the shelf."]})


@after_create("jobpart")
def take_from_shelf_and_total(line: JobPart, member: Membership):
    """One part used changes two other records: the shelf and the job's total."""
    type(line.part).objects.filter(pk=line.part_id).update(stock=F("stock") - line.quantity,
                                                           version=F("version") + 1)
    parts = JobPart.objects.filter(job_id=line.job_id).aggregate(s=Sum("amount"))["s"] or Decimal("0")
    Job.objects.filter(pk=line.job_id).update(parts_total=parts, total=F("labour") + parts,
                                              version=F("version") + 1, updated_at=timezone.now())
    job = Job.objects.only("version").get(pk=line.job_id)
    slug = member.tenant.slug
    record_event(slug, "job", "updated", {"id": str(line.job_id), "version": job.version,
                                          "changed": ["parts_total", "total"]})
    record_event(slug, "part", "updated", {"id": str(line.part_id)})
    assert transaction.get_connection().in_atomic_block
