"""Garages must never see each other's data."""
import pytest

from tests.conftest import job_body

pytestmark = pytest.mark.django_db


def test_a_job_from_another_garage_is_invisible(garage, other_garage, client_for):
    theirs = client_for(other_garage.desk).post(f"{other_garage.base}/job/", job_body(),
                                                content_type="application/json").json()["id"]
    me = client_for(garage.owner)
    assert me.get(f"{garage.base}/job/{theirs}/").status_code == 404
    assert me.get(f"{other_garage.base}/job/{theirs}/").status_code == 404


def test_relations_are_resolved_inside_the_garage(garage, other_garage, client_for):
    body = job_body(mechanic=str(other_garage.mechanic.pk))
    res = client_for(garage.desk).post(f"{garage.base}/job/", body, content_type="application/json")
    assert res.status_code == 422
    assert res.json()["fields"]["mechanic"] == ["Choose a valid option."]


def test_signed_out_requests_are_rejected(garage, client):
    assert client.get(f"{garage.base}/job/").status_code == 401
