"""Settings, all from environment variables (see .env.example)."""

from __future__ import annotations

import json
import os
from dataclasses import dataclass, field
from pathlib import Path

# SHA-256 of "Apple Root CA - G3" (DER), the root of StoreKit 2 signed
# transactions: https://www.apple.com/certificateauthority/
APPLE_ROOT_CA_G3_SHA256 = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179"

DEFAULT_PRODUCTS = {
    "com.gamedevtoi.brushloom.credits5": 5,
    "com.gamedevtoi.brushloom.credits20": 20,
}


@dataclass
class Settings:
    data: Path = Path("/data")
    bundle_id: str = "com.gamedevtoi.brushloom"
    free_credits: int = 2
    job_cost: int = 1
    products: dict = field(default_factory=lambda: dict(DEFAULT_PRODUCTS))
    pipeline: str = "/app/pipeline/rig.py"
    quality: str = "high"
    workers: int = 2
    job_timeout: int = 900
    daily_usd_cap: float = 20.0       # all users together, per UTC day
    user_daily_jobs: int = 10
    allow_sandbox: bool = True        # TestFlight purchases are Sandbox
    apple_root_sha256: str = APPLE_ROOT_CA_G3_SHA256
    check_apple_oids: bool = True
    moderation: bool = True
    keep_days: int = 30
    max_upload: int = 10 * 1024 * 1024
    dev_auth: bool = False            # tests only: "dev:<sub>" instead of an Apple token

    @staticmethod
    def from_env() -> "Settings":
        e = os.environ.get
        s = Settings()
        s.data = Path(e("BL_DATA", str(s.data)))
        s.bundle_id = e("BL_BUNDLE_ID", s.bundle_id)
        s.free_credits = int(e("BL_FREE_CREDITS", s.free_credits))
        s.job_cost = int(e("BL_JOB_COST", s.job_cost))
        if e("BL_PRODUCTS"):
            s.products = {k: int(v) for k, v in json.loads(e("BL_PRODUCTS")).items()}
        s.pipeline = e("BL_PIPELINE", s.pipeline)
        s.quality = e("BL_QUALITY", s.quality)
        s.workers = int(e("BL_WORKERS", s.workers))
        s.job_timeout = int(e("BL_JOB_TIMEOUT", s.job_timeout))
        s.daily_usd_cap = float(e("BL_DAILY_USD_CAP", s.daily_usd_cap))
        s.user_daily_jobs = int(e("BL_USER_DAILY_JOBS", s.user_daily_jobs))
        s.allow_sandbox = e("BL_ALLOW_SANDBOX", "1") == "1"
        s.moderation = e("BL_MODERATION", "1") == "1"
        s.keep_days = int(e("BL_KEEP_DAYS", s.keep_days))
        return s
