"""Brushloom AI backend: Sign in with Apple, credits bought with StoreKit 2,
and jobs that turn a reference image into rig-ready puppet kits.

API (all under /v1, JSON; auth: "Authorization: Bearer <token>"):
  POST   /v1/auth/apple        {identityToken}            -> {token, user}
  GET    /v1/me                                           -> {user}
  DELETE /v1/me                                           -> account and data deleted
  GET    /v1/products                                     -> product ids and credits
  POST   /v1/purchases         {signedTransaction}        -> {credits, added}
  POST   /v1/jobs              multipart: image, views    -> {job}
  GET    /v1/jobs                                         -> {jobs}
  GET    /v1/jobs/{id}                                    -> {job}
  GET    /v1/jobs/{id}/files/{view}/{name}                -> file
"""

from __future__ import annotations

import io
import json
import shutil
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.responses import FileResponse, HTMLResponse
from PIL import Image
from pydantic import BaseModel

from .apple import AppleError, SignInWithApple, verify_signed_transaction
from .config import Settings
from .db import DB, NotEnoughCredits
from .jobs import RESULT_FILES, Runner, day_start

VIEWS = ("side", "front")


class AppleLogin(BaseModel):
    identityToken: str


class Purchase(BaseModel):
    signedTransaction: str


def create_app(s: Settings, apple: SignInWithApple | None = None, runner_factory=Runner,
               start_runner: bool = True) -> FastAPI:
    db = DB(s.data / "brushloom.db")
    apple = apple or SignInWithApple(s.bundle_id)
    runner = runner_factory(db, s)
    @asynccontextmanager
    async def lifespan(_app):
        if start_runner:
            runner.start()
        yield

    app = FastAPI(title="Brushloom AI", docs_url=None, redoc_url=None, lifespan=lifespan)
    app.state.db, app.state.runner, app.state.settings = db, runner, s

    def user_json(u) -> dict:
        return {"id": u["id"], "credits": db.balance(u["id"]), "appAccountToken": u["account_token"]}

    def current_user(authorization: str = Header(default="")):
        token = authorization.removeprefix("Bearer ").strip()
        u = db.user_for_token(token) if token else None
        if not u:
            raise HTTPException(401, "sign in required")
        return u

    def job_json(j) -> dict:
        res = json.loads(j["result"]) if j["result"] else {}
        return {"id": j["id"], "status": j["status"], "views": j["views"].split(","),
                "error": j["error"], "created": j["created"], "finished": j["finished"],
                "files": {v: {f: f"/v1/jobs/{j['id']}/files/{v}/{f}" for f in files} for v, files in res.items()}}

    @app.get("/healthz")
    def healthz():
        return {"ok": True}

    pages = Path(__file__).parent / "pages"

    @app.get("/privacy", response_class=HTMLResponse)
    def privacy():
        return HTMLResponse((pages / "privacy.html").read_text(encoding="utf-8"))

    @app.get("/support", response_class=HTMLResponse)
    @app.get("/", response_class=HTMLResponse)
    def support():
        return HTMLResponse((pages / "support.html").read_text(encoding="utf-8"))

    @app.post("/v1/auth/apple")
    def auth_apple(body: AppleLogin):
        if s.dev_auth and body.identityToken.startswith("dev:"):
            sub = body.identityToken[4:]
        else:
            try:
                sub = apple.subject(body.identityToken)
            except AppleError as e:
                raise HTTPException(401, str(e))
        u, new = db.user_for_sub(sub, s.free_credits)
        return {"token": db.new_session(u["id"]), "new": new, "user": user_json(u)}

    @app.get("/v1/me")
    def me(u=Depends(current_user)):
        return {"user": user_json(u)}

    @app.delete("/v1/me")
    def delete_me(u=Depends(current_user)):
        for j in db.q("SELECT id FROM jobs WHERE user_id=?", u["id"]):
            shutil.rmtree(runner.dir(j["id"]), ignore_errors=True)
        db.delete_user(u["id"])
        return {"deleted": True}

    @app.get("/v1/products")
    def products():
        return {"products": [{"id": k, "credits": v} for k, v in s.products.items()], "jobCost": s.job_cost}

    @app.post("/v1/purchases")
    def purchase(body: Purchase, u=Depends(current_user)):
        try:
            t = verify_signed_transaction(body.signedTransaction, s.apple_root_sha256, s.check_apple_oids)
        except AppleError as e:
            raise HTTPException(400, str(e))
        if t.get("bundleId") != s.bundle_id:
            raise HTTPException(400, "wrong app")
        credits = s.products.get(t.get("productId"))
        if not credits:
            raise HTTPException(400, "unknown product")
        env = t.get("environment", "Production")
        if env != "Production" and not (env in ("Sandbox", "Xcode") and s.allow_sandbox):
            raise HTTPException(400, "sandbox purchases are not accepted")
        if t.get("revocationDate"):
            raise HTTPException(400, "purchase was refunded")
        token = t.get("appAccountToken")
        if token and token != u["account_token"]:
            raise HTTPException(409, "purchase belongs to another account")
        tid = str(t.get("transactionId") or "")
        if not tid:
            raise HTTPException(400, "no transaction id")
        added = db.add_credits(u["id"], credits, "purchase", tid, f"{t.get('productId')} {env}")
        if not added and db.ledger_owner("purchase", tid) != u["id"]:
            raise HTTPException(409, "purchase already used by another account")
        return {"added": credits if added else 0, "user": user_json(u)}

    @app.post("/v1/jobs")
    async def create_job(image: UploadFile = File(...), views: str = Form("side,front"), u=Depends(current_user)):
        vs = [v for v in dict.fromkeys(views.split(",")) if v in VIEWS]
        if not vs:
            raise HTTPException(400, "views must be side and/or front")
        data = await image.read(s.max_upload + 1)
        if len(data) > s.max_upload:
            raise HTTPException(413, "image too large (max 10 MB)")
        try:
            im = Image.open(io.BytesIO(data))
            im.load()
        except Exception:
            raise HTTPException(400, "not an image") from None
        if min(im.size) < 128 or max(im.size) > 8192:
            raise HTTPException(400, "image must be between 128 and 8192 pixels")
        if db.one("SELECT 1 FROM jobs WHERE user_id=? AND status IN ('queued','running')", u["id"]):
            raise HTTPException(409, "a job is already running")
        n = db.one("SELECT COUNT(*) AS n FROM jobs WHERE user_id=? AND created>=?", u["id"], day_start())["n"]
        if n >= s.user_daily_jobs:
            raise HTTPException(429, "daily limit reached")
        if runner.spent_today() >= s.daily_usd_cap:
            raise HTTPException(503, "busy, try again later")
        try:
            jid = db.create_job(u["id"], ",".join(vs), s.job_cost)
        except NotEnoughCredits:
            raise HTTPException(402, "not enough credits") from None
        d = runner.dir(jid)
        d.mkdir(parents=True, exist_ok=True)
        if im.mode not in ("RGB", "RGBA"):
            im = im.convert("RGBA")
        im.thumbnail((2048, 2048))
        im.save(d / "ref.png")
        runner.submit(jid)
        return {"job": job_json(db.job(jid)), "user": user_json(u)}

    @app.get("/v1/jobs")
    def list_jobs(u=Depends(current_user)):
        rows = db.q("SELECT * FROM jobs WHERE user_id=? ORDER BY created DESC LIMIT 50", u["id"])
        return {"jobs": [job_json(j) for j in rows]}

    def own_job(jid: str, u):
        j = db.job(jid)
        if not j or j["user_id"] != u["id"]:
            raise HTTPException(404, "no such job")
        return j

    @app.get("/v1/jobs/{jid}")
    def get_job(jid: str, u=Depends(current_user)):
        return {"job": job_json(own_job(jid, u))}

    @app.get("/v1/jobs/{jid}/files/{view}/{name}")
    def job_file(jid: str, view: str, name: str, u=Depends(current_user)):
        j = own_job(jid, u)
        res = json.loads(j["result"]) if j["result"] else {}
        if view not in res or name not in RESULT_FILES or name not in res[view]:
            raise HTTPException(404, "no such file")
        p: Path = runner.dir(jid) / "out" / view / name
        if not p.exists():
            raise HTTPException(410, "file expired")
        media = {"png": "image/png", "json": "application/json", "ora": "image/openraster"}[name.rsplit(".", 1)[1]]
        return FileResponse(p, media_type=media, filename=f"brushloom-{view}-{name}")

    return app


def app_from_env() -> FastAPI:
    """uvicorn --factory app.main:app_from_env"""
    return create_app(Settings.from_env())
