"""Business rules for members and invitations."""
from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import transaction

from apps.accounts.models import Invitation, Membership
from apps.accounts.tasks import send_email
from core.operations.hooks import before_create, validate


@before_create("invitation")
def prepare_invitation(invitation: Invitation, member: Membership):
    invitation.email = invitation.email.lower()
    invitation.invited_by = member
    raw = invitation.issue_token()
    invitation.invite_url = f"{settings.WEB_URL}/invite/{raw}"     # shown once, never stored
    subject = f"You are invited to {member.tenant.name} on Boda Fix"
    body = (f"Hello {invitation.display_name},\n\n{member.display_name} invited you to join "
            f"{member.tenant.name} as a {invitation.get_role_display()}.\n\n"
            f"Accept here (valid for 7 days): {invitation.invite_url}\n")
    # Send only if the invitation is really saved (the transaction commits).
    transaction.on_commit(lambda: send_email.enqueue(subject, body, invitation.email))


@validate("invitation")
def no_duplicate_open_invitation(invitation: Invitation, member: Membership):
    taken = Membership.objects.filter(tenant_id=member.tenant_id, user__email=invitation.email.lower())
    if taken.exists():
        raise ValidationError({"email": ["This person is already a member."]})


@validate("member")
def keep_one_owner(target: Membership, member: Membership):
    if target.pk and target.role != Membership.Role.OWNER:
        others = Membership.objects.filter(tenant_id=target.tenant_id, role="owner",
                                           is_active=True).exclude(pk=target.pk)
        was_owner = Membership.objects.filter(pk=target.pk, role="owner").exists()
        if was_owner and not others.exists():
            raise ValidationError({"role": ["A garage needs at least one active owner."]})
