"""Property-based tests: let Hypothesis invent hundreds of inputs we never thought of."""
from decimal import Decimal

from asgiref.sync import async_to_sync
from hypothesis import given, settings
from hypothesis import strategies as st
from hypothesis.extra.django import TestCase

from apps.garage.models import Job
from core import operations as ops
from core.result import Ok
from tests.conftest import job_body, make_garage

letters = st.text(alphabet="ABCDEFGHJKLMNPQRSTUVWXYZ", min_size=1, max_size=1)
plates = st.builds(lambda a, b, n, c, sep: f"KM{a}{b}{sep}{n:03d}{c}", letters, letters,
                   st.integers(0, 999), letters, st.sampled_from(["", " ", "-", "  "]))


class JobProperties(TestCase):                       # resets the database for every example
    @given(plate=plates, case=st.sampled_from([str.lower, str.upper]))
    @settings(max_examples=60, deadline=None)
    def test_any_real_plate_is_accepted_and_tidied(self, plate, case):
        g = make_garage()
        result = async_to_sync(ops.create)("job", g.desk, job_body(plate=case(plate)))
        assert isinstance(result, Ok), result
        compact = plate.replace(" ", "").replace("-", "")
        assert result.value["plate"] == f"{compact[:4]} {compact[4:]}"

    @given(labour=st.decimals(min_value=Decimal("0"), max_value=Decimal("100000"), places=2,
                              allow_nan=False, allow_infinity=False))
    @settings(max_examples=40, deadline=None)
    def test_total_is_always_labour_plus_parts(self, labour):
        g = make_garage()
        result = async_to_sync(ops.create)("job", g.desk, job_body(labour=str(labour)))
        assert isinstance(result, Ok), result
        assert Decimal(result.value["total"]) == labour

    @given(junk=st.text(min_size=0, max_size=12))
    @settings(max_examples=60, deadline=None)
    def test_anything_that_is_not_a_plate_is_rejected(self, junk):
        compact = "".join(ch for ch in junk if ch.isalnum()).upper()
        if len(compact) == 8 and compact.startswith("KM") and compact[2:4].isalpha() \
                and compact[4:7].isdigit() and compact[7].isalpha() and compact.isascii():
            return                                    # Hypothesis found a real plate: fine
        result = async_to_sync(ops.create)("job", make_garage().desk, job_body(plate=junk))
        assert not isinstance(result, Ok)
        assert Job.objects.count() == 0
