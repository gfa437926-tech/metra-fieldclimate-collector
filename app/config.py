import os
from dotenv import load_dotenv

load_dotenv()


def required(name: str) -> str:
    value = os.getenv(name, "").strip()
    if not value:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value


FIELDCLIMATE_CLIENT_ID = required("FIELDCLIMATE_CLIENT_ID")
FIELDCLIMATE_CLIENT_SECRET = required("FIELDCLIMATE_CLIENT_SECRET")
TOKEN_URL = os.getenv("FIELDCLIMATE_TOKEN_URL", "https://oauth.fieldclimate.com/token")
API_BASE = os.getenv("FIELDCLIMATE_API_BASE", "https://api.fieldclimate.com/v2").rstrip("/")
GROUPS = [x.strip() for x in os.getenv("SYNC_GROUPS", "hourly,daily").split(",") if x.strip()]
if not GROUPS or any(group not in {"hourly", "daily"} for group in GROUPS):
    raise RuntimeError("SYNC_GROUPS must contain hourly and/or daily.")
# Tier 1 subscriptions expose the most recent 31 days. Raise this value only
# after confirming that the account has Tier 2 or Tier 3 access.
DATA_ACCESS_DAYS = max(1, min(int(os.getenv("FIELDCLIMATE_DATA_ACCESS_DAYS", "31")), 36500))
LOOKBACK_DAYS = max(1, min(int(os.getenv("SYNC_LOOKBACK_DAYS", "30")), DATA_ACCESS_DAYS))
FETCH_CHUNK_DAYS = max(1, min(int(os.getenv("FIELDCLIMATE_FETCH_CHUNK_DAYS", "60")), 60))
INTERVAL_SECONDS = max(60, int(os.getenv("SYNC_INTERVAL_SECONDS", "7200")))
TIMEZONE_CACHE_DAYS = max(1, min(int(os.getenv("TIMEZONE_CACHE_DAYS", "7")), 90))
POSTGRES_DSN = os.getenv("FIELDCLIMATE_POSTGRES", "").strip()
