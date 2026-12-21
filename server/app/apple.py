"""Apple checks: Sign in with Apple identity tokens and StoreKit 2 signed
transactions (JWS with an x5c chain up to Apple Root CA - G3)."""

from __future__ import annotations

import base64
import json
from datetime import datetime, timezone

import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature

APPLE_ISSUER = "https://appleid.apple.com"
APPLE_KEYS = "https://appleid.apple.com/auth/keys"
OID_APPSTORE_LEAF = "1.2.840.113635.100.6.11.1"
OID_WWDR_INTERMEDIATE = "1.2.840.113635.100.6.2.1"


class AppleError(Exception):
    pass


class SignInWithApple:
    def __init__(self, bundle_id: str, keys_url: str = APPLE_KEYS):
        self.bundle_id = bundle_id
        self._jwks = jwt.PyJWKClient(keys_url, cache_keys=True, lifespan=3600)

    def subject(self, identity_token: str) -> str:
        try:
            key = self._jwks.get_signing_key_from_jwt(identity_token).key
            claims = jwt.decode(identity_token, key, algorithms=["RS256"], audience=self.bundle_id,
                                issuer=APPLE_ISSUER)
        except Exception as e:  # noqa: BLE001 - any failure is "not signed in"
            raise AppleError(f"identity token rejected: {e}") from None
        sub = claims.get("sub")
        if not sub:
            raise AppleError("identity token has no subject")
        return sub


def _b64url(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def verify_signed_transaction(jws: str, root_sha256: str, check_oids: bool = True,
                              now: datetime | None = None) -> dict:
    """The decoded payload of a StoreKit 2 JWS transaction, after checking the
    certificate chain (pinned root) and the ES256 signature."""
    try:
        h64, p64, s64 = jws.split(".")
        header = json.loads(_b64url(h64))
    except Exception:
        raise AppleError("not a JWS") from None
    if header.get("alg") != "ES256":
        raise AppleError("unexpected algorithm")
    chain = header.get("x5c") or []
    if len(chain) != 3:
        raise AppleError("expected 3 certificates")
    try:
        certs = [x509.load_der_x509_certificate(base64.b64decode(c)) for c in chain]
    except Exception:
        raise AppleError("bad certificate") from None
    if certs[2].fingerprint(hashes.SHA256()).hex() != root_sha256.lower():
        raise AppleError("untrusted root")
    now = now or datetime.now(timezone.utc)
    try:
        for child, parent in ((certs[0], certs[1]), (certs[1], certs[2])):
            child.verify_directly_issued_by(parent)
    except Exception:
        raise AppleError("broken certificate chain") from None
    for c in certs:
        if not (c.not_valid_before_utc <= now <= c.not_valid_after_utc):
            raise AppleError("certificate expired")
    if check_oids:
        def has(c, oid):
            return any(e.oid.dotted_string == oid for e in c.extensions)
        if not has(certs[0], OID_APPSTORE_LEAF) or not has(certs[1], OID_WWDR_INTERMEDIATE):
            raise AppleError("not an App Store certificate")
    sig = _b64url(s64)
    if len(sig) != 64:
        raise AppleError("bad signature")
    der = encode_dss_signature(int.from_bytes(sig[:32], "big"), int.from_bytes(sig[32:], "big"))
    try:
        certs[0].public_key().verify(der, f"{h64}.{p64}".encode(), ec.ECDSA(hashes.SHA256()))
    except Exception:
        raise AppleError("signature does not verify") from None
    return json.loads(_b64url(p64))
