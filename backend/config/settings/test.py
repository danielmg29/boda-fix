from .base import *  # noqa: F401,F403

# Tests must not need Redis or a mail server.
CACHES = {"default": {"BACKEND": "django.core.cache.backends.locmem.LocMemCache"}}
CHANNEL_LAYERS = {"default": {"BACKEND": "channels.layers.InMemoryChannelLayer"}}
TASKS = {"default": {"BACKEND": "django.tasks.backends.immediate.ImmediateBackend"}}
MAILERS = {"default": {"BACKEND": "django.core.mail.backends.locmem.EmailBackend"}}
PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]   # fast, tests only
DATABASES["default"]["OPTIONS"]["pool"] = False                         # noqa: F405
MEDIA_ROOT = "/tmp/boda-test-media"
