"""A demo garage so the app has something real to show: python manage.py seed_demo"""
from datetime import timedelta
from decimal import Decimal

from django.core.management.base import BaseCommand
from django.db import transaction
from django.utils import timezone

from apps.accounts.models import Membership, Organisation, User
from apps.garage.models import Job, JobPart, Part

PASSWORD = "boda-demo-2026"
PEOPLE = [("otieno@bodafix.test", "Otieno", "owner", "0722000111"),
          ("brian@bodafix.test", "Brian Mutua", "mechanic", "0711222333"),
          ("kevin@bodafix.test", "Kevin Ouma", "mechanic", "0711444555"),
          ("wanjiru@bodafix.test", "Wanjiru", "front_desk", "0700123456")]
PARTS = [("Brake pads (front)", "450", 6), ("Brake cable", "300", 4), ("Spark plug", "250", 10),
         ("Chain", "1200", 3), ("Sprocket set", "1800", 1), ("Inner tube", "350", 8),
         ("Rear tyre", "2800", 2), ("Engine oil 1 L", "650", 12), ("Clutch cable", "300", 3),
         ("Headlight bulb", "150", 0)]
# plate, bike, rider, phone, fault, priority, status, minutes ago, mechanic, labour, parts used
JOBS = [("KMFB 482L", "TVS HLX 125", "Juma Kiprono", "0712345678", "Front brake not holding, noise when braking",
         "urgent", "diagnosing", 12, "brian", "300", [("Brake pads (front)", 1), ("Brake cable", 1)]),
        ("KMDK 117C", "Bajaj Boxer 150", "Achieng Were", "0798111222", "Chain slipping, sprocket worn",
         "routine", "waiting_parts", 65, "kevin", "400", [("Chain", 1)]),
        ("KMGA 905Q", "Honda Ace 125", "Brian Mutua", "", "Won't start in the morning",
         "routine", "fixing", 40, "brian", "200", [("Spark plug", 1)]),
        ("KMEZ 230A", "TVS Star", "Peter Njoroge", "0733444555", "Rear tyre puncture",
         "routine", "ready", 150, "kevin", "100", [("Inner tube", 1)]),
        ("KMCC 771P", "Boxer BM 100", "Musa Hassan", "0722555666", "Headlight dead",
         "urgent", "received", 6, None, "0", []),
        ("KMBX 064D", "Haojue 150", "Grace Akinyi", "0701999888", "Oil leaking from the engine",
         "routine", "collected", 600, "brian", "500", [("Engine oil 1 L", 1)])]


class Command(BaseCommand):
    help = "Create the demo garage Otieno Motors with staff, parts and jobs."

    @transaction.atomic
    def handle(self, *args, **options):
        org, _ = Organisation.objects.get_or_create(slug="otieno-motors",
                                                    defaults={"name": "Otieno Motors", "code": "OTM"})
        if Job.objects.filter(tenant=org).exists():
            self.stdout.write("Demo garage already exists.")
            return
        now = timezone.now()
        members = {}
        for email, name, role, phone in PEOPLE:
            user = User.objects.filter(email=email).first() or User.objects.create_user(
                email, PASSWORD, display_name=name, email_verified_at=now)
            members[name.split()[0].lower()] = Membership.objects.create(
                user=user, tenant=org, display_name=name, role=role, phone=phone)
        parts = {name: Part.objects.create(tenant=org, name=name, price=Decimal(price), stock=stock)
                 for name, price, stock in PARTS}
        desk = members["wanjiru"]
        for plate, bike, rider, phone, fault, prio, status, ago, mech, labour, used in JOBS:
            job = Job.objects.create(
                tenant=org, number=f"OTM-{org.next_number():04d}", plate=plate, bike=bike, rider_name=rider,
                rider_phone=phone, fault=fault, priority=prio, status=status,
                mechanic=members.get(mech) if mech else None, labour=Decimal(labour),
                opened_at=now - timedelta(minutes=ago), created_by=desk,
                paid_via="mpesa" if status == "collected" else "")
            total_parts = Decimal("0")
            for part_name, qty in used:
                p = parts[part_name]
                JobPart.objects.create(tenant=org, job=job, part=p, quantity=qty, unit_price=p.price,
                                       amount=p.price * qty, added_by=members.get(mech) or desk,
                                       added_at=job.opened_at + timedelta(minutes=5))
                total_parts += p.price * qty
            job.parts_total, job.total = total_parts, total_parts + job.labour
            job.save(update_fields=["parts_total", "total"])
        self.stdout.write(self.style.SUCCESS(
            f"Otieno Motors is ready. Sign in as otieno@, brian@ or wanjiru@bodafix.test / {PASSWORD}"))
