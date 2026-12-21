"""Runs the AI pipeline (tool/ai_proto/rig.py) for queued jobs."""

from __future__ import annotations

import base64
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import traceback
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from .config import Settings
from .db import DB

RESULT_FILES = ("preview.png", "pose.png", "result.ora", "rig.json", "sheet.png")


def day_start() -> float:
    t = time.gmtime()
    return time.mktime((t.tm_year, t.tm_mon, t.tm_mday, 0, 0, 0, 0, 0, 0)) - time.timezone


def moderate(png: bytes) -> bool:
    """True if OpenAI's moderation flags the image."""
    key = os.environ.get("OPENAI_API_KEY", "")
    body = json.dumps({"model": "omni-moderation-latest", "input": [
        {"type": "image_url", "image_url": {"url": "data:image/png;base64," + base64.b64encode(png).decode()}}]}).encode()
    req = urllib.request.Request("https://api.openai.com/v1/moderations", data=body, method="POST")
    req.add_header("Authorization", f"Bearer {key}")
    req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=60) as r:
        res = json.loads(r.read())
    return bool(res["results"][0]["flagged"])


class Runner:
    def __init__(self, db: DB, s: Settings, moderate_fn=moderate):
        self.db, self.s, self.moderate = db, s, moderate_fn
        self.pool = ThreadPoolExecutor(max_workers=max(1, s.workers))
        self.jobs_dir = s.data / "jobs"
        self.jobs_dir.mkdir(parents=True, exist_ok=True)

    def start(self) -> None:
        # Jobs cut off by a restart run again.
        for j in self.db.q("SELECT id FROM jobs WHERE status IN ('queued','running') ORDER BY created"):
            self.db.set_job(j["id"], status="queued")
            self.submit(j["id"])
        threading.Thread(target=self._cleanup_loop, daemon=True).start()

    def submit(self, jid: str) -> None:
        self.pool.submit(self._run_safe, jid)

    def dir(self, jid: str) -> Path:
        return self.jobs_dir / jid

    def spent_today(self) -> float:
        r = self.db.one("SELECT COALESCE(SUM(usd),0) AS u, "
                        "SUM(CASE WHEN status IN ('queued','running') THEN 1 ELSE 0 END) AS n "
                        "FROM jobs WHERE created>=?", day_start())
        return float(r["u"]) + 0.2 * float(r["n"] or 0)  # in-flight jobs at a pessimistic price

    def _run_safe(self, jid: str) -> None:
        try:
            self._run(jid)
        except Exception as e:  # noqa: BLE001
            traceback.print_exc()
            self._fail(jid, f"internal: {e.__class__.__name__}")

    def _fail(self, jid: str, error: str) -> None:
        self.db.set_job(jid, status="failed", error=error, finished=time.time())
        self.db.refund(jid)

    def _run(self, jid: str) -> None:
        j = self.db.job(jid)
        if not j or j["status"] != "queued":
            return
        d = self.dir(jid)
        self.db.set_job(jid, status="running", started=time.time())
        ref = d / "ref.png"
        if self.s.moderation and self.moderate(ref.read_bytes()):
            self._fail(jid, "moderation")
            return
        cmd = [sys.executable, self.s.pipeline, str(ref), "--dir", str(d / "out"),
               "--views", j["views"], "--quality", self.s.quality]
        try:
            p = subprocess.run(cmd, capture_output=True, text=True, timeout=self.s.job_timeout)
        except subprocess.TimeoutExpired:
            self._fail(jid, "timeout")
            return
        (d / "log.txt").write_text(p.stdout[-20000:] + "\n--- stderr ---\n" + p.stderr[-20000:], encoding="utf-8")
        summary_file = d / "out" / "summary.json"
        summary = json.loads(summary_file.read_text(encoding="utf-8")) if summary_file.exists() else {}
        usd = float(summary.get("usd", 0))
        views = summary.get("views", [])
        if p.returncode != 0 or not views:
            self.db.set_job(jid, usd=usd)
            self._fail(jid, "generation failed")
            return
        result = {v: [f for f in RESULT_FILES if (d / "out" / v / f).exists()] for v in views}
        self.db.set_job(jid, status="done", finished=time.time(), usd=usd, result=json.dumps(result),
                        error=",".join(summary.get("failed", [])) or None)

    def _cleanup_loop(self) -> None:
        while True:
            try:
                cutoff = time.time() - self.s.keep_days * 86400
                for j in self.db.q("SELECT id FROM jobs WHERE created<? AND status IN ('done','failed')", cutoff):
                    shutil.rmtree(self.dir(j["id"]), ignore_errors=True)
                    self.db.set_job(j["id"], result=None)
            except Exception:  # noqa: BLE001
                traceback.print_exc()
            time.sleep(6 * 3600)
