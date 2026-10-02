"""Sign up, verify, sign in, sign out, "who am I", invitations and WebSocket tickets.

The browser keeps only an HttpOnly session cookie that JavaScript cannot read. There are no
tokens in localStorage.
"""
import hashlib
import secrets
from datetime import timedelta

from asgiref.sync import sync_to_async
from django.conf import settings
from django.contrib.auth import aauthenticate, alogin, alogout, password_validation
from django.core.cache import cache
from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
from django.middleware.csrf import get_token
from django.utils import timezone
from django.utils.text import slugify
from django.views.decorators.csrf import csrf_exempt

from apps.accounts.models import EmailCode, Invitation, Membership, Organisation, User
from apps.accounts.tasks import send_email
from core.http import respond
from core.operations.views import read_json
from core.pipeline import pipeline, public, rate_limit, signed_in
from core.result import ErrorCode, Ok, err


def _hash(raw: str) -> str:
    return hashlib.sha256(raw.encode()).hexdigest()


def _needs_verification(user: User) -> bool:
    return "email" in settings.AC_AUTH["verification"] and user.email_verified_at is None


def _send_code(user: User) -> None:
    code = f"{secrets.randbelow(1_000_000):06d}"
    EmailCode.objects.filter(user=user).delete()
    EmailCode.objects.create(user=user, code_hash=_hash(code),
                             expires_at=timezone.now() + timedelta(seconds=settings.AC_AUTH["code_ttl_seconds"]))
    send_email.enqueue("Your Boda Fix code",
                       f"Your verification code is {code}. It expires in 10 minutes.", user.email)


def _unique_slug(name: str) -> str:
    base = slugify(name)[:50] or "garage"
    slug, n = base, 1
    while Organisation.objects.filter(slug=slug).exists():
        n += 1
        slug = f"{base}-{n}"
    return slug


@pipeline(rate_limit("public", 60))
async def csrf(conn):
    """The web app calls this once so Django sets the csrftoken cookie."""
    get_token(conn.request)
    return respond(Ok({"ok": True}))


def _register_sync(data: dict):
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    name = (data.get("display_name") or "").strip()
    garage = (data.get("organisation") or "").strip()
    errors = {}
    if "@" not in email:
        errors["email"] = ["Enter a valid email address."]
    if not name:
        errors["display_name"] = ["Tell us your name."]
    if len(garage) < 3:
        errors["organisation"] = ["Enter your garage's name."]
    try:
        password_validation.validate_password(password)
    except ValidationError as exc:
        errors["password"] = list(exc.messages)
    if errors:
        return err(ErrorCode.VALIDATION, "invalid input", errors), None
    try:
        with transaction.atomic():
            user = User.objects.create_user(email, password, display_name=name)
            org = Organisation.objects.create(name=garage, slug=_unique_slug(garage),
                                              code=(slugify(garage).replace("-", "")[:3] or "GAR").upper())
            Membership.objects.create(user=user, tenant=org, display_name=name, role="owner")
    except IntegrityError:
        return err(ErrorCode.DUPLICATE, "exists", {"email": ["This email already has an account."]}), None
    if _needs_verification(user):
        _send_code(user)
    return None, user


@pipeline(*public)
async def register(conn):
    data, problem = await read_json(conn.request, max_bytes=4_096)
    if problem:
        return respond(problem)
    problem, user = await sync_to_async(_register_sync)(data or {})
    if problem:
        return respond(problem)
    if _needs_verification(user):
        from apps.accounts.tokens import challenge_for
        await conn.request.session.aset("pending_user", str(user.pk))       # the browser's way
        return respond(Ok({"status": "verify", "via": ["email"],
                           "challenge": challenge_for(user)}), created=True)   # the phone's way
    await alogin(conn.request, user, backend="django.contrib.auth.backends.ModelBackend")
    return respond(Ok({"status": "signed_in"}), created=True)


def _verify_sync(user_id: str, code: str):
    row = EmailCode.objects.filter(user_id=user_id).select_related("user").first()
    if row is None or row.expires_at < timezone.now():
        return err(ErrorCode.VALIDATION, "expired", {"code": ["This code has expired. Sign in again."]}), None
    if row.attempts >= settings.AC_AUTH["code_attempts"]:
        return err(ErrorCode.RATE_LIMITED, "too many attempts"), None
    if not secrets.compare_digest(row.code_hash, _hash(code.strip())):
        row.attempts += 1
        row.save(update_fields=["attempts"])
        return err(ErrorCode.VALIDATION, "wrong code", {"code": ["That code is not right."]}), None
    user = row.user
    user.email_verified_at = timezone.now()
    user.save(update_fields=["email_verified_at"])
    row.delete()
    return None, user


@pipeline(*public)
async def verify(conn):
    data, problem = await read_json(conn.request, max_bytes=1_024)
    if problem:
        return respond(problem)
    user_id = await conn.request.session.aget("pending_user")
    if not user_id:
        return respond(err(ErrorCode.VALIDATION, "no pending sign-in", {"code": ["Start by signing in."]}))
    problem, user = await sync_to_async(_verify_sync)(user_id, str((data or {}).get("code", "")))
    if problem:
        return respond(problem)
    await alogin(conn.request, user, backend="django.contrib.auth.backends.ModelBackend")
    return respond(Ok({"status": "signed_in"}))


@pipeline(*public)
async def login(conn):
    data, problem = await read_json(conn.request, max_bytes=2_048)
    if problem:
        return respond(problem)
    data = data or {}
    user = await aauthenticate(conn.request, username=(data.get("email") or "").strip().lower(),
                               password=data.get("password") or "")
    if user is None:
        return respond(err(ErrorCode.VALIDATION, "bad credentials",
                           {"password": ["Email or password is incorrect."]}))
    if _needs_verification(user):
        await sync_to_async(_send_code)(user)
        await conn.request.session.aset("pending_user", str(user.pk))
        return respond(Ok({"status": "verify", "via": ["email"]}))
    await alogin(conn.request, user)
    return respond(Ok({"status": "signed_in"}))


@pipeline(rate_limit("api", 60))
async def logout(conn):
    await alogout(conn.request)
    return respond(Ok({"status": "signed_out"}))


@pipeline(*signed_in)
async def me(conn):
    memberships = [
        {"id": str(m.pk), "tenant": m.tenant.slug, "name": m.tenant.name, "role": m.role,
         "displayName": m.display_name}
        async for m in Membership.objects.select_related("tenant").filter(user=conn.user, is_active=True)
    ]
    return respond(Ok({"id": str(conn.user.pk), "email": conn.user.email,
                       "displayName": conn.user.display_name, "memberships": memberships}))


@pipeline(rate_limit("ws", 30), *signed_in[1:])
async def ws_ticket(conn):
    """A single-use, 30-second ticket the browser trades for a WebSocket connection."""
    raw = secrets.token_urlsafe(24)
    await cache.aset("wst:" + _hash(raw), str(conn.user.pk), timeout=30)
    return respond(Ok({"ticket": raw}))


# ---------------------------------------------------------------- invitations
def _open_invitation(raw_token: str):
    return (Invitation.objects.select_related("tenant")
            .filter(token_hash=Invitation.hash_token(raw_token), accepted_at__isnull=True,
                    expires_at__gt=timezone.now()).first())


@pipeline(*public)
async def invitation_info(conn):
    inv = await sync_to_async(_open_invitation)(conn.assigns["token"])
    if inv is None:
        return respond(err(ErrorCode.NOT_FOUND, "This invitation is invalid or has expired."))
    return respond(Ok({"organisation": inv.tenant.name, "email": inv.email, "role": inv.role,
                       "displayName": inv.display_name,
                       "hasAccount": await User.objects.filter(email=inv.email).aexists()}))


def _accept_sync(raw_token: str, data: dict):
    with transaction.atomic():
        inv = _open_invitation(raw_token)
        if inv is None:
            return err(ErrorCode.NOT_FOUND, "This invitation is invalid or has expired."), None
        inv = Invitation.objects.select_for_update().get(pk=inv.pk)
        user = User.objects.filter(email=inv.email).first()
        password = data.get("password") or ""
        if user is None:
            try:
                password_validation.validate_password(password)
            except ValidationError as exc:
                return err(ErrorCode.VALIDATION, "weak password", {"password": list(exc.messages)}), None
            user = User.objects.create_user(inv.email, password, display_name=inv.display_name,
                                            email_verified_at=timezone.now())   # the link proved the email
        elif not user.check_password(password):
            return err(ErrorCode.VALIDATION, "bad password", {"password": ["Password is incorrect."]}), None
        Membership.objects.get_or_create(user=user, tenant=inv.tenant, defaults={
            "display_name": (data.get("display_name") or inv.display_name).strip(),
            "role": inv.role, "phone": (data.get("phone") or "").strip()})
        inv.accepted_at = timezone.now()
        inv.save(update_fields=["accepted_at"])
        return None, user


@pipeline(*public)
async def invitation_accept(conn):
    data, problem = await read_json(conn.request, max_bytes=2_048)
    if problem:
        return respond(problem)
    problem, user = await sync_to_async(_accept_sync)(conn.assigns["token"], data or {})
    if problem:
        return respond(problem)
    await alogin(conn.request, user, backend="django.contrib.auth.backends.ModelBackend")
    return respond(Ok({"status": "signed_in"}))


# ---------------------------------------------------------------- tokens for the phone app
def _token_signin_sync(email: str, password: str, device: str):
    from django.contrib.auth import authenticate

    from apps.accounts.tokens import challenge_for, issue_pair
    user = authenticate(username=email, password=password)
    if user is None:
        return err(ErrorCode.VALIDATION, "bad credentials", {"password": ["Email or password is incorrect."]})
    if _needs_verification(user):
        _send_code(user)
        return Ok({"status": "verify", "via": ["email"], "challenge": challenge_for(user)})
    return Ok(issue_pair(user, device=device))


@csrf_exempt   # tokens travel in the body, never in a cookie: there is nothing to forge
@pipeline(*public)
async def token(conn):
    data, problem = await read_json(conn.request, max_bytes=2_048)
    if problem:
        return respond(problem)
    data = data or {}
    return respond(await sync_to_async(_token_signin_sync)(
        (data.get("email") or "").strip().lower(), data.get("password") or "", str(data.get("device") or "")))


def _token_verify_sync(challenge: str, code: str, device: str):
    from apps.accounts.tokens import issue_pair, user_id_from_challenge
    user_id = user_id_from_challenge(challenge)
    if not user_id:
        return err(ErrorCode.VALIDATION, "expired", {"code": ["This code has expired. Sign in again."]})
    problem, user = _verify_sync(user_id, code)
    return problem or Ok(issue_pair(user, device=device))


@csrf_exempt   # tokens travel in the body, never in a cookie: there is nothing to forge
@pipeline(*public)
async def token_verify(conn):
    data, problem = await read_json(conn.request, max_bytes=2_048)
    if problem:
        return respond(problem)
    data = data or {}
    return respond(await sync_to_async(_token_verify_sync)(
        str(data.get("challenge") or ""), str(data.get("code") or ""), str(data.get("device") or "")))


@csrf_exempt   # tokens travel in the body, never in a cookie: there is nothing to forge
@pipeline(rate_limit("refresh", 60))
async def token_refresh(conn):
    from apps.accounts.tokens import rotate
    data, problem = await read_json(conn.request, max_bytes=1_024)
    if problem:
        return respond(problem)
    pair = await sync_to_async(rotate)(str((data or {}).get("refresh") or ""))
    if pair is None:
        return respond(err(ErrorCode.UNAUTHENTICATED, "Please sign in again."))
    return respond(Ok(pair))


@csrf_exempt   # tokens travel in the body, never in a cookie: there is nothing to forge
@pipeline(rate_limit("refresh", 60))
async def token_revoke(conn):
    from apps.accounts.tokens import revoke
    data, problem = await read_json(conn.request, max_bytes=1_024)
    if problem:
        return respond(problem)
    await sync_to_async(revoke)(str((data or {}).get("refresh") or ""))
    return respond(Ok({"status": "signed_out"}))
