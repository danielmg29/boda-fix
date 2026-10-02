"""Finds the member's place in a garage. Every tenant query starts here."""


async def resolve_membership(user, slug: str | None):
    from apps.accounts.models import Membership
    if user is None or not slug:
        return None
    return await (Membership.objects
                  .select_related("tenant", "user")
                  .filter(user=user, tenant__slug=slug, is_active=True)
                  .afirst())
