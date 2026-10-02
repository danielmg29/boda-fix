"""Shared test fixtures: a small garage with one person in every role, and a stocked shelf."""
from dataclasses import dataclass
from decimal import Decimal

import pytest
from django.test import Client
from django.utils import timezone

from apps.accounts.models import Membership, Organisation, User
from apps.garage.models import Part


@dataclass
class Garage:
    org: Organisation
    owner: Membership
    mechanic: Membership
    mechanic2: Membership
    desk: Membership
    pads: Part
    tube: Part

    @property
    def base(self) -> str:
        return f"/api/v1/t/{self.org.slug}"


def make_member(org: Organisation, role: str, name: str, phone: str = "0712345678") -> Membership:
    email = f"{name.lower().replace(' ', '.')}@{org.slug}.test"
    user = User.objects.create_user(email, "a-long-test-password", display_name=name,
                                    email_verified_at=timezone.now())
    return Membership.objects.create(user=user, tenant=org, display_name=name, role=role, phone=phone)


def make_garage(slug: str = "otieno", code: str = "OTM") -> Garage:
    org = Organisation.objects.create(name=f"{slug.title()} Motors", slug=slug, code=code)
    return Garage(org=org,
                  owner=make_member(org, "owner", f"Owner {slug}"),
                  mechanic=make_member(org, "mechanic", f"Mechanic {slug}"),
                  mechanic2=make_member(org, "mechanic", f"Second Mechanic {slug}"),
                  desk=make_member(org, "front_desk", f"Desk {slug}"),
                  pads=Part.objects.create(tenant=org, name="Brake pads", price=Decimal("450.00"), stock=3),
                  tube=Part.objects.create(tenant=org, name="Inner tube", price=Decimal("350.00"), stock=1))


@pytest.fixture
def garage(db) -> Garage:
    return make_garage()


@pytest.fixture
def other_garage(db) -> Garage:
    return make_garage("kamau", "KAM")


@pytest.fixture
def client_for():
    """client_for(member) -> a test client signed in (with a session) as that member's user."""
    def make(member: Membership) -> Client:
        c = Client()
        c.force_login(member.user)
        return c
    return make


def job_body(**extra) -> dict:
    return {"plate": "kmfb482l", "rider_name": "Juma Kiprono", "rider_phone": "0712 345 678",
            "fault": "Front brake not holding", **extra}
