"""Lets a request signed with `Authorization: Bearer <access token>` count as signed in.

It runs after Django's session middleware, so the browser (cookie) and the phone (token)
reach the SAME pipelines, policies and operations. A token request carries no cookie, so
there is nothing for a malicious site to forge and CSRF checks are switched off for it.
"""
from asgiref.sync import iscoroutinefunction, markcoroutinefunction, sync_to_async
from django.contrib.auth.models import AnonymousUser


@sync_to_async
def _load(user_id):
    from apps.accounts.models import User
    return User.objects.filter(pk=user_id, is_active=True).first()


class BearerTokenMiddleware:
    sync_capable = True
    async_capable = True

    def __init__(self, get_response):
        self.get_response = get_response
        if iscoroutinefunction(get_response):
            markcoroutinefunction(self)

    def __call__(self, request):
        header = request.headers.get("Authorization", "")
        if header.startswith("Bearer "):
            from apps.accounts.tokens import user_id_from_access
            user_id = user_id_from_access(header[7:].strip())
            request._dont_enforce_csrf_checks = True

            async def auser():
                user = await _load(user_id) if user_id else None
                return user or AnonymousUser()
            request.auser = auser
        return self.get_response(request)
