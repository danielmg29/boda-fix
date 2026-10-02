"""The shared operations, tested through real HTTP requests on the garage's models."""
import pytest

from apps.garage.models import Job, Part
from core.models import OutboxEvent
from tests.conftest import job_body

pytestmark = pytest.mark.django_db
JSON = "application/json"


def open_job(client, garage, **extra):
    return client.post(f"{garage.base}/job/", job_body(**extra), content_type=JSON)


def run(client, garage, pk, command, version, body=None):
    return client.post(f"{garage.base}/job/{pk}/{command}/", body or {}, content_type=JSON,
                       headers={"If-Match": f'"{version}"'})


def test_front_desk_opens_a_job_and_the_plate_is_tidied(garage, client_for):
    res = open_job(client_for(garage.desk), garage)
    assert res.status_code == 201, res.json()
    body = res.json()
    assert body["number"] == "OTM-0001"
    assert body["plate"] == "KMFB 482L"                  # typed as "kmfb482l"
    assert body["rider_phone"] == "0712345678"
    assert body["status"] == "received" and body["total"] == "0.00"
    assert body["_can"] == ["update", "cancel"]          # the desk cannot start a diagnosis


def test_every_problem_is_reported_at_once(garage, client_for):
    res = client_for(garage.desk).post(f"{garage.base}/job/", {"plate": "ABC", "rider_phone": "123"},
                                       content_type=JSON)
    assert res.status_code == 422
    assert set(res.json()["fields"]) >= {"plate", "rider_name", "fault"}


def test_idempotency_key_prevents_a_duplicate(garage, client_for):
    c = client_for(garage.desk)
    for _ in range(2):
        res = c.post(f"{garage.base}/job/", job_body(), content_type=JSON, headers={"Idempotency-Key": "abc"})
        assert res.status_code == 201
    assert res.headers["Idempotent-Replay"] == "true"
    assert Job.objects.count() == 1


def test_two_people_editing_one_job_cannot_both_win(garage, client_for):
    pk = open_job(client_for(garage.desk), garage).json()["id"]
    url = f"{garage.base}/job/{pk}/"
    r1 = client_for(garage.desk).patch(url, {"labour": "300"}, content_type=JSON, headers={"If-Match": '"1"'})
    r2 = client_for(garage.mechanic).patch(url, {"labour": "500"}, content_type=JSON, headers={"If-Match": '"1"'})
    assert (r1.status_code, r2.status_code) == (200, 409)
    assert r1.json()["total"] == "300.00"                # total follows the labour


def test_the_job_moves_through_the_garage(garage, client_for):
    desk, mech = client_for(garage.desk), client_for(garage.mechanic)
    pk = open_job(desk, garage).json()["id"]
    assert run(desk, garage, pk, "diagnose", 1).status_code == 403          # wrong role
    job = run(mech, garage, pk, "diagnose", 1).json()
    assert job["status"] == "diagnosing" and job["mechanic"]["display"] == garage.mechanic.display_name
    assert run(mech, garage, pk, "ready", 2).status_code == 409             # not fixing yet
    job = run(mech, garage, pk, "fix", 2).json()
    assert run(mech, garage, pk, "ready", 3).status_code == 422             # nothing charged yet
    job = mech.patch(f"{garage.base}/job/{pk}/", {"labour": "200"}, content_type=JSON,
                     headers={"If-Match": '"3"'}).json()
    job = run(mech, garage, pk, "ready", job["version"]).json()
    assert job["status"] == "ready" and "collect" in client_for(garage.desk).get(
        f"{garage.base}/job/{pk}/").json()["_can"]
    assert run(desk, garage, pk, "collect", job["version"]).status_code == 422   # how did they pay?
    done = run(desk, garage, pk, "collect", job["version"], {"paid_via": "mpesa"}).json()
    assert done["status"] == "collected" and done["paid_via"] == "mpesa"
    edit = desk.patch(f"{garage.base}/job/{pk}/", {"labour": "1"}, content_type=JSON,
                      headers={"If-Match": f'"{done["version"]}"'})
    assert edit.status_code == 403                                           # closed jobs are locked


def test_a_part_used_updates_the_shelf_and_the_job(garage, client_for):
    mech = client_for(garage.mechanic)
    job = open_job(mech, garage).json()
    res = mech.post(f"{garage.base}/jobpart/", {"job": job["id"], "part": str(garage.pads.pk), "quantity": 2},
                    content_type=JSON)
    assert res.status_code == 201, res.json()
    assert res.json()["amount"] == "900.00"
    assert Part.objects.get(pk=garage.pads.pk).stock == 1
    fresh = mech.get(f"{garage.base}/job/{job['id']}/").json()
    assert fresh["parts_total"] == "900.00" and fresh["total"] == "900.00"
    assert fresh["version"] == 2                         # other phones must see the new total
    assert OutboxEvent.objects.filter(event="updated", topic="t:otieno:m:job").exists()


def test_the_shelf_cannot_go_below_zero(garage, client_for):
    mech = client_for(garage.mechanic)
    job = open_job(mech, garage).json()
    res = mech.post(f"{garage.base}/jobpart/", {"job": job["id"], "part": str(garage.tube.pk), "quantity": 2},
                    content_type=JSON)
    assert res.status_code == 422
    assert res.json()["fields"]["quantity"] == ["Only 1 Inner tube left on the shelf."]


def test_only_some_roles_count_the_shelf(garage, client_for):
    url = f"{garage.base}/part/{garage.pads.pk}/"
    body, headers = {"stock": 10}, {"If-Match": '"1"'}
    assert client_for(garage.mechanic).patch(url, body, content_type=JSON, headers=headers).status_code == 403
    assert client_for(garage.desk).patch(url, body, content_type=JSON, headers=headers).json()["stock"] == 10


def test_only_declared_filters_are_accepted(garage, client_for):
    res = client_for(garage.owner).get(f"{garage.base}/job/?created_by__user__password__startswith=a")
    assert res.status_code == 422


def test_pages_are_bounded_and_cursor_walks_everything(garage, client_for):
    desk = client_for(garage.desk)
    for _ in range(7):
        open_job(desk, garage)
    seen, url = [], f"{garage.base}/job/?limit=3"
    while url:
        page = desk.get(url).json()
        assert len(page["data"]) <= 3
        seen += [d["id"] for d in page["data"]]
        url = f"{garage.base}/job/?limit=3&after={page['next']}" if page["next"] else None
    assert len(seen) == len(set(seen)) == 7
    assert desk.get(f"{garage.base}/job/?limit=100000").json()["limit"] == 100


def test_changed_ids_can_be_fetched_in_one_request(garage, client_for):
    desk = client_for(garage.desk)
    ids = [open_job(desk, garage).json()["id"] for _ in range(3)]
    res = desk.get(f"{garage.base}/job/?id__in={ids[0]},{ids[2]}").json()
    assert sorted(d["id"] for d in res["data"]) == sorted([ids[0], ids[2]])


def test_the_front_desk_counts_the_shelf_but_cannot_change_prices(garage, client_for):
    url = f"{garage.base}/part/{garage.pads.pk}/"
    res = client_for(garage.desk).patch(url, {"price": "1"}, content_type=JSON, headers={"If-Match": '"1"'})
    assert res.status_code == 403 and "price" in res.json()["fields"]
