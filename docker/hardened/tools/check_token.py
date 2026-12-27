"""
check_token.py: prove which signing key a running Accounts API really uses.

usage: python3 check_token.py BASE_URL KEY_TO_TEST
steps: log in as a user (made-up name and password), then try to verify the token with the key given
the app signs its login tokens with SECRET_KEY, so only the right key verifies the token
"""
import json
import sys
import time
import urllib.parse
import urllib.request

import jwt

base, key = sys.argv[1], sys.argv[2]
user = f"check{int(time.time())}"


def post(path, body, form=False):
    data = urllib.parse.urlencode(body).encode() if form else json.dumps(body).encode()
    ctype = "application/x-www-form-urlencoded" if form else "application/json"
    request = urllib.request.Request(base + path, data=data, headers={"Content-Type": ctype})
    return json.loads(urllib.request.urlopen(request, timeout=10).read())


post("/register", {"username": user, "password": "pw-not-real-123"})
token = post("/token", {"username": user, "password": "pw-not-real-123"}, form=True)["access_token"]
try:
    claims = jwt.decode(token, key, algorithms=["HS256"])
    print("token verified with the key you gave: sub =", claims["sub"])
except jwt.InvalidSignatureError:
    print("token does NOT verify with the key you gave")
