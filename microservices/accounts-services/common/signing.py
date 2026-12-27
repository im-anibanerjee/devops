# the same two functions as webhook_signing.py of the fastapi series
# a service signs what it sends, the receiver checks it with the secret both share
import hashlib
import hmac
import time


class InvalidSignature(Exception):
    pass


def sign(secret: str, timestamp: str, body: bytes) -> str:
    message = timestamp.encode() + b"." + body
    return "sha256=" + hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()


def verify(secret: str, timestamp, body: bytes, signature, tolerance_seconds: int = 300) -> None:
    if not timestamp or not signature:
        raise InvalidSignature("missing signature headers")
    try:
        sent_at = int(timestamp)
    except ValueError:
        raise InvalidSignature("timestamp is not a number")
    if abs(time.time() - sent_at) > tolerance_seconds:
        raise InvalidSignature("timestamp is outside the allowed window")
    if not hmac.compare_digest(sign(secret, timestamp, body), signature):
        raise InvalidSignature("signature does not match")
