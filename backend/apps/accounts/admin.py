from django.contrib import admin

from apps.accounts.models import Invitation, Membership, Organisation, User


@admin.register(User)
class UserAdmin(admin.ModelAdmin):
    list_display = ["email", "display_name", "email_verified_at", "is_staff"]
    search_fields = ["email", "display_name"]


admin.site.register(Organisation)
admin.site.register(Membership)
admin.site.register(Invitation)
