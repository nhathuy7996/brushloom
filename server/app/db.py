"""SQLite store: users, sessions, the credit ledger and jobs.

Credits are never stored as a number: the balance is the sum of the
ledger. Every ledger row has a (reason, ref) that is unique, so a purchase
(ref = Apple transactionId) or a job charge/refund (ref = job id) can never
be counted twice."""

from __future__ import annotations

import hashlib
import secrets
import sqlite3
import threading
import time
import uuid
from pathlib import Path

SCHEMA = """
PRAGMA journal_mode=WAL;
CREATE TABLE IF NOT EXISTS users(
  id INTEGER PRIMARY KEY,
  apple_sub TEXT UNIQUE NOT NULL,
  account_token TEXT UNIQUE NOT NULL,     -- StoreKit appAccountToken (UUID)
  created REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS deleted_subs(  -- no second round of free credits after deleting
  sub_hash TEXT PRIMARY KEY, deleted REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions(
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS ledger(
  id INTEGER PRIMARY KEY,
  user_id INTEGER NOT NULL,
  delta INTEGER NOT NULL,
  reason TEXT NOT NULL,                   -- signup, purchase, job, refund, grant
  ref TEXT NOT NULL,
  detail TEXT,
  created REAL NOT NULL,
  UNIQUE(reason, ref)
);
CREATE INDEX IF NOT EXISTS ledger_user ON ledger(user_id);
CREATE TABLE IF NOT EXISTS jobs(
  id TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL,
  status TEXT NOT NULL,                   -- queued, running, done, failed
  views TEXT NOT NULL,
  created REAL NOT NULL,
  started REAL,
  finished REAL,
  error TEXT,
  usd REAL NOT NULL DEFAULT 0,
  result TEXT
);
CREATE INDEX IF NOT EXISTS jobs_user ON jobs(user_id, created);
"""


def _hash(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


class NotEnoughCredits(Exception):
    pass


class DB:
    def __init__(self, path: Path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self._c = sqlite3.connect(str(path), check_same_thread=False, isolation_level=None)
        self._c.row_factory = sqlite3.Row
        self._c.execute("PRAGMA foreign_keys=ON")
        self._lock = threading.RLock()
        with self._lock:
            self._c.executescript(SCHEMA)

    def q(self, sql: str, *args) -> list[sqlite3.Row]:
        with self._lock:
            return self._c.execute(sql, args).fetchall()

    def one(self, sql: str, *args):
        r = self.q(sql, *args)
        return r[0] if r else None

    # ---- users and sessions

    def user_for_sub(self, sub: str, free_credits: int) -> tuple[sqlite3.Row, bool]:
        """The user for an Apple subject, created (with free credits) on first sign-in."""
        with self._lock:
            u = self.one("SELECT * FROM users WHERE apple_sub=?", sub)
            if u:
                return u, False
            now = time.time()
            self._c.execute("BEGIN IMMEDIATE")
            try:
                cur = self._c.execute("INSERT INTO users(apple_sub, account_token, created) VALUES(?,?,?)",
                                      (sub, str(uuid.uuid4()), now))
                uid = cur.lastrowid
                again = self._c.execute("SELECT 1 FROM deleted_subs WHERE sub_hash=?", (_hash(sub),)).fetchone()
                if free_credits > 0 and not again:
                    self._c.execute("INSERT INTO ledger(user_id, delta, reason, ref, created) VALUES(?,?,?,?,?)",
                                    (uid, free_credits, "signup", str(uid), now))
                self._c.execute("COMMIT")
            except Exception:
                self._c.execute("ROLLBACK")
                raise
            return self.one("SELECT * FROM users WHERE id=?", uid), True

    def new_session(self, user_id: int) -> str:
        token = secrets.token_urlsafe(32)
        self.q("INSERT INTO sessions(token_hash, user_id, created) VALUES(?,?,?)", _hash(token), user_id, time.time())
        return token

    def user_for_token(self, token: str):
        return self.one("SELECT u.* FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.token_hash=?", _hash(token))

    def delete_user(self, user_id: int) -> None:
        with self._lock:
            u = self.one("SELECT * FROM users WHERE id=?", user_id)
            if not u:
                return
            self._c.execute("BEGIN IMMEDIATE")
            try:
                self._c.execute("INSERT OR IGNORE INTO deleted_subs(sub_hash, deleted) VALUES(?,?)",
                                (_hash(u["apple_sub"]), time.time()))
                self._c.execute("DELETE FROM sessions WHERE user_id=?", (user_id,))
                self._c.execute("DELETE FROM jobs WHERE user_id=?", (user_id,))
                # Keep purchase rows (anonymous) so a transaction can't be redeemed again.
                self._c.execute("DELETE FROM ledger WHERE user_id=? AND reason<>'purchase'", (user_id,))
                self._c.execute("UPDATE ledger SET user_id=0 WHERE user_id=?", (user_id,))
                self._c.execute("DELETE FROM users WHERE id=?", (user_id,))
                self._c.execute("COMMIT")
            except Exception:
                self._c.execute("ROLLBACK")
                raise

    # ---- credits

    def balance(self, user_id: int) -> int:
        r = self.one("SELECT COALESCE(SUM(delta),0) AS b FROM ledger WHERE user_id=?", user_id)
        return int(r["b"])

    def add_credits(self, user_id: int, delta: int, reason: str, ref: str, detail: str = "") -> bool:
        """False if (reason, ref) was already recorded."""
        try:
            self.q("INSERT INTO ledger(user_id, delta, reason, ref, detail, created) VALUES(?,?,?,?,?,?)",
                   user_id, delta, reason, ref, detail, time.time())
            return True
        except sqlite3.IntegrityError:
            return False

    def ledger_owner(self, reason: str, ref: str):
        r = self.one("SELECT user_id FROM ledger WHERE reason=? AND ref=?", reason, ref)
        return None if r is None else r["user_id"]

    # ---- jobs

    def create_job(self, user_id: int, views: str, cost: int) -> str:
        """Charges [cost] and queues a job in one transaction."""
        jid = uuid.uuid4().hex
        with self._lock:
            self._c.execute("BEGIN IMMEDIATE")
            try:
                b = self._c.execute("SELECT COALESCE(SUM(delta),0) FROM ledger WHERE user_id=?", (user_id,)).fetchone()[0]
                if b < cost:
                    raise NotEnoughCredits()
                now = time.time()
                self._c.execute("INSERT INTO jobs(id, user_id, status, views, created) VALUES(?,?,?,?,?)",
                                (jid, user_id, "queued", views, now))
                if cost:
                    self._c.execute("INSERT INTO ledger(user_id, delta, reason, ref, created) VALUES(?,?,?,?,?)",
                                    (user_id, -cost, "job", jid, now))
                self._c.execute("COMMIT")
            except Exception:
                self._c.execute("ROLLBACK")
                raise
        return jid

    def job(self, jid: str):
        return self.one("SELECT * FROM jobs WHERE id=?", jid)

    def set_job(self, jid: str, **cols) -> None:
        keys = list(cols)
        self.q(f"UPDATE jobs SET {', '.join(k + '=?' for k in keys)} WHERE id=?", *[cols[k] for k in keys], jid)

    def refund(self, jid: str) -> None:
        j = self.job(jid)
        charged = self.one("SELECT delta FROM ledger WHERE reason='job' AND ref=?", jid)
        if j and charged:
            self.add_credits(j["user_id"], -charged["delta"], "refund", jid)
