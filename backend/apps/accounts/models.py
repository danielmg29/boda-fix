"""People and garages.

A User is a person who can sign in. An Organisation is a garage (our "tenant").
A Membership joins the two and carries the person's ROLE in that garage, so the
same person can be a mechanic in one garage and the owner of another.
"""
import hashlib
import secrets
import uuid
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.models import AbstractBaseUser, BaseUserManager, PermissionsMixin
from django.db import models
from django.utils import timezone

from core.models import TenantModel, VersionedModel
from core.operations.registry import register


class UserManager(BaseUserManager):
    def create_user(self, email: str, password: str | None = None, **extra):
        if not email:
            raise ValueError("An email address is required.")
        user = self.model(email=self.normalize_email(email.strip()).lower(), **extra)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email: str, password: str, **extra):
        extra.update(is_staff=True, is_superuser=True, email_verified_at=timezone.now())
        return self.create_user(email, password, **extra)


class User(AbstractBaseUser, PermissionsMixin):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    email = models.EmailField(unique=True)
    display_name = models.CharField(max_length=120, blank=True)
    email_verified_at = models.DateTimeField(null=True, blank=True)
    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)
    date_joined = models.DateTimeField(default=timezone.now)

    objects = UserManager()
    USERNAME_FIELD = "email"
    REQUIRED_FIELDS: list[str] = []

    def __str__(self) -> str:
        return self.email


class Organisation(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    name = models.CharField(max_length=120)
    slug = models.SlugField(max_length=60, unique=True)
    code = models.CharField(max_length=4, help_text="Prefix for job numbers, e.g. OTM")
    receipt_counter = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    def next_number(self) -> int:
        """Race-safe counter: lock this row, add one, return the new value."""
        org = Organisation.objects.select_for_update().get(pk=self.pk)
        org.receipt_counter += 1
        org.save(update_fields=["receipt_counter"])
        return org.receipt_counter

    def __str__(self) -> str:
        return self.name


class Membership(TenantModel, VersionedModel):
    class Role(models.TextChoices):
        OWNER = "owner", "Owner"
        MECHANIC = "mechanic", "Mechanic"
        FRONT_DESK = "front_desk", "Front desk"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                             related_name="memberships", editable=False)
    display_name = models.CharField("name", max_length=120)
    role = models.CharField(max_length=12, choices=Role, default=Role.MECHANIC)
    phone = models.CharField("phone", max_length=13, blank=True,
                             help_text="Format 07XX XXX XXX or 2547XXXXXXXX.")
    is_active = models.BooleanField("active", default=True, editable=False)
    joined_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["display_name", "id"]
        constraints = [models.UniqueConstraint(fields=["user", "tenant"], name="uniq_member")]

    class Adaptive:
        label, label_plural = "Member", "Members"
        display_field = "display_name"
        list_fields = ["display_name", "role", "phone", "email", "is_active"]
        filters = {"role": ["eq", "in"], "is_active": ["eq"]}
        search = ["display_name", "phone", "user__email"]
        tones = {"role": {"owner": "primary", "mechanic": "info", "front_desk": "neutral"}}
        widgets = {"is_active": "status-boolean", "phone": "phone"}
        computed = {"email": ("user.email", {"type": "email", "label": "Email"})}
        field_policies = {"role": {"write": "member.invite"}}
        hidden = ["user"]
        creatable = False                      # people join through invitations
        icon, nav_weight = "users", 40

    def __str__(self) -> str:
        return self.display_name


class Invitation(TenantModel):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    email = models.EmailField()
    role = models.CharField(max_length=12, choices=Membership.Role, default=Membership.Role.MECHANIC)
    display_name = models.CharField("name", max_length=120)
    token_hash = models.CharField(max_length=64, unique=True, editable=False)
    expires_at = models.DateTimeField(editable=False)
    accepted_at = models.DateTimeField(null=True, blank=True, editable=False)
    invited_by = models.ForeignKey(Membership, on_delete=models.SET_NULL, null=True,
                                   editable=False, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at", "-id"]

    class Adaptive:
        label, label_plural = "Invitation", "Invitations"
        display_field = "email"
        list_fields = ["display_name", "email", "role", "invited_by", "expires_at", "accepted_at"]
        filters = {"role": ["eq"]}
        search = ["email", "display_name"]
        tones = {"role": {"owner": "primary", "mechanic": "info", "front_desk": "neutral"}}
        widgets = {"expires_at": "relative-time", "accepted_at": "relative-time"}
        computed = {"invite_url": ("invite_url", {"type": "string", "widget": "copy-link",
                                                  "label": "Invite link (shown once)"})}
        hidden = ["token_hash"]
        append_only = True                     # invitations are created, never edited
        icon, nav_weight = "mail", 45

    @staticmethod
    def hash_token(raw: str) -> str:
        return hashlib.sha256(raw.encode()).hexdigest()

    def issue_token(self) -> str:
        """Creates a random token, stores only its hash, and returns the raw token once."""
        raw = secrets.token_urlsafe(32)
        self.token_hash = self.hash_token(raw)
        self.expires_at = timezone.now() + timedelta(days=7)
        return raw


class EmailCode(models.Model):
    """A six-digit verification code. Only the hash is stored."""
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    code_hash = models.CharField(max_length=64)
    expires_at = models.DateTimeField()
    attempts = models.PositiveSmallIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)


register(Membership, key="member")
register(Invitation, key="invitation")


class RefreshToken(models.Model):
    """A phone's long-lived sign-in. Only the hash is stored; each one can be used ONCE.

    Using a refresh token returns a new pair. If an already-used token comes back, someone
    copied it: the whole family (every token descended from the first sign-in) is revoked.
    """
    id = models.BigAutoField(primary_key=True)
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    token_hash = models.CharField(max_length=64, unique=True)
    family = models.UUIDField(db_index=True)
    device = models.CharField(max_length=80, blank=True)
    expires_at = models.DateTimeField()
    used_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
