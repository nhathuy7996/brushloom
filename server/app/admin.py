"""Admin commands, run inside the container:

  docker exec brushloom-api python -m app.admin stats
  docker exec brushloom-api python -m app.admin grant USER_ID CREDITS NOTE
  docker exec brushloom-api python -m app.admin testuser NAME   # a session token for manual tests
"""

from __future__ import annotations

import sys
import time

from .config import Settings
from .db import DB
from .jobs import day_start


def main(argv: list[str]) -> None:
    s = Settings.from_env()
    db = DB(s.data / "brushloom.db")
    cmd = argv[0] if argv else "stats"
    if cmd == "stats":
        users = db.one("SELECT COUNT(*) n FROM users")["n"]
        today = db.one("SELECT COUNT(*) n, COALESCE(SUM(usd),0) u FROM jobs WHERE created>=?", day_start())
        total = db.one("SELECT COUNT(*) n, COALESCE(SUM(usd),0) u FROM jobs")
        bought = db.one("SELECT COUNT(*) n, COALESCE(SUM(delta),0) c FROM ledger WHERE reason='purchase'")
        by = db.q("SELECT status, COUNT(*) n FROM jobs GROUP BY status")
        print(f"users {users}")
        print(f"jobs today {today['n']} (${today['u']:.2f}), all time {total['n']} (${total['u']:.2f})")
        print("jobs by status:", ", ".join(f"{r['status']} {r['n']}" for r in by) or "none")
        print(f"purchases {bought['n']} ({bought['c']} credits)")
    elif cmd == "grant":
        uid, n = int(argv[1]), int(argv[2])
        note = " ".join(argv[3:]) or "manual"
        db.add_credits(uid, n, "grant", f"{uid}:{time.time()}", note)
        print(f"user {uid}: {db.balance(uid)} credits")
    elif cmd == "testuser":
        u, _ = db.user_for_sub("test:" + argv[1], s.free_credits)
        print(f"user {u['id']}, credits {db.balance(u['id'])}")
        print(db.new_session(u["id"]))
    else:
        print(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
