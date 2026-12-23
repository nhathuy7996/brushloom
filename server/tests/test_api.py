import base64
import io
import json
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
from cryptography.x509.oid import NameOID
from fastapi.testclient import TestClient
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app.apple import AppleError, verify_signed_transaction  # noqa: E402
from app.config import Settings  # noqa: E402
from app.main import create_app  # noqa: E402

FAKE_PIPELINE = '''
import json, sys, pathlib
args = sys.argv[1:]
out = pathlib.Path(args[args.index("--dir") + 1])
views = args[args.index("--views") + 1].split(",")
made = []
for v in views:
    d = out / v
    d.mkdir(parents=True, exist_ok=True)
    for f in ("preview.png", "result.ora", "rig.json"):
        (d / f).write_bytes(b"x")
    made.append(v)
(out / "summary.json").write_text(json.dumps({"views": made, "failed": [], "usd": 0.07 * len(made)}))
'''


# ------------------------------------------------------------ certificates

def _cert(subject, issuer_name, pub, signer, ca: bool, days=365):
    now = datetime.now(timezone.utc)
    b = (x509.CertificateBuilder().subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, subject)]))
         .issuer_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, issuer_name)]))
         .public_key(pub).serial_number(x509.random_serial_number())
         .not_valid_before(now - timedelta(days=1)).not_valid_after(now + timedelta(days=days))
         .add_extension(x509.BasicConstraints(ca=ca, path_length=None), critical=True))
    return b.sign(signer, hashes.SHA256())


@pytest.fixture(scope="module")
def chain():
    rk, ik, lk = (ec.generate_private_key(ec.SECP256R1()) for _ in range(3))
    root = _cert("Test Root", "Test Root", rk.public_key(), rk, True)
    inter = _cert("Test WWDR", "Test Root", ik.public_key(), rk, True)
    leaf = _cert("Test Leaf", "Test WWDR", lk.public_key(), ik, False)
    return {"key": lk, "certs": [leaf, inter, root], "root_sha": root.fingerprint(hashes.SHA256()).hex()}


def b64u(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def sign_tx(chain, payload: dict, key=None) -> str:
    header = {"alg": "ES256", "x5c": [base64.b64encode(c.public_bytes(serialization.Encoding.DER)).decode()
                                      for c in chain["certs"]]}
    h, p = b64u(json.dumps(header).encode()), b64u(json.dumps(payload).encode())
    der = (key or chain["key"]).sign(f"{h}.{p}".encode(), ec.ECDSA(hashes.SHA256()))
    r, s = decode_dss_signature(der)
    return f"{h}.{p}.{b64u(r.to_bytes(32, 'big') + s.to_bytes(32, 'big'))}"


# ------------------------------------------------------------ app

@pytest.fixture
def env(tmp_path, chain):
    pipe = tmp_path / "fake_rig.py"
    pipe.write_text(FAKE_PIPELINE)
    s = Settings(data=tmp_path / "data", pipeline=str(pipe), dev_auth=True, moderation=True,
                 apple_root_sha256=chain["root_sha"], check_apple_oids=False, workers=1)
    flagged = {"on": False}

    from app.jobs import Runner

    def factory(db, st):
        return Runner(db, st, moderate_fn=lambda png: flagged["on"])

    app = create_app(s, apple=object(), runner_factory=factory)
    with TestClient(app) as c:
        yield c, s, flagged


def login(c, sub="alice"):
    r = c.post("/v1/auth/apple", json={"identityToken": f"dev:{sub}"})
    assert r.status_code == 200, r.text
    return r.json()["token"], r.json()["user"]


def png(size=(300, 400)) -> bytes:
    b = io.BytesIO()
    Image.new("RGB", size, (200, 100, 50)).save(b, "PNG")
    return b.getvalue()


def wait_job(c, h, jid):
    for _ in range(200):
        j = c.get(f"/v1/jobs/{jid}", headers=h).json()["job"]
        if j["status"] in ("done", "failed"):
            return j
        time.sleep(0.05)
    raise AssertionError("job did not finish")


def test_signup_gives_free_credits_once(env):
    c, s, _ = env
    tok, user = login(c)
    assert user["credits"] == s.free_credits
    tok2, user2 = login(c)
    assert user2["id"] == user["id"] and user2["credits"] == s.free_credits
    assert c.get("/v1/me").status_code == 401
    assert c.get("/v1/me", headers={"Authorization": f"Bearer {tok2}"}).json()["user"]["credits"] == s.free_credits


def test_job_charges_runs_and_serves_files(env):
    c, s, _ = env
    tok, _ = login(c)
    h = {"Authorization": f"Bearer {tok}"}
    r = c.post("/v1/jobs", headers=h, files={"image": ("a.png", png(), "image/png")}, data={"views": "side,front"})
    assert r.status_code == 200, r.text
    assert r.json()["user"]["credits"] == s.free_credits - s.job_cost
    j = wait_job(c, h, r.json()["job"]["id"])
    assert j["status"] == "done"
    assert set(j["files"]) == {"side", "front"}
    url = j["files"]["side"]["result.ora"]
    assert c.get(url, headers=h).status_code == 200
    # someone else cannot read it
    tok_b, _ = login(c, "bob")
    assert c.get(url, headers={"Authorization": f"Bearer {tok_b}"}).status_code == 404


def test_moderation_refunds(env):
    c, s, flagged = env
    flagged["on"] = True
    tok, _ = login(c)
    h = {"Authorization": f"Bearer {tok}"}
    r = c.post("/v1/jobs", headers=h, files={"image": ("a.png", png(), "image/png")})
    j = wait_job(c, h, r.json()["job"]["id"])
    assert j["status"] == "failed" and j["error"] == "moderation"
    assert c.get("/v1/me", headers=h).json()["user"]["credits"] == s.free_credits


def test_out_of_credits_and_bad_images(env):
    c, s, _ = env
    tok, _ = login(c)
    h = {"Authorization": f"Bearer {tok}"}
    assert c.post("/v1/jobs", headers=h, files={"image": ("a.txt", b"hello", "text/plain")}).status_code == 400
    assert c.post("/v1/jobs", headers=h, files={"image": ("a.png", png((50, 50)), "image/png")}).status_code == 400
    for _ in range(s.free_credits):
        r = c.post("/v1/jobs", headers=h, files={"image": ("a.png", png(), "image/png")})
        wait_job(c, h, r.json()["job"]["id"])
    r = c.post("/v1/jobs", headers=h, files={"image": ("a.png", png(), "image/png")})
    assert r.status_code == 402


def test_purchase_adds_credits_once(env, chain):
    c, s, _ = env
    tok, user = login(c)
    h = {"Authorization": f"Bearer {tok}"}
    pid, n = next(iter(s.products.items()))
    tx = sign_tx(chain, {"bundleId": s.bundle_id, "productId": pid, "transactionId": "1001",
                         "environment": "Sandbox", "type": "Consumable", "appAccountToken": user["appAccountToken"]})
    r = c.post("/v1/purchases", headers=h, json={"signedTransaction": tx})
    assert r.status_code == 200, r.text
    assert r.json()["added"] == n and r.json()["user"]["credits"] == s.free_credits + n
    # replay: nothing added
    r = c.post("/v1/purchases", headers=h, json={"signedTransaction": tx})
    assert r.json()["added"] == 0 and r.json()["user"]["credits"] == s.free_credits + n
    # another account cannot redeem it
    tok_b, _ = login(c, "bob")
    r = c.post("/v1/purchases", headers={"Authorization": f"Bearer {tok_b}"}, json={"signedTransaction": tx})
    assert r.status_code == 409


def test_purchase_rejections(env, chain):
    c, s, _ = env
    tok, user = login(c)
    h = {"Authorization": f"Bearer {tok}"}
    pid = next(iter(s.products))
    base = {"bundleId": s.bundle_id, "productId": pid, "transactionId": "2002", "environment": "Production"}

    def post(tx):
        return c.post("/v1/purchases", headers=h, json={"signedTransaction": tx}).status_code

    assert post(sign_tx(chain, {**base, "bundleId": "other.app"})) == 400
    assert post(sign_tx(chain, {**base, "productId": "nope"})) == 400
    assert post(sign_tx(chain, {**base, "revocationDate": 1})) == 400
    assert post(sign_tx(chain, base, key=ec.generate_private_key(ec.SECP256R1()))) == 400  # forged signature
    assert post("garbage") == 400
    assert c.get("/v1/me", headers=h).json()["user"]["credits"] == s.free_credits


def test_untrusted_root(chain):
    tx = sign_tx(chain, {"x": 1})
    with pytest.raises(AppleError):
        verify_signed_transaction(tx, "00" * 32, check_oids=False)
    assert verify_signed_transaction(tx, chain["root_sha"], check_oids=False) == {"x": 1}
    with pytest.raises(AppleError):  # real Apple OIDs are required by default
        verify_signed_transaction(tx, chain["root_sha"])


def test_delete_account_no_second_free_credits(env):
    c, s, _ = env
    tok, _ = login(c)
    assert c.delete("/v1/me", headers={"Authorization": f"Bearer {tok}"}).status_code == 200
    assert c.get("/v1/me", headers={"Authorization": f"Bearer {tok}"}).status_code == 401
    _, user = login(c)
    assert user["credits"] == 0


def test_public_pages(env):
    client = env[0]
    for path, needle in (("/privacy", "Privacy Policy"), ("/support", "Support"), ("/", "Support")):
        r = client.get(path)
        assert r.status_code == 200 and "text/html" in r.headers["content-type"]
        assert needle in r.text
