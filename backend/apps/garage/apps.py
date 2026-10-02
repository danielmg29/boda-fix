from django.apps import AppConfig


class GarageConfig(AppConfig):
    name = "apps.garage"
    label = "garage"

    def ready(self):
        from apps.garage import commands, rules, stats  # noqa: F401  (registers on import)
