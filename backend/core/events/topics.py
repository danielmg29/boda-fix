"""Topic names. Every topic starts with the tenant, so garages never share a channel."""
import re

TOPIC_RE = re.compile(r"^t:(?P<tenant>[a-z0-9-]+):m:(?P<model>[a-z_]+)$")


def model_topic(tenant_slug: str, model_key: str) -> str:
    return f"t:{tenant_slug}:m:{model_key}"


def group_name(topic: str) -> str:
    """Channels group names allow only letters, digits, hyphens, underscores and dots."""
    return topic.replace(":", ".")


def parse_topic(topic: str) -> tuple[str, str] | None:
    m = TOPIC_RE.match(topic or "")
    return (m["tenant"], m["model"]) if m else None
