"""The committed contract must match the code, and version bumps must be honest."""
import copy

import pytest
from django.core.management import call_command

from core.contract.build import build_contract
from core.contract.compat import Change, classify, required_version


@pytest.mark.django_db
def test_committed_contract_is_up_to_date():
    call_command("contract", "check")                 # raises CommandError if stale


def test_removing_a_field_is_breaking():
    old = build_contract()
    new = copy.deepcopy(old)
    new["models"]["job"]["fields"] = [f for f in new["models"]["job"]["fields"] if f["name"] != "bike"]
    diffs = classify(old, new)
    assert any(d.kind is Change.BREAKING for d in diffs)
    assert required_version("1.4.2", diffs) == "2.0.0"


def test_adding_an_optional_field_is_additive():
    old = build_contract()
    new = copy.deepcopy(old)
    new["models"]["job"]["fields"].append({"name": "mileage", "type": "integer", "widget": "number",
                                           "label": "Mileage"})
    assert required_version("1.4.2", classify(old, new)) == "1.5.0"


def test_changing_a_label_is_a_patch():
    old = build_contract()
    new = copy.deepcopy(old)
    new["models"]["job"]["fields"][0]["label"] = "Job no."
    assert required_version("1.4.2", classify(old, new)) == "1.4.3"
