"""
Django settings for the TerraJobs backend.

TerraJobs is a marketplace connecting day-labour workers ("mardikor") with
people who want to hire them, replacing the Telegram-admin model.

Money model (important):
- The actual job payment is settled in CASH/CARD directly between hirer and
  worker. It never flows through this system.
- Each worker keeps a pre-funded COMMISSION WALLET. When a worker is attached
  to a job, the platform commission is *reserved* from their wallet, and
  *captured* (kept as platform revenue) when the work is confirmed.
- Because we only ever hold the worker's own prepaid commission (never a
  general-purpose balance that moves between users), the regulatory surface is
  smaller than a full e-wallet. Still: confirm the licensing structure with an
  Uzbek fintech lawyer before going live (see README).
"""
from datetime import timedelta
from pathlib import Path
import os

try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:  # dotenv is optional in production
    pass

BASE_DIR = Path(__file__).resolve().parent.parent


# --- Python 3.14 compatibility shim for Django 5.1 ---
# Django 5.1's BaseContext.__copy__ uses `copy(super())` and then sets
# attributes on the result. On Python 3.14 the copied super() object no
# longer exposes __dict__ for attribute assignment, so admin pages that
# render template includes crash with:
#   AttributeError: 'super' object has no attribute 'dicts' and no __dict__
# We patch __copy__ to bypass super() entirely. Remove this once we move
# to Django 6.0+ or downgrade to Python 3.13.
import sys
if sys.version_info >= (3, 14):
    from django.template.context import BaseContext as _BaseContext

    def _patched_copy(self):
        new = self.__class__.__new__(self.__class__)
        new.__dict__.update(self.__dict__)
        new.dicts = self.dicts[:]
        return new

    _BaseContext.__copy__ = _patched_copy


def env(key, default=None):
    return os.environ.get(key, default)


def env_bool(key, default=False):
    val = os.environ.get(key)
    if val is None:
        return default
    return val.strip().lower() in {"1", "true", "yes", "on"}


# --- Core ---------------------------------------------------------------
SECRET_KEY = env("DJANGO_SECRET_KEY", "dev-insecure-change-me-in-production")
DEBUG = env_bool("DJANGO_DEBUG", True)
ALLOWED_HOSTS = [h for h in env("DJANGO_ALLOWED_HOSTS", "*").split(",") if h]

INSTALLED_APPS = [
    # 'daphne' must come first so runserver uses the ASGI/Channels server.
    "daphne",
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    # third party
    "rest_framework",
    # Bundled with simplejwt. Installing it makes every issued refresh token
    # an OutstandingToken row, which is what lets us REVOKE a user's refresh
    # tokens (see accounts.views.ChangePasswordView). Without it a stolen
    # refresh token stays valid for the full REFRESH_TOKEN_LIFETIME (30 days)
    # even after the victim changes their password.
    "rest_framework_simplejwt.token_blacklist",
    "corsheaders",
    "channels",
    # local apps
    "accounts",
    "wallet",
    "jobs",
    "reviews",
    "chat",
    "disputes",
    "notifications",
    "siteconfig",
]

MIDDLEWARE = [
    "corsheaders.middleware.CorsMiddleware",
    "django.middleware.security.SecurityMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.debug",
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"
ASGI_APPLICATION = "config.asgi.application"

# --- Database -----------------------------------------------------------
# SQLite for local dev. Switch to PostgreSQL for production (see README).
if env("DATABASE_URL"):
    # Minimal DATABASE_URL parsing for postgres://user:pass@host:port/name
    import urllib.parse as _url
    _u = _url.urlparse(env("DATABASE_URL"))
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.postgresql",
            "NAME": _u.path.lstrip("/"),
            "USER": _u.username,
            "PASSWORD": _u.password,
            "HOST": _u.hostname,
            "PORT": _u.port or "",
        }
    }
else:
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.sqlite3",
            "NAME": BASE_DIR / "db.sqlite3",
        }
    }

AUTH_USER_MODEL = "accounts.User"

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator"},
]

# --- I18N / TZ ----------------------------------------------------------
LANGUAGE_CODE = "en-us"
TIME_ZONE = "Asia/Tashkent"
USE_I18N = True
USE_TZ = True

# --- Static / Media -----------------------------------------------------
STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
MEDIA_URL = "media/"
MEDIA_ROOT = BASE_DIR / "media"

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# --- DRF / Auth ---------------------------------------------------------
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": (
        "rest_framework_simplejwt.authentication.JWTAuthentication",
        "rest_framework.authentication.SessionAuthentication",
    ),
    "DEFAULT_PERMISSION_CLASSES": (
        "rest_framework.permissions.IsAuthenticated",
    ),
    "DEFAULT_PAGINATION_CLASS": "rest_framework.pagination.PageNumberPagination",
    "PAGE_SIZE": 20,
    # Wallet/jobs domain exceptions -> meaningful 4xx instead of 500.
    "EXCEPTION_HANDLER": "config.exception_handler.custom_exception_handler",
}

SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=60),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=30),
}

CORS_ALLOW_ALL_ORIGINS = DEBUG  # tighten in production

# --- Channels (websockets / real-time chat) ----------------------------
# Env-driven: "memory" (default) is fine for a single dev process; a
# multi-worker deployment MUST set CHANNEL_BACKEND=redis with all workers
# pointed at the same REDIS_URL, or group_send from one worker never reaches
# a socket held open by another (silently dropped notifications).
CHANNEL_BACKEND = env("CHANNEL_BACKEND", "memory")
REDIS_URL = env("REDIS_URL", "redis://localhost:6379/0")

if CHANNEL_BACKEND == "redis":
    CHANNEL_LAYERS = {
        "default": {
            "BACKEND": "channels_redis.core.RedisChannelLayer",
            "CONFIG": {"hosts": [REDIS_URL]},
        },
    }
else:
    CHANNEL_LAYERS = {
        "default": {"BACKEND": "channels.layers.InMemoryChannelLayer"},
    }

# --- Push notifications (FCM) ------------------------------------------
# Absolute path to a Firebase service-account JSON key. When empty, FCM push
# is disabled and the app falls back to in-app + websocket notifications only.
# Generate it at: Firebase console -> Project settings -> Service accounts.
FIREBASE_CREDENTIALS = env("FIREBASE_CREDENTIALS", "") or None

# Base URL used to build payment return links (Click/Payme). Override in env.
PAYMENT_RETURN_BASE = env("PAYMENT_RETURN_BASE", "http://127.0.0.1:8000")

# --- Payment provider callbacks (Click / Payme) --------------------------
# Signing keys from each provider's merchant cabinet. Both default to empty;
# while BOTH are empty the top-up callback endpoint is disabled entirely and
# answers 503, so payments cannot go live by accident (spec §11, §15).
CLICK_SECRET_KEY = env("CLICK_SECRET_KEY", "")
PAYME_MERCHANT_KEY = env("PAYME_MERCHANT_KEY", "")
PAYMENT_CALLBACKS_ENABLED = bool(CLICK_SECRET_KEY or PAYME_MERCHANT_KEY)

# --- TerraJobs business rules -------------------------------------------
# All money values are in UZS (Uzbek so'm), stored as integer-valued Decimals.
TERRAJOBS = {
    # Standard platform commission rate taken from each job.
    "COMMISSION_RATE_DEFAULT": "0.15",
    # Loyalty tier: workers with >= this many completed jobs pay the lower rate.
    "COMMISSION_RATE_LOYAL": "0.10",
    "LOYAL_THRESHOLD_JOBS": 50,
    # Minimum first top-up / minimum balance required to accept jobs (UZS).
    "MIN_WALLET_BALANCE": "50000",
    # Hours after proof upload before a job auto-confirms (if hirer is silent).
    "AUTO_CONFIRM_HOURS": 48,
    # A worker is blocked from taking new jobs if they have any job that is
    # overdue for proof upload by more than this many hours.
    "PROOF_OVERDUE_BLOCK_HOURS": 24,
}

# --- Production: TLS proxy, CSRF/CORS, email --------------------------------
# All env-driven; defaults keep local dev behaviour unchanged.

# Behind nginx terminating TLS -> trust the forwarded scheme so Django builds
# https:// URLs and the admin/CSRF works over HTTPS.
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
USE_X_FORWARDED_HOST = True

# Domains allowed to submit forms (admin login, DRF) when DEBUG is off.
CSRF_TRUSTED_ORIGINS = [o for o in env("CSRF_TRUSTED_ORIGINS", "").split(",") if o]

# Optional explicit CORS allow-list (native mobile apps don't need CORS; a web
# frontend does). Comma-separated origins in CORS_ALLOWED_ORIGINS.
_cors_origins = [o for o in env("CORS_ALLOWED_ORIGINS", "").split(",") if o]
if _cors_origins:
    CORS_ALLOWED_ORIGINS = _cors_origins

# --- Email (transactional "no-reply") --------------------------------------
# Defaults target a local mail server (Postfix) reachable from the container.
EMAIL_BACKEND = env("EMAIL_BACKEND", "django.core.mail.backends.smtp.EmailBackend")
EMAIL_HOST = env("EMAIL_HOST", "localhost")
EMAIL_PORT = int(env("EMAIL_PORT", "25"))
EMAIL_HOST_USER = env("EMAIL_HOST_USER", "")
EMAIL_HOST_PASSWORD = env("EMAIL_HOST_PASSWORD", "")
EMAIL_USE_TLS = env_bool("EMAIL_USE_TLS", False)
EMAIL_TIMEOUT = int(env("EMAIL_TIMEOUT", "10"))
DEFAULT_FROM_EMAIL = env("DEFAULT_FROM_EMAIL", "no-reply@api-handsman.devarkdev.uz")
SERVER_EMAIL = DEFAULT_FROM_EMAIL
