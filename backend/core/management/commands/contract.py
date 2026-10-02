"""python manage.py contract export | check

export: write contract/ac-contract.json (refuses if the version was not bumped enough)
check:  fail if the committed file differs from what the code would produce (used in CI)
"""
import json
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError

from core.contract.build import build_contract
from core.contract.compat import classify, required_version, version_tuple

OUT = Path(settings.REPO_DIR) / "contract" / "ac-contract.json"


def dump(contract: dict) -> str:
    return json.dumps(contract, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


class Command(BaseCommand):
    help = "Export or verify the Adaptive Convergence contract."

    def add_arguments(self, parser):
        parser.add_argument("action", choices=["export", "check"])

    def handle(self, *args, action: str, **opts):
        fresh = build_contract()
        committed = json.loads(OUT.read_text()) if OUT.exists() else None

        if action == "check":
            if committed is None:
                raise CommandError("no contract yet: run `python manage.py contract export`")
            if dump(committed) == dump(fresh):
                self.stdout.write(self.style.SUCCESS(f"contract {fresh['meta']['contractVersion']} is up to date"))
                return
            for d in classify(committed, fresh):
                self.stderr.write(f"  [{d.kind.name}] {d.path}: {d.detail}")
            raise CommandError("contract is stale: run `python manage.py contract export`")

        if committed is not None:
            diffs = classify(committed, fresh)
            need = required_version(committed["meta"]["contractVersion"], diffs)
            have = fresh["meta"]["contractVersion"]
            for d in diffs:
                self.stdout.write(f"  [{d.kind.name}] {d.path}: {d.detail}")
            if diffs and version_tuple(have) < version_tuple(need):
                raise CommandError(f"these changes need AC_CONTRACT_VERSION >= {need} (it is {have}). "
                                   f"Edit config/settings/base.py and run again.")
        OUT.parent.mkdir(parents=True, exist_ok=True)
        OUT.write_text(dump(fresh))
        self.stdout.write(self.style.SUCCESS(f"wrote {OUT.relative_to(settings.REPO_DIR)} "
                                             f"(version {fresh['meta']['contractVersion']})"))
