"""One function turns the registry into URL patterns."""
from django.urls import path

from core.operations import views as v


def operation_urls():
    return [
        path("t/<slug:tenant>/<slug:model>/", v.collection),                       # GET list, POST create
        path("t/<slug:tenant>/<slug:model>/export.csv", v.export),                 # GET streamed CSV
        path("t/<slug:tenant>/<slug:model>/<uuid:pk>/", v.item),                   # GET one, PATCH
        path("t/<slug:tenant>/<slug:model>/<uuid:pk>/<slug:command>/", v.command), # POST a command
    ]
