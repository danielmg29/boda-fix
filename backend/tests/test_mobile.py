"""What the Android app needs from the backend: tokens, phone-chosen IDs, photos and flags."""
import re
import uuid

import pytest
from django.core import mail
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import Client

from apps.accounts.tokens import user_id_from_access
from apps.garage.models import Job
from core.contract.build import build_contract
from tests.conftest import job_body

pytestmark = pytest.mark.django_db
JSON = "application/json"


def post(client, url, body, **headers):
    return client.post(url, body, content_type=JSON, headers=headers)


def phone() -> Client:
    """A strict client, like a real phone: CSRF is enforced and no cookie is ever sent."""
    return Client(enforce_csrf_checks=True)


def sign_in(garage, member):
    res = post(phone(), "/api/v1/auth/token/", {"email": member.user.email,
                                                  "password": "a-long-test-password", "device": "test"})
    assert res.status_code == 200, res.json()
    return res.json()


def bearer(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def test_a_phone_signs_in_with_tokens_and_needs_no_cookie_or_csrf(garage):
    pair = sign_in(garage, garage.desk)
    assert pair["status"] == "signed_in" and pair["accessExpiresIn"] == 600
    phone = Client(enforce_csrf_checks=True)                   # a strict client, like production
    res = post(phone, f"{garage.base}/job/", job_body(), **bearer(pair["access"]))
    assert res.status_code == 201, res.json()
    assert phone.get(f"{garage.base}/job/", headers=bearer("forged")).status_code == 401


def test_refresh_tokens_rotate_and_a_reused_one_revokes_the_family(garage):
    first = sign_in(garage, garage.mechanic)
    second = post(phone(), "/api/v1/auth/token/refresh/", {"refresh": first["refresh"]}).json()
    assert second["refresh"] != first["refresh"] and user_id_from_access(second["access"])
    stolen = post(phone(), "/api/v1/auth/token/refresh/", {"refresh": first["refresh"]})
    assert stolen.status_code == 401                            # used twice: theft
    after = post(phone(), "/api/v1/auth/token/refresh/", {"refresh": second["refresh"]})
    assert after.status_code == 401                             # the whole family is gone


def test_an_unverified_phone_user_gets_a_challenge_then_tokens(client):
    res = post(client, "/api/v1/auth/register/", {"email": "amina@example.com", "password": "a-long-password-1",
                                                   "display_name": "Amina", "organisation": "Amina Motors"})
    challenge = res.json()["challenge"]
    code = re.search(r"\b(\d{6})\b", mail.outbox[-1].body).group(1)
    pair = post(phone(), "/api/v1/auth/token/verify/", {"challenge": challenge, "code": code}).json()
    assert pair["status"] == "signed_in"
    me = Client().get("/api/v1/auth/me/", headers=bearer(pair["access"])).json()
    assert me["memberships"][0]["role"] == "owner"


def test_a_job_opened_offline_keeps_the_id_the_phone_chose(garage, client_for):
    desk = client_for(garage.desk)
    phone_id = str(uuid.uuid4())
    res = post(desk, f"{garage.base}/job/", {**job_body(), "id": phone_id}, **{"Idempotency-Key": phone_id})
    assert res.status_code == 201 and res.json()["id"] == phone_id
    again = post(desk, f"{garage.base}/job/", {**job_body(), "id": phone_id}, **{"Idempotency-Key": phone_id})
    assert again.status_code == 201 and again.headers["Idempotent-Replay"] == "true"
    twin = post(desk, f"{garage.base}/job/", {**job_body(), "id": phone_id})   # no key, same id
    assert twin.status_code == 409
    assert Job.objects.count() == 1


def test_only_offline_models_accept_a_phone_chosen_id(garage, client_for):
    res = post(client_for(garage.owner), f"{garage.base}/part/",
               {"id": str(uuid.uuid4()), "name": "Mirror", "price": "300"})
    assert res.status_code == 422 and "id" in res.json()["fields"]


def test_photos_are_checked_by_their_bytes_and_stored_once_per_key(garage, client_for):
    c = client_for(garage.mechanic)
    key = str(uuid.uuid4())
    jpeg = SimpleUploadedFile("brake.jpg", b"\xff\xd8\xff\xe0" + b"0" * 2000, content_type="image/jpeg")
    res = c.post(f"{garage.base}/uploads/", {"file": jpeg, "key": key})
    assert res.status_code == 201 and res.json()["key"] == f"uploads/otieno/{key}.jpg"
    fake = SimpleUploadedFile("brake.jpg", b"#!/bin/sh\necho hi", content_type="image/jpeg")
    assert c.post(f"{garage.base}/uploads/", {"file": fake}).status_code == 422


def test_the_contract_tells_the_phone_what_may_be_queued():
    job = build_contract()["models"]["job"]
    assert job["offline"] is True
    online = {a["name"] for a in job["actions"] if a.get("online")}
    assert online == {"notify"}
    plate = next(f for f in job["fields"] if f["name"] == "plate")
    assert plate["widget"] == "plate" and plate["pattern"].startswith("^KM")
