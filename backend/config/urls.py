from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.http import JsonResponse
from django.urls import include, path

from apps.accounts import auth_views as auth
from core.operations.routes import operation_urls
from core.stats import stats_view
from core.uploads import upload_view


def healthz(request):
    return JsonResponse({"status": "ok"})


api = [
    path("auth/csrf/", auth.csrf),
    path("auth/register/", auth.register),
    path("auth/verify/", auth.verify),
    path("auth/login/", auth.login),
    path("auth/logout/", auth.logout),
    path("auth/me/", auth.me),
    path("auth/ws-ticket/", auth.ws_ticket),
    path("auth/token/", auth.token),
    path("auth/token/verify/", auth.token_verify),
    path("auth/token/refresh/", auth.token_refresh),
    path("auth/token/revoke/", auth.token_revoke),
    path("auth/invitations/<str:token>/", auth.invitation_info),
    path("auth/invitations/<str:token>/accept/", auth.invitation_accept),
    path("t/<slug:tenant>/stats/", stats_view),
    path("t/<slug:tenant>/uploads/", upload_view),
    *operation_urls(),
]

urlpatterns = [
    *static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT),   # development only
    path("admin/", admin.site.urls),
    path("healthz", healthz),
    path("api/v1/", include(api)),
]
