"""Photo uploads. One endpoint for every image field, bounded in size and type.

The phone sends the photo with a `key` it chose itself (a UUID). Sending the same key
twice overwrites the same file, so a retried upload never leaves two copies.
"""
import uuid
from pathlib import Path

from django.conf import settings

from core.http import respond
from core.pipeline import authenticate, pipeline, rate_limit, tenant
from core.result import ErrorCode, Ok, err

SIGNATURES = {b"\xff\xd8\xff": "jpg", b"\x89PNG": "png", b"RIFF": "webp"}


def _kind(head: bytes) -> str | None:
    for magic, ext in SIGNATURES.items():
        if head.startswith(magic):
            return ext
    return None


@pipeline(rate_limit("upload", 60), authenticate, tenant)
async def upload_view(conn):
    if conn.request.method != "POST":
        return respond(err(ErrorCode.NOT_FOUND, "POST a file"))
    f = conn.request.FILES.get("file")
    if f is None:
        return respond(err(ErrorCode.VALIDATION, "no file", {"file": ["Choose a photo."]}))
    if f.size > settings.AC_MAX_UPLOAD_BYTES:
        return respond(err(ErrorCode.LIMIT_EXCEEDED, "That photo is too large."))
    head = f.read(12)
    ext = _kind(head)
    if ext is None:                                   # trust the bytes, not the file name
        return respond(err(ErrorCode.VALIDATION, "not an image", {"file": ["Send a JPEG, PNG or WebP photo."]}))
    try:
        key = str(uuid.UUID(conn.request.POST.get("key", "")))
    except ValueError:
        key = str(uuid.uuid4())
    rel = Path("uploads") / conn.member.tenant.slug / f"{key}.{ext}"
    dest = Path(settings.MEDIA_ROOT) / rel
    dest.parent.mkdir(parents=True, exist_ok=True)
    f.seek(0)
    with dest.open("wb") as out:
        for chunk in f.chunks():
            out.write(chunk)
    return respond(Ok({"key": rel.as_posix(), "url": settings.MEDIA_URL + rel.as_posix()}), created=True)
