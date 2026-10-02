"""The permission matrix, checked cell by cell."""
import pytest

from core.policies import role_has

MATRIX = {
    #                   owner  mechanic front_desk
    "job.list":         (True, True,    True),
    "job.create":       (True, True,    True),
    "job.diagnose":     (True, True,    False),
    "job.ready":        (True, True,    False),
    "job.collect":      (True, False,   True),
    "job.cancel":       (True, False,   True),
    "job.notify":       (True, False,   True),
    "jobpart.create":   (True, True,    False),
    "part.create":      (True, False,   False),
    "part.restock":     (True, False,   True),
    "invitation.create": (True, False,  False),
}
ROLES = ("owner", "mechanic", "front_desk")


@pytest.mark.parametrize("permission,role,expected",
                         [(p, r, row[i]) for p, row in MATRIX.items() for i, r in enumerate(ROLES)])
def test_matrix(permission, role, expected):
    assert role_has(role, permission) is expected
