"""
smoke_test.py: a short real conversation with the Accounts API, using only the standard library.

usage: python3 smoke_test.py BASE_URL API_KEY
steps: register a user, log in, create two accounts, move money, read an account back
the user name and the password are made up, and a new user name is used on every run
"""
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

base, api_key = sys.argv[1], sys.argv[2]
user = f"smoke{int(time.time())}"


def call(method, path, body=None, headers=None, form=False):
    data = None
    headers = dict(headers or {})
    if body is not None:
        data = urllib.parse.urlencode(body).encode() if form else json.dumps(body).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
    request = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return response.status, json.loads(response.read() or b"null")
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or b"null")


status, body = call("POST", "/register", {"username": user, "password": "pw-not-real-123"})
print("register    ", status, body)
status, body = call("POST", "/token", {"username": user, "password": "pw-not-real-123"}, form=True)
print("login       ", status, "token received:", "access_token" in body)
auth = {"Authorization": "Bearer " + body["access_token"]}
status, first = call("POST", "/accounts", {"holder": "Asha", "balance": 100}, auth)
print("account 1   ", status, first)
status, second = call("POST", "/accounts", {"holder": "Ravi", "balance": 20}, auth)
print("account 2   ", status, second)
status, body = call("POST", "/transfers", {"from_account_id": first["id"], "to_account_id": second["id"], "amount": 25},
                    {"X-API-Key": api_key})
print("transfer    ", status, body)
status, body = call("GET", f"/accounts/{second['id']}")
print("read back   ", status, body)
