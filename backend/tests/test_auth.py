"""Registration, verification, sign-in and invitations."""
import re

import pytest
from django.core import mail

from apps.accounts.models import Membership

pytestmark = pytest.mark.django_db


def post(client, url, body):
    return client.post(url, body, content_type="application/json")


def test_register_then_verify_with_the_emailed_code(client):
    res = post(client, "/api/v1/auth/register/", {"email": "Amina@Example.com", "password": "a-long-password-1",
                                                   "display_name": "Amina", "organisation": "Mavuno Motors"})
    assert res.status_code == 201 and res.json()["status"] == "verify"
    assert client.get("/api/v1/auth/me/").status_code == 401           # not signed in yet
    code = re.search(r"\b(\d{6})\b", mail.outbox[-1].body).group(1)
    assert post(client, "/api/v1/auth/verify/", {"code": "000000" if code != "000000" else "111111"}).status_code == 422
    assert post(client, "/api/v1/auth/verify/", {"code": code}).json() == {"status": "signed_in"}
    me = client.get("/api/v1/auth/me/").json()
    assert me["email"] == "amina@example.com"
    assert me["memberships"][0]["role"] == "owner" and me["memberships"][0]["tenant"] == "mavuno-motors"


def test_weak_passwords_and_missing_fields_are_reported_together(client):
    res = post(client, "/api/v1/auth/register/", {"email": "x", "password": "short"})
    assert res.status_code == 422
    assert set(res.json()["fields"]) == {"email", "password", "display_name", "organisation"}


def test_wrong_password_is_rejected(garage, client):
    res = post(client, "/api/v1/auth/login/", {"email": garage.desk.user.email, "password": "nope"})
    assert res.status_code == 422


def test_invitation_creates_a_member_with_the_invited_role(garage, client_for, client,
                                                          django_capture_on_commit_callbacks):
    with django_capture_on_commit_callbacks(execute=True):
        res = post(client_for(garage.owner), f"{garage.base}/invitation/",
                   {"email": "new.mechanic@example.com", "display_name": "New Mechanic", "role": "mechanic"})
    assert res.status_code == 201
    url = res.json()["invite_url"]                                     # shown once, to the owner
    token = url.rsplit("/", 1)[1]
    assert "new.mechanic@example.com" in mail.outbox[-1].to
    info = client.get(f"/api/v1/auth/invitations/{token}/").json()
    assert info["role"] == "mechanic" and info["hasAccount"] is False
    accepted = post(client, f"/api/v1/auth/invitations/{token}/accept/", {"password": "a-long-password-2"})
    assert accepted.json() == {"status": "signed_in"}
    assert Membership.objects.get(user__email="new.mechanic@example.com").role == "mechanic"
    again = post(client, f"/api/v1/auth/invitations/{token}/accept/", {"password": "a-long-password-2"})
    assert again.status_code == 404                                    # single use
