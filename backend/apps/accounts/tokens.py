"""Sign-in for phones: short access tokens and single-use, rotating refresh tokens.

Browsers keep an HttpOnly session cookie (Book 1). A phone app cannot use cookies well, so
it gets two strings instead:

* an ACCESS token, valid for ten minutes, sent as `Authorization: Bearer <token>`;
* a REFRESH token, valid for thirty days and usable once, kept in the Android Keystore.
"""
import hashlib
import secrets
import uuid
from datetime import timedelta

from django.conf import settings
from django.core import signing
from django.db import transaction
from django.utils import timezone

from apps.accounts.models import RefreshToken, User

ACCESS_SALT = "boda.access"
CHALLENGE_SALT = "boda.verify"


def _hash(raw: str) -> str:
    return hashlib.sha256(raw.encode()).hexdigest()


def issue_pair(user: User, family: uuid.UUID | None = None, device: str = "") -> dict:
    raw = secrets.token_urlsafe(48)
    RefreshToken.objects.create(
        user=user, token_hash=_hash(raw), family=family or uuid.uuid4(), device=device[:80],
        expires_at=timezone.now() + timedelta(days=settings.AC_TOKENS["refresh_days"]))
    access = signing.dumps({"u": str(user.pk)}, salt=ACCESS_SALT, compress=True)
    return {"status": "signed_in", "access": access, "refresh": raw,
            "accessExpiresIn": settings.AC_TOKENS["access_seconds"]}


def user_id_from_access(token: str) -> str | None:
    try:
        data = signing.loads(token, salt=ACCESS_SALT, max_age=settings.AC_TOKENS["access_seconds"])
    except signing.BadSignature:              # includes SignatureExpired
        return None
    return data.get("u")


def rotate(raw: str) -> dict | None:
    with transaction.atomic():
        tok = (RefreshToken.objects.select_for_update().select_related("user")
               .filter(token_hash=_hash(raw or "")).first())
        if tok is None or tok.expires_at < timezone.now() or not tok.user.is_active:
            return None
        if tok.used_at is not None:           # reuse means theft: revoke the whole family
            RefreshToken.objects.filter(family=tok.family).delete()
            return None
        tok.used_at = timezone.now()
        tok.save(update_fields=["used_at"])
        return issue_pair(tok.user, family=tok.family, device=tok.device)


def revoke(raw: str) -> None:
    tok = RefreshToken.objects.filter(token_hash=_hash(raw or "")).first()
    if tok is not None:
        RefreshToken.objects.filter(family=tok.family).delete()


def challenge_for(user: User) -> str:
    """A signed, short-lived note saying "this person is half-way through signing in"."""
    return signing.dumps({"u": str(user.pk)}, salt=CHALLENGE_SALT)


def user_id_from_challenge(challenge: str) -> str | None:
    try:
        return signing.loads(challenge or "", salt=CHALLENGE_SALT,
                             max_age=settings.AC_AUTH["code_ttl_seconds"]).get("u")
    except signing.BadSignature:
        return None
