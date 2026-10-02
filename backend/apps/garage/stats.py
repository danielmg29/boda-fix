"""Today's numbers for the garage owner."""
from django.db.models import Count, Q, Sum
from django.utils import timezone

from core.stats import statistic


@statistic("job.today", model="job", label="Today at the garage", items=[
    {"key": "open", "label": "Bikes in the garage", "format": "integer", "tone": "info"},
    {"key": "waiting_parts", "label": "Waiting for parts", "format": "integer", "tone": "warning"},
    {"key": "ready", "label": "Ready for the rider", "format": "integer", "tone": "success"},
    {"key": "taken", "label": "Taken today", "format": "currency", "currency": "KES", "tone": "primary"},
])
def today(qs):
    start = timezone.localtime().replace(hour=0, minute=0, second=0, microsecond=0)
    return qs.aggregate(
        open=Count("id", filter=~Q(status__in=["collected", "cancelled"])),
        waiting_parts=Count("id", filter=Q(status="waiting_parts")),
        ready=Count("id", filter=Q(status="ready")),
        taken=Sum("total", filter=Q(status="collected", updated_at__gte=start)),
    )
