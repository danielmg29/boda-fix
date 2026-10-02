"""The garage: jobs, the parts used on them, and the parts on the shelf.

As in Book 1, the inner `Adaptive` classes are the ONLY place that says how each model
appears. The Android app reads all of it from the contract. Two settings are new for
mobile: `offline` (may the phone create and edit this while it has no network?) and
`online_actions` (commands that must never be queued, because they need an answer now).
"""
import re
import uuid
from decimal import Decimal

from django.core.validators import MaxValueValidator, MinValueValidator, RegexValidator
from django.db import models
from django.utils import timezone

from core.models import TenantModel, VersionedModel
from core.operations.registry import register

# Kenyan motorcycle plates: KM + two letters, three digits, one letter (e.g. KMFB 482L).
PLATE_RE = re.compile(r"^KM[A-Z]{2} \d{3}[A-Z]$")
plate_validator = RegexValidator(PLATE_RE, "Use the format KMFB 482L.")
MONEY = {"max_digits": 10, "decimal_places": 2}


def normalise_plate(raw: str) -> str:
    compact = re.sub(r"[^A-Za-z0-9]", "", raw or "").upper()
    return f"{compact[:4]} {compact[4:]}" if len(compact) == 8 else (raw or "").strip().upper()


class Part(TenantModel, VersionedModel):
    """A part on the garage shelf, with its selling price."""
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    name = models.CharField(max_length=80)
    price = models.DecimalField("price", **MONEY, validators=[MinValueValidator(Decimal("1.00"))])
    stock = models.PositiveIntegerField("in stock", default=0)
    reorder_at = models.PositiveIntegerField("reorder at", default=2)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name", "id"]
        constraints = [models.UniqueConstraint(fields=["tenant", "name"], name="uniq_part_name")]

    class Adaptive:
        label, label_plural = "Part", "Parts"
        display_field = "name"
        list_fields = ["name", "price", "stock", "reorder_at"]
        filters = {"id": ["in"]}
        search = ["name"]
        widgets = {"price": "currency", "stock": "quantity", "updated_at": "relative-time"}
        units = {"stock": "pcs", "reorder_at": "pcs"}
        field_policies = {"stock": {"write": "part.restock"},      # counting the shelf
                          "price": {"write": "part.price"},        # changing what riders pay
                          "name": {"write": "part.price"}}
        currency = "KES"
        icon, nav_weight = "package", 30

    def __str__(self) -> str:
        return self.name


class Job(TenantModel, VersionedModel):
    """One bike in for repair: the job card a mechanic used to tear from a duplicate book."""
    class Status(models.TextChoices):
        RECEIVED = "received", "Received"
        DIAGNOSING = "diagnosing", "Diagnosing"
        WAITING_PARTS = "waiting_parts", "Waiting parts"
        FIXING = "fixing", "Fixing"
        READY = "ready", "Ready"
        COLLECTED = "collected", "Collected"
        CANCELLED = "cancelled", "Cancelled"

    class Priority(models.TextChoices):
        ROUTINE = "routine", "Routine"
        URGENT = "urgent", "Urgent"

    class Paid(models.TextChoices):
        CASH = "cash", "Cash"
        MPESA = "mpesa", "M-Pesa"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    number = models.CharField("job number", max_length=16, editable=False)
    plate = models.CharField("number plate", max_length=10, validators=[plate_validator])
    bike = models.CharField("bike model", max_length=40, blank=True)
    rider_name = models.CharField("rider", max_length=80)
    rider_phone = models.CharField("rider's phone", max_length=13, blank=True)
    fault = models.TextField("fault reported", max_length=500)
    priority = models.CharField(max_length=8, choices=Priority, default=Priority.ROUTINE)
    status = models.CharField(max_length=14, choices=Status, default=Status.RECEIVED, editable=False)
    mechanic = models.ForeignKey("accounts.Membership", on_delete=models.PROTECT, null=True, blank=True,
                                 related_name="jobs")
    photo = models.CharField("photo", max_length=200, blank=True)
    labour = models.DecimalField("labour", **MONEY, default=Decimal("0.00"),
                                 validators=[MinValueValidator(Decimal("0.00")),
                                             MaxValueValidator(Decimal("100000"))])
    parts_total = models.DecimalField("parts", **MONEY, default=Decimal("0.00"), editable=False)
    total = models.DecimalField("total", **MONEY, default=Decimal("0.00"), editable=False)
    paid_via = models.CharField("paid with", max_length=6, choices=Paid, blank=True)
    notified_at = models.DateTimeField("rider told", null=True, blank=True, editable=False)
    opened_at = models.DateTimeField("opened", default=timezone.now)
    created_by = models.ForeignKey("accounts.Membership", on_delete=models.PROTECT,
                                   related_name="+", editable=False)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-opened_at", "-id"]
        indexes = [models.Index(fields=["tenant", "status", "-opened_at"]),
                   models.Index(fields=["tenant", "plate"])]
        constraints = [models.UniqueConstraint(fields=["tenant", "number"], name="uniq_job_number")]

    class Adaptive:
        label, label_plural = "Job", "Jobs"
        display_field = "plate"
        field_order = ["number", "plate", "bike", "rider_name", "rider_phone", "fault", "priority",
                       "status", "mechanic", "photo", "labour", "parts_total", "total", "paid_via",
                       "notified_at", "opened_at"]
        list_fields = ["plate", "status", "fault", "rider_name", "priority", "total", "opened_at"]
        filters = {"id": ["in"], "status": ["eq", "in"], "priority": ["eq"], "mechanic": ["eq"],
                   "plate": ["eq"], "opened_at": ["gte", "lte"]}
        search = ["plate", "rider_name", "number", "fault"]
        tones = {"status": {"received": "neutral", "diagnosing": "info", "waiting_parts": "warning",
                            "fixing": "primary", "ready": "success", "collected": "neutral",
                            "cancelled": "danger"},
                 "priority": {"routine": "neutral", "urgent": "danger"}}
        widgets = {"number": "code", "plate": "plate", "status": "status", "fault": "textarea",
                   "rider_phone": "phone", "photo": "image", "labour": "currency",
                   "parts_total": "currency", "total": "currency", "opened_at": "relative-time",
                   "notified_at": "relative-time", "updated_at": "relative-time"}
        groups = {"Bike": ["plate", "bike", "rider_name", "rider_phone"],
                  "Fault": ["fault", "priority", "photo"],
                  "Work": ["mechanic", "labour"]}
        roles = {"rider_name": "subtitle", "fault": "title-secondary"}
        help = {"plate": "As written on the bike, for example KMFB 482L.",
                "fault": "What the rider says is wrong, in their words."}
        relation_filters = {"mechanic": {"role": "mechanic", "is_active": "true"}}
        currency = "KES"
        offline = True                         # jobs can be opened and edited with no network
        online_actions = ["notify"]            # telling the rider needs the network now
        icon, nav_weight = "wrench", 10

    def __str__(self) -> str:
        return self.plate

    def clean_fields(self, exclude=None):
        self.plate = normalise_plate(self.plate)      # "kmfb482l" -> "KMFB 482L", before checking
        super().clean_fields(exclude=exclude)


class JobPart(TenantModel):
    """A part used on a job. Like a line on a receipt: added, never edited."""
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    job = models.ForeignKey(Job, on_delete=models.CASCADE, related_name="parts")
    part = models.ForeignKey(Part, on_delete=models.PROTECT, related_name="+")
    quantity = models.PositiveSmallIntegerField(default=1, validators=[MinValueValidator(1),
                                                                       MaxValueValidator(50)])
    unit_price = models.DecimalField("price each", **MONEY, editable=False)
    amount = models.DecimalField(**MONEY, editable=False)
    added_by = models.ForeignKey("accounts.Membership", on_delete=models.PROTECT,
                                 related_name="+", editable=False)
    added_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ["added_at", "id"]
        verbose_name = "part used"
        verbose_name_plural = "parts used"

    class Adaptive:
        label, label_plural = "Part used", "Parts used"
        display_field = "part"
        list_fields = ["part", "quantity", "unit_price", "amount", "added_at"]
        filters = {"id": ["in"], "job": ["eq"]}
        widgets = {"unit_price": "currency", "amount": "currency", "quantity": "quantity",
                   "added_at": "relative-time"}
        units = {"quantity": "pcs"}
        currency = "KES"
        append_only = True
        offline = True
        icon, nav_weight = "package", 90

    def __str__(self) -> str:
        return f"{self.quantity} x {self.part}"


register(Part)
register(Job)
register(JobPart)
