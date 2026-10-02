"""Who may do what in a garage, written once as data.

Read it like a sentence: "a mechanic may list jobs, open a job, start diagnosis, ask for
parts, start fixing, mark a job ready, and record the parts used".
"""
from core.policies import define_roles

define_roles({
    "owner": {
        "label": "Owner",
        "permissions": {"*"},
    },
    "mechanic": {
        "label": "Mechanic",
        "permissions": {
            "member.list", "part.list",
            "job.list", "job.create", "job.update",
            "job.diagnose", "job.need_parts", "job.fix", "job.ready",
            "jobpart.list", "jobpart.create", "stats.view",
        },
    },
    "front_desk": {
        "label": "Front desk",
        "permissions": {
            "member.list", "part.list", "part.update", "part.restock",
            "job.list", "job.create", "job.update",
            "job.collect", "job.cancel", "job.notify",
            "jobpart.list", "stats.view",
        },
    },
})
