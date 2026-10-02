"""Settings shared by every environment. dev.py, test.py and prod.py import from here."""
from pathlib import Path

import environ

BASE_DIR = Path(__file__).resolve().parent.parent.parent      # .../backend
REPO_DIR = BASE_DIR.parent                                     # .../boda-fix

env = environ.Env()
environ.Env.read_env(REPO_DIR / ".env")                        # optional; real env vars win

SECRET_KEY = env("SECRET_KEY", default="dev-only-not-secret-change-me")
DEBUG = env.bool("DEBUG", default=False)
# 10.0.2.2 is the Android emulator's name for the computer it runs on.
ALLOWED_HOSTS = env.list("ALLOWED_HOSTS", default=["localhost", "127.0.0.1", "10.0.2.2"])

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "channels",
    "django_tasks_db",
    "core",
    "apps.accounts",
    "apps.garage",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "core.bearer.BearerTokenMiddleware",                       # phones sign in with tokens
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"
ASGI_APPLICATION = "config.asgi.application"
AUTH_USER_MODEL = "accounts.User"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

TEMPLATES = [{
    "BACKEND": "django.template.backends.django.DjangoTemplates",
    "DIRS": [],
    "APP_DIRS": True,
    "OPTIONS": {"context_processors": [
        "django.template.context_processors.request",
        "django.contrib.auth.context_processors.auth",
        "django.contrib.messages.context_processors.messages",
    ]},
}]

# --- Data stores -----------------------------------------------------------
DATABASES = {"default": env.db("DATABASE_URL", default="postgres://boda:boda@localhost:5432/boda")}
DATABASES["default"]["CONN_MAX_AGE"] = 0                       # a pool is used instead
DATABASES["default"].setdefault("OPTIONS", {})["pool"] = env.bool("DB_POOL", default=True)

REDIS_URL = env("REDIS_URL", default="redis://localhost:6379/0")
CACHES = {"default": {"BACKEND": "django.core.cache.backends.redis.RedisCache", "LOCATION": REDIS_URL}}
CHANNEL_LAYERS = {"default": {
    "BACKEND": "channels_redis.core.RedisChannelLayer",
    # redis-py 8 times out any read after 5 s by default, and Channels waits for messages
    # with 5-second blocking reads: the two race and every WebSocket drops after ~5 s.
    # A longer read timeout for the channel layer only; the cache keeps the fast default.
    "CONFIG": {"hosts": [CHANNEL_REDIS := {"address": REDIS_URL, "socket_timeout": 30, "socket_connect_timeout": 5}],
               "capacity": 1500, "expiry": 30},
}}
TASKS = {"default": {"BACKEND": "django_tasks_db.DatabaseBackend", "QUEUES": ["default"]}}

# --- Sessions, cookies and CSRF (the browser never sees a token) -----------
SESSION_COOKIE_HTTPONLY = True
SESSION_COOKIE_SAMESITE = "Lax"
CSRF_COOKIE_HTTPONLY = False                                   # the web client reads it
CSRF_TRUSTED_ORIGINS = env.list("CSRF_TRUSTED_ORIGINS", default=["http://localhost:3000"])
WEB_ORIGINS = env.list("WEB_ORIGINS", default=["http://localhost:3000"])   # WebSocket origin check

# --- Bounded resources (Pillar 4) -----------------------------------------
DATA_UPLOAD_MAX_MEMORY_SIZE = 1_048_576                        # 1 MB JSON bodies

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator", "OPTIONS": {"min_length": 10}},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
]

LANGUAGE_CODE = "en-gb"
TIME_ZONE = "Africa/Nairobi"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
MEDIA_URL = "/media/"
MEDIA_ROOT = env("MEDIA_ROOT", default=str(BASE_DIR / "media"))
STATIC_ROOT = BASE_DIR / "staticfiles"

# Django 6.1 configures email through MAILERS (the old EMAIL_* settings are deprecated).
MAILERS = {"default": {
    "BACKEND": env("MAIL_BACKEND", default="django.core.mail.backends.smtp.EmailBackend"),
    "OPTIONS": {
        "host": env("MAIL_HOST", default="localhost"),
        "port": env.int("MAIL_PORT", default=1025),               # Mailpit in development
        "username": env("MAIL_USER", default="") or None,
        "password": env("MAIL_PASSWORD", default="") or None,
        "use_tls": env.bool("MAIL_USE_TLS", default=False),
        "timeout": 10,
    },
}}
DEFAULT_FROM_EMAIL = env("DEFAULT_FROM_EMAIL", default="Boda Fix <no-reply@bodafix.local>")
WEB_URL = env("WEB_URL", default="http://localhost:3000")

# --- Adaptive Convergence settings ----------------------------------------
AC_CONTRACT_VERSION = "1.0.0"                                  # bump with every contract change
AC_AUTH = {
    "mode": "multi",                                           # one person can join many garages
    "verification": env.list("AC_VERIFICATION", default=["email"]),
    "code_ttl_seconds": 600,
    "code_attempts": 5,
}
AC_TOKENS = {"access_seconds": 600, "refresh_days": 30}          # phones: 10 minutes / 30 days
AC_MAX_UPLOAD_BYTES = 5 * 1024 * 1024                              # one photo, after the phone shrinks it

LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "handlers": {"console": {"class": "logging.StreamHandler"}},
    "root": {"handlers": ["console"], "level": "INFO"},
}
