# 16 — A Jenkins pipeline for the FastAPI app, part 4 of 7: the webhook from GitHub to Jenkins

The first three parts followed what Jenkins does once a build has started. This part covers what **starts** it: a signed webhook from GitHub, checked by a small receiver that was written and run for real here ([section 8](#8-the-webhook-from-github-to-jenkins-and-the-signature-check)). GitHub itself cannot call this machine, so the delivery is a labelled documentation sample; everything from the signature check to the call that triggers Jenkins was run, with real signed, tampered, wrong, missing and repeated requests, against a stub and against a fake Jenkins web server (a stand-in, written for this doc).

**Common questions about this part, and where each one is answered:**

- How does GitHub prove that a webhook really came from GitHub? → [section 8](#8-the-webhook-from-github-to-jenkins-and-the-signature-check)
- What is an HMAC, and why compare it in constant time over the raw body? → [section 8](#8-the-webhook-from-github-to-jenkins-and-the-signature-check)
- What does the receiver do with a wrong, missing or repeated delivery? → [section 8](#8-the-webhook-from-github-to-jenkins-and-the-signature-check)
- How does the receiver start a Jenkins build, and what if Jenkins is down? → [section 8](#8-the-webhook-from-github-to-jenkins-and-the-signature-check)
- What does the build do with the commit id the webhook carries? → [section 8](#8-the-webhook-from-github-to-jenkins-and-the-signature-check)

---

## 8. The webhook from GitHub to Jenkins, and the signature check

### Simple version

When someone pushes code to GitHub, GitHub can **call a web address** you gave it: a webhook. The call carries a short JSON note about the push and a **signature**: a code computed from the note and a secret that only GitHub and you know. The receiver recomputes the code. If it matches, the note is genuine and unchanged. If not, the receiver refuses and nothing happens. Only a genuine push to the `main` branch makes the receiver tell Jenkins to start the build.

### Real-life example

A courier delivers a sealed envelope to the front desk. The desk knows a secret stamp pattern that only the sender uses and checks the stamp against the contents. A forged stamp or a changed letter inside means the envelope is refused at the door. A second copy of an envelope with the same tracking number is put aside, not acted on twice.

### Real-world use case

Without a signature anyone who learns the address of the receiver can send "a push happened" and start builds at will, or send a made-up commit id. With the signature check, the only requests that can start a build are the ones made by someone who holds the secret, and a captured request cannot be changed without breaking the signature.

### Technical deep dive: the sending side is a labelled sample, the receiver ran for real

**1. What GitHub sends (sample from https://docs.github.com/en/webhooks/webhook-events-and-payloads and https://docs.github.com/en/webhooks/using-webhooks/validating-webhook-deliveries, not run here).** GitHub cannot call this machine, so the **delivery itself** is documented, not run. The pages describe an HTTP `POST` with a JSON body and these headers: `X-GitHub-Event` (the event name, `push`, or `ping` when the webhook is created), `X-GitHub-Delivery` (a unique id per delivery; a redelivery keeps the same id), `X-Hub-Signature-256` (the word `sha256=` followed by the hex of an HMAC-SHA256 of the **body**, keyed with the webhook secret; sent only when a secret is set) and a `User-Agent` that starts with `GitHub-Hookshot/`. The pages also say: compare the signatures in constant time, never with `==`; compute them over the **raw bytes** received, not over a re-serialised JSON; use HTTPS; reply with a 2xx within **10 seconds**, because GitHub then gives up; payloads above 25 MB are not delivered.

**2. HMAC in one paragraph.** A **hash** (SHA-256) turns any text into a short fixed fingerprint. An **HMAC** mixes a secret key into that hash: without the key nobody can produce the right fingerprint for a given text, and changing one byte of the text changes the fingerprint completely. The receiver and GitHub both know the key, so the receiver computes the fingerprint of the bytes it received and compares it with the one in the header.

**3. The proof against GitHub's own test values (run for real).** The validating page publishes a secret, a payload and the signature that must result. The same code that the receiver uses was run on them:

```
import hmac, hashlib, receiver
secret = "It's a Secret to Everybody"
body = b"Hello, World!"
header = "sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17"
mine = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
print("computed here :", mine)
print("github's value:", header)
print("same          :", mine == header)
print("signature_ok(github's secret, body, header)        ->", receiver.signature_ok(secret, body, header))
print("signature_ok(github's secret, body + b' ', header) ->", receiver.signature_ok(secret, body + b" ", header))
```

**What each line does:** line 1 imports the standard library modules and the receiver itself. Lines 2 to 4 are GitHub's published test values (the secret is theirs, a public example). Line 5 computes the signature the way the page describes. Lines 6 to 8 print both values and whether they are equal. Lines 9 and 10 call the receiver's own check function with the right body and with one extra space added to the body.

```
$ python3 vector.py   (the script above; the test values GitHub publishes on its page "Validating webhook deliveries")
computed here : sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17
github's value: sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17
same          : True
signature_ok(github's secret, body, header)        -> True
signature_ok(github's secret, body + b' ', header) -> False
```

**How to read this output:** the value computed here is identical to the one on the page, so the receiver's recipe (HMAC-SHA256, hex, prefixed with `sha256=`) is the one GitHub uses. `signature_ok` accepted the real body and **rejected** the body with one added space: a one-byte change breaks the signature, which is the whole protection.

**4. The receiver, in full.** `webhook-receiver/receiver.py` is a small FastAPI app ([the Accounts API of doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) is the same framework). It is **not** part of the Accounts API; it is a separate service that sits between GitHub and Jenkins.

```
  1  """
  2  webhook receiver: sits between github and jenkins (doc 16 of the devops series)
  3  github posts a signed json body here; a good, new push to main starts one jenkins build
  4  run:  GITHUB_WEBHOOK_SECRET=... uvicorn receiver:app --port 21601
  5  """
  6  import hashlib
  7  import hmac
  8  import json
  9  import logging
 10  import os
 11  import threading
 12  import time
 13
 14  import httpx
 15  from fastapi import FastAPI, Request
 16  from fastapi.responses import JSONResponse
 17
 18  log = logging.getLogger("receiver")
 19  logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
 20  logging.getLogger("httpx").setLevel(logging.WARNING)    # httpx logs the full url at info level, and the url must not carry a secret
 21
 22  SECRET = os.environ.get("GITHUB_WEBHOOK_SECRET", "")
 23  if not SECRET:
 24      raise RuntimeError("GITHUB_WEBHOOK_SECRET is not set: refusing to start without a secret")
 25
 26  BRANCH_REF = os.environ.get("BUILD_REF", "refs/heads/main")
 27  MAX_BODY = 25 * 1024 * 1024          # github documents a 25 mb cap on a payload
 28  JENKINS_URL = os.environ.get("JENKINS_URL", "")          # empty means: stub mode
 29  JENKINS_JOB = os.environ.get("JENKINS_JOB", "accounts-api-pipeline")
 30  JENKINS_USER = os.environ.get("JENKINS_USER", "")
 31  JENKINS_API_TOKEN = os.environ.get("JENKINS_API_TOKEN", "")
 32  JENKINS_JOB_TOKEN = os.environ.get("JENKINS_JOB_TOKEN", "")
 33  STUB_LOG = os.environ.get("TRIGGER_STUB_LOG", "/tmp/receiver-trigger-stub.log")
 34  NULL_SHA = "0" * 40
 35
 36  app = FastAPI(title="accounts-api webhook receiver")
 37
 38
 39  class Deliveries:
 40      """remembers delivery ids already seen; thread safe; old entries expire"""
 41
 42      def __init__(self, ttl_seconds: int = 7 * 24 * 3600):
 43          self._seen: dict[str, float] = {}
 44          self._lock = threading.Lock()
 45          self._ttl = ttl_seconds
 46
 47      def first_time(self, delivery_id: str) -> bool:
 48          now = time.time()
 49          with self._lock:
 50              for k in [k for k, t in self._seen.items() if now - t > self._ttl]:
 51                  del self._seen[k]
 52              if delivery_id in self._seen:
 53                  return False
 54              self._seen[delivery_id] = now
 55              return True
 56
 57      def forget(self, delivery_id: str) -> None:
 58          with self._lock:
 59              self._seen.pop(delivery_id, None)
 60
 61
 62  deliveries = Deliveries()
 63
 64
 65  def signature_ok(secret: str, body: bytes, header: str | None) -> bool:
 66      """github sends sha256=<hex of hmac-sha256(secret, raw body)> in X-Hub-Signature-256"""
 67      if not header or not header.startswith("sha256="):
 68          return False
 69      expected = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
 70      return hmac.compare_digest(expected, header)      # constant time, never ==
 71
 72
 73  def trigger_build(sha: str, delivery_id: str) -> str:
 74      """starts the jenkins job; without JENKINS_URL it only writes a line to a log file (a stub)"""
 75      if not JENKINS_URL:
 76          with open(STUB_LOG, "a") as f:
 77              f.write(f"STUB would POST {JENKINS_JOB}/buildWithParameters PUSHED_SHA={sha} DELIVERY_ID={delivery_id}\n")
 78          return "stub"
 79      params = {"PUSHED_SHA": sha, "DELIVERY_ID": delivery_id}
 80      if JENKINS_JOB_TOKEN:
 81          params["token"] = JENKINS_JOB_TOKEN
 82      r = httpx.post(
 83          f"{JENKINS_URL}/job/{JENKINS_JOB}/buildWithParameters",
 84          data=params,                                  # in the body, not in the url: urls end up in logs
 85          auth=(JENKINS_USER, JENKINS_API_TOKEN),       # username + api token, no csrf crumb needed
 86          timeout=5,                                    # github gives up after 10 seconds, so jenkins gets half of that
 87      )
 88      r.raise_for_status()
 89      return f"jenkins {r.status_code}"
 90
 91
 92  @app.get("/healthz")
 93  def healthz():
 94      return {"status": "ok"}
 95
 96
 97  @app.post("/github-webhook")
 98  async def github_webhook(request: Request):
 99      if int(request.headers.get("content-length", "0") or 0) > MAX_BODY:
100          return JSONResponse({"error": "body too large"}, status_code=413)
101      body = await request.body()                       # the raw bytes, before any json parsing
102      if not signature_ok(SECRET, body, request.headers.get("x-hub-signature-256")):
103          log.warning("rejected: bad or missing signature (delivery %s)", request.headers.get("x-github-delivery"))
104          return JSONResponse({"error": "invalid signature"}, status_code=401)
105
106      event = request.headers.get("x-github-event", "")
107      delivery_id = request.headers.get("x-github-delivery", "")
108      if not delivery_id:
109          return JSONResponse({"error": "missing X-GitHub-Delivery"}, status_code=400)
110      if not deliveries.first_time(delivery_id):        # only after the signature is good, so strangers cannot fill the table
111          log.info("duplicate delivery %s ignored", delivery_id)
112          return {"status": "duplicate", "delivery": delivery_id}
113
114      if event == "ping":
115          return {"status": "pong", "delivery": delivery_id}
116      if event != "push":
117          return JSONResponse({"status": "ignored", "reason": f"event {event!r} is not used"}, status_code=202)
118
119      try:
120          payload = json.loads(body)
121          ref, sha = payload["ref"], payload["after"]
122      except (ValueError, KeyError):
123          deliveries.forget(delivery_id)
124          return JSONResponse({"error": "push payload without ref and after"}, status_code=400)
125      if ref != BRANCH_REF:
126          return JSONResponse({"status": "ignored", "reason": f"{ref} is not {BRANCH_REF}"}, status_code=202)
127      if payload.get("deleted") or sha == NULL_SHA:
128          return JSONResponse({"status": "ignored", "reason": "the branch was deleted"}, status_code=202)
129
130      try:
131          how = trigger_build(sha, delivery_id)
132      except Exception as exc:                          # jenkins down: forget the id so github's redelivery can retry
133          deliveries.forget(delivery_id)
134          log.error("could not trigger jenkins: %s", exc)
135          return JSONResponse({"error": "could not trigger the build"}, status_code=502)
136      log.info("build triggered (%s) for %s, delivery %s", how, sha[:7], delivery_id)
137      return JSONResponse({"status": "build triggered", "via": how, "sha": sha, "delivery": delivery_id}, status_code=202)
```

**What each part does:**

- Lines 1 to 5 are the docstring: what it is and the command that runs it. Lines 6 to 16 are the imports: the standard library for the HMAC (`hashlib`, `hmac`), `httpx` for the call to Jenkins, `FastAPI` for the web side.
- Lines 18 to 20 set up logging. Line 20 lowers the log level of `httpx`, because its info lines print the full URL and a URL can carry a secret (the lesson of [doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)).
- Lines 22 to 24 read the secret from the environment variable `GITHUB_WEBHOOK_SECRET` and **refuse to start** without it: a receiver with an empty secret would accept anything signed with the empty key.
- Lines 26 to 34 read the rest of the settings: which branch counts (`BUILD_REF`, default `refs/heads/main`), the body size cap, and the Jenkins address, job, user, API token and optional job token. An empty `JENKINS_URL` means **stub mode**.
- Lines 39 to 62 are `Deliveries`, a small memory of delivery ids already seen: `first_time` returns false for a repeat, `forget` lets a failed one be tried again, entries expire after 7 days, and a lock makes it safe when requests arrive at the same time. (Memory in one process: with several copies of the receiver, the ids would have to live in a shared store such as Redis.)
- Lines 65 to 70 are the check. It refuses a missing header or one that does not start with `sha256=`, computes the expected value from the secret and the raw body, and compares with `hmac.compare_digest`, which takes the same time whether the first byte or the last differs (so an attacker cannot learn the code byte by byte from response times).
- Lines 73 to 89 start the build. In stub mode (line 75) it only appends one line to a log file. Otherwise it posts to `{JENKINS_URL}/job/accounts-api-pipeline/buildWithParameters` with the two parameters `PUSHED_SHA` and `DELIVERY_ID` ([doc 14 section 5](14%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) explains this URL), the user and the API token as basic authentication, and a timeout of 5 seconds (half of GitHub's 10). `data=params` puts the parameters in the request **body**, not in the URL, because URLs end up in logs. `raise_for_status` turns any error answer into an exception.
- Lines 92 to 94 are a health endpoint for whatever monitors the receiver.
- Lines 97 to 137 are the web endpoint `POST /github-webhook`. Line 99 refuses a declared body over the cap. Line 101 reads the **raw bytes** before any JSON parsing. Lines 102 to 104 check the signature and answer 401 on failure, **before** anything else is looked at. Lines 106 to 108 read the event name and the delivery id (400 if the id is missing). Lines 110 to 112 answer 200 `duplicate` for an id seen before; this check comes **after** the signature check so strangers cannot fill the memory with ids. Lines 114 to 117: a `ping` is answered with `pong`, any other event except `push` is ignored with 202. Lines 119 to 124 parse the JSON and take `ref` and `after` (the pushed branch and the new commit id), with 400 for a body without them. Lines 125 to 128 ignore pushes to other branches and deleted branches. Lines 130 to 135 call Jenkins; if that fails, the delivery id is **forgotten** and the answer is 502, so that GitHub's redelivery can try again. Line 137 answers 202 with the commit id.

![What the receiver checks](../diagrams/doc16_receiver_flow.png)

**How to read this diagram:** the blue boxes on the left are the checks, top to bottom, in the order of the code; the right-hand boxes are where a request leaves. A failed signature (red, `401`) leaves at the first check. A repeated delivery leaves as `200 duplicate` (amber), a `ping` as `200 pong` (green), a push to another branch or a deleted branch as `202 ignored` (amber), and a failed call to Jenkins as `502` (red), with the id forgotten so a retry works. Only the arrow that goes straight down to the last green box, `202 build triggered`, starts a build, and it is the only one.

**5. The test payloads.** Four made-up JSON files stand in for what GitHub would send: `ping.json`, `push_main.json`, `push_feature.json` (branch `feature/x`) and `push_deleted.json`. The first push file in full (one line, shortened from a real payload, all values made up):

```
1  {"repository":{"full_name":"example/accounts-api","clone_url":"https://github.com/example/accounts-api.git"},"pusher":{"name":"ani-example"},"head_commit":{"id":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","message":"tests: put the repository root on the python path"},"ref":"refs/heads/main","before":"9ea027e000000000000000000000000000000000","after":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","deleted":false}
```

**What each part does:** `repository` and `pusher` name the repository and the person; `head_commit` is the new commit (id and message, the same as the git log of [section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)); `ref` is the branch that moved; `before` and `after` are the commit ids before and after the push; `deleted` says whether the push deleted the branch. The receiver reads only `ref`, `after` and `deleted`. The other three files are described after this one.

The `ping.json`, `push_feature.json` and `push_deleted.json` files have the same one-line shape and are shown here in full too:

```
1  {"zen":"Keep it logically awesome.","hook_id":1,"hook":{"type":"Repository","events":["push"]},"repository":{"full_name":"example/accounts-api","clone_url":"https://github.com/example/accounts-api.git"}}
```

```
1  {"repository":{"full_name":"example/accounts-api","clone_url":"https://github.com/example/accounts-api.git"},"pusher":{"name":"ani-example"},"head_commit":{"id":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","message":"tests: put the repository root on the python path"},"ref":"refs/heads/feature/x","before":"0000000000000000000000000000000000000000","after":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","deleted":false}
```

```
1  {"repository":{"full_name":"example/accounts-api","clone_url":"https://github.com/example/accounts-api.git"},"pusher":{"name":"ani-example"},"head_commit":{"id":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","message":"tests: put the repository root on the python path"},"ref":"refs/heads/main","before":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","after":"0000000000000000000000000000000000000000","deleted":true}
```

**What each part does:** `ping.json` has no `ref` at all: it carries a `zen` sentence, a `hook_id` and the `hook` description (a repository webhook for the `push` event), the shape of the note GitHub sends when a webhook is created. `push_feature.json` is the push file with `ref` set to `refs/heads/feature/x` and `before` all zeros (a new branch). `push_deleted.json` has `ref` main, `before` the commit id, `after` all zeros and `deleted` true: the branch was removed. All values are made up.

**6. The tool that sends signed requests.** `sign_and_send.py` signs a payload file with the secret and posts it, the way GitHub would, with options to damage the request on purpose:

```
 1  """
 2  sends one webhook to the receiver, signed like github signs it
 3  usage: sign_and_send.py URL PAYLOAD_FILE EVENT DELIVERY_ID [--secret S] [--tamper] [--no-signature] [--bad-secret]
 4  the default secret is the made up value whsec-not-real-test-only
 5  """
 6  import argparse, hashlib, hmac, sys, httpx
 7
 8  ap = argparse.ArgumentParser()
 9  ap.add_argument("url"); ap.add_argument("payload"); ap.add_argument("event"); ap.add_argument("delivery")
10  ap.add_argument("--secret", default="whsec-not-real-test-only")
11  ap.add_argument("--tamper", action="store_true", help="sign the real body, then send a changed body")
12  ap.add_argument("--no-signature", action="store_true")
13  ap.add_argument("--bad-secret", action="store_true", help="sign with another secret")
14  a = ap.parse_args()
15  body = open(a.payload, "rb").read()
16  secret = "another-test-value" if a.bad_secret else a.secret
17  headers = {"Content-Type": "application/json", "X-GitHub-Event": a.event, "X-GitHub-Delivery": a.delivery,
18             "User-Agent": "GitHub-Hookshot/example"}
19  if not a.no_signature:
20      headers["X-Hub-Signature-256"] = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
21  if a.tamper:
22      body = body.replace(b"main", b"evil", 1)
23  r = httpx.post(a.url, content=body, headers=headers)
24  print(r.status_code, r.text)
```

**What each line does:** lines 1 to 5 describe the use and the default secret, the made-up value `whsec-not-real-test-only`. Line 6 imports the libraries. Lines 8 to 14 define the arguments: URL, payload file, event, delivery id, and the flags `--tamper` (sign the real body, then change a word before sending), `--no-signature` and `--bad-secret` (sign with another made-up secret). Line 15 reads the payload as raw bytes. Line 16 picks the secret. Lines 17 and 18 set the headers GitHub sets. Lines 19 and 20 add the signature unless it is switched off. Lines 21 and 22 damage the body **after** signing, so the signature no longer fits. Line 23 sends and line 24 prints the status and the answer.

**7. The run against the receiver in stub mode (real).** `tools/webhook_demo.sh` starts the receiver (no Jenkins, so stub mode), sends nine requests and prints each answer, then the file the stub trigger wrote:

```
$ sign_and_send ping.json ping d-0001
200 {"status":"pong","delivery":"d-0001"}

$ sign_and_send push_main.json push d-0002
INFO build triggered (stub) for 1dcebe6, delivery d-0002
202 {"status":"build triggered","via":"stub","sha":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","delivery":"d-0002"}

$ sign_and_send push_main.json push d-0002
INFO duplicate delivery d-0002 ignored
200 {"status":"duplicate","delivery":"d-0002"}

$ sign_and_send push_main.json push d-0003 --tamper
WARNING rejected: bad or missing signature (delivery d-0003)
401 {"error":"invalid signature"}

$ sign_and_send push_main.json push d-0004 --bad-secret
WARNING rejected: bad or missing signature (delivery d-0004)
401 {"error":"invalid signature"}

$ sign_and_send push_main.json push d-0005 --no-signature
WARNING rejected: bad or missing signature (delivery d-0005)
401 {"error":"invalid signature"}

$ sign_and_send push_feature.json push d-0006
202 {"status":"ignored","reason":"refs/heads/feature/x is not refs/heads/main"}

$ sign_and_send push_deleted.json push d-0007
202 {"status":"ignored","reason":"the branch was deleted"}

$ sign_and_send push_main.json issues d-0008
202 {"status":"ignored","reason":"event 'issues' is not used"}

$ cat $TRIGGER_STUB_LOG   (what the stub trigger wrote)
STUB would POST accounts-api-pipeline/buildWithParameters PUSHED_SHA=1dcebe61f3180da9036803c351d8bbbe6c60fc77 DELIVERY_ID=d-0002
```

**How to read this output:** each block is one request, `$ sign_and_send <file> <event> <delivery id> [flag]`, then the receiver's log line (the `INFO` or `WARNING` lines) and the answer. In order: the `ping` gets `200 pong`. The first push to `main` gets `202 build triggered via stub`. The **same** delivery id again gets `200 duplicate` and starts nothing. A tampered body (`--tamper`), a signature made with another secret (`--bad-secret`) and a missing signature (`--no-signature`) all get `401 invalid signature` and the receiver logs `WARNING rejected`. A push to `feature/x` and a deleted branch get `202 ignored` with the reason, and an `issues` event is ignored too. The last block is the file the stub wrote: **exactly one line**, for delivery `d-0002`, so out of nine requests one build was requested. This is the proof the diagram claims.

**8. The tests of the receiver (real).** The same behaviours are fixed in code, eight pytest tests, so a later change cannot break them silently:

```
 1  import hashlib
 2  import hmac
 3  import json
 4  import os
 5
 6  os.environ["GITHUB_WEBHOOK_SECRET"] = "whsec-not-real-test-only"
 7  os.environ["TRIGGER_STUB_LOG"] = "/tmp/d16-pytest-trigger.log"
 8
 9  import pytest
10  from fastapi.testclient import TestClient
11
12  import receiver
13
14  SECRET = "whsec-not-real-test-only"
15  SHA = "1dcebe61f3180da9036803c351d8bbbe6c60fc77"
16
17
18  def post(client, payload: dict, event="push", delivery="t-1", secret=SECRET, sign=True):
19      body = json.dumps(payload, separators=(",", ":")).encode()
20      headers = {"X-GitHub-Event": event, "X-GitHub-Delivery": delivery, "Content-Type": "application/json"}
21      if sign:
22          headers["X-Hub-Signature-256"] = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
23      return client.post("/github-webhook", content=body, headers=headers)
24
25
26  @pytest.fixture
27  def client():
28      receiver.deliveries = receiver.Deliveries()
29      open(receiver.STUB_LOG, "w").close()
30      return TestClient(receiver.app)
31
32
33  def push(ref="refs/heads/main", after=SHA, deleted=False):
34      return {"ref": ref, "after": after, "deleted": deleted}
35
36
37  def test_signature_ok_matches_an_independent_hmac():
38      body = b'{"a":1}'
39      good = "sha256=" + hmac.new(b"k", body, hashlib.sha256).hexdigest()
40      assert receiver.signature_ok("k", body, good)
41      assert not receiver.signature_ok("k", body + b" ", good)
42      assert not receiver.signature_ok("other", body, good)
43      assert not receiver.signature_ok("k", body, None)
44      assert not receiver.signature_ok("k", body, good.replace("sha256=", "sha1="))
45
46
47  def test_ping_is_answered_and_starts_nothing(client):
48      r = post(client, {"zen": "x"}, event="ping")
49      assert r.status_code == 200 and r.json()["status"] == "pong"
50      assert open(receiver.STUB_LOG).read() == ""
51
52
53  def test_good_push_to_main_triggers_one_build(client):
54      r = post(client, push())
55      assert r.status_code == 202 and r.json()["status"] == "build triggered"
56      assert SHA in open(receiver.STUB_LOG).read()
57
58
59  def test_the_same_delivery_twice_triggers_once(client):
60      assert post(client, push(), delivery="t-2").status_code == 202
61      again = post(client, push(), delivery="t-2")
62      assert again.status_code == 200 and again.json()["status"] == "duplicate"
63      assert open(receiver.STUB_LOG).read().count("STUB") == 1
64
65
66  def test_wrong_secret_and_missing_signature_are_401(client):
67      assert post(client, push(), secret="another-test-value").status_code == 401
68      assert post(client, push(), sign=False).status_code == 401
69      assert open(receiver.STUB_LOG).read() == ""
70
71
72  def test_a_bad_signature_does_not_use_up_the_delivery_id(client):
73      assert post(client, push(), delivery="t-3", secret="another-test-value").status_code == 401
74      assert post(client, push(), delivery="t-3").status_code == 202
75
76
77  def test_other_branches_deleted_branches_and_other_events_are_ignored(client):
78      assert post(client, push(ref="refs/heads/feature/x"), delivery="a").status_code == 202
79      assert post(client, push(after="0" * 40, deleted=True), delivery="b").status_code == 202
80      assert post(client, push(), event="issues", delivery="c").status_code == 202
81      assert open(receiver.STUB_LOG).read() == ""
82
83
84  def test_a_failed_trigger_lets_github_redeliver(client, monkeypatch):
85      def boom(sha, delivery):
86          raise RuntimeError("jenkins is down")
87      monkeypatch.setattr(receiver, "trigger_build", boom)
88      assert post(client, push(), delivery="t-4").status_code == 502
89      monkeypatch.undo()
90      assert post(client, push(), delivery="t-4").status_code == 202
```

**What each part does:**

- Lines 1 to 7 import the tools and set two environment variables **before** the receiver is imported (it reads them when it loads): a made-up test secret and a log file for the stub.
- Lines 9 to 15 import `pytest`, FastAPI's `TestClient` and the receiver, and define the secret and the commit id.
- Lines 18 to 23 are the helper `post`: it builds the body, signs it like GitHub does (unless `sign=False`) and posts it.
- Lines 26 to 30 are a fixture that gives every test a fresh delivery memory, an empty stub log and a client. Lines 33 to 34 build a push payload.
- Lines 37 to 44: the check function against an independent HMAC (wrong secret, changed body, missing header and the old `sha1=` prefix all fail).
- Lines 47 to 50: a `ping` is answered and starts nothing. Lines 53 to 56: a good push starts one build. Lines 59 to 63: the same delivery twice starts one build.
- Lines 66 to 69: a wrong secret and a missing signature are 401 and start nothing. Lines 72 to 74: a **bad signature does not use up the delivery id** (the real delivery with the same id is accepted afterwards).
- Lines 77 to 81: other branches, deleted branches and other events are ignored. Lines 84 to 90: when the trigger call fails, the answer is 502 and the retry with the same id is accepted.

```
$ python -m pytest -q test_receiver.py
........                                                                 [100%]
8 passed in 0.28s
```

**How to read this output:** `python -m pytest -q test_receiver.py` ran the eight tests quietly: eight dots and `8 passed in 0.28s`.

**9. The real trigger call, against a fake Jenkins.** Stub mode proves the checks. To prove the **call**, the receiver was started with a Jenkins address, a user, an API token and a job token (all made up) and pointed at `fake_jenkins.py`, a 20-line stand-in written for this doc: it only accepts `POST /job/<name>/buildWithParameters` with basic authentication, prints what it received, and answers `201` with a `Location` header, as [doc 14 section 5](14%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) documents for a queued build.

```
 1  """
 2  STAND-IN, NOT JENKINS: a 20 line http server that accepts POST /job/<name>/buildWithParameters,
 3  checks that basic auth is present, prints what it received, and answers 201 like jenkins does for a queued build
 4  run: python3 fake_jenkins.py PORT
 5  """
 6  import base64, sys
 7  from http.server import BaseHTTPRequestHandler, HTTPServer
 8  from urllib.parse import urlparse, parse_qs
 9
10
11  class H(BaseHTTPRequestHandler):
12      def do_POST(self):
13          u = urlparse(self.path)
14          auth = self.headers.get("Authorization", "")
15          user = base64.b64decode(auth[6:]).decode().split(":")[0] if auth.startswith("Basic ") else None
16          n = int(self.headers.get("Content-Length", "0") or 0)
17          form = parse_qs(self.rfile.read(n).decode()) if n else {}
18          print(f"fake jenkins got POST {u.path} user={user} query={parse_qs(u.query)} form={form}", flush=True)
19          self.send_response(201 if user else 403)
20          self.send_header("Location", "http://fake-jenkins/queue/item/1/")
21          self.end_headers()
22
23      def log_message(self, *a):
24          pass
25
26
27  HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
```

**What each line does:** lines 1 to 5 say plainly that it is a **stand-in, not Jenkins**. Lines 6 to 8 import the standard library only. Line 11 starts the request handler class. Lines 14 and 15 read the `Authorization` header and take the user name out of the basic authentication; lines 16 and 17 read the form body; line 18 prints one line with what arrived; line 19 answers `201` if a user was given or `403` if not; line 20 adds a `Location` header (the address of a queue item, as Jenkins does) and line 21 ends the headers. Lines 23 and 24 silence the default access log. Line 27 serves on the port given, on the loopback address only.

The two scripts `tools/webhook_demo.sh` and `tools/webhook_demo_jenkins.sh` (shown in [section 11](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_6.md#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)) start the receiver and the fake, and send the requests. The output of the second one:

```
--- jenkins is down: the receiver cannot trigger
$ sign_and_send push_main.json push d-1001
ERROR could not trigger jenkins: [Errno 111] Connection refused
502 {"error":"could not trigger the build"}

--- jenkins (fake) is up; github redelivers the same delivery id
$ sign_and_send push_main.json push d-1001
fake jenkins got POST /job/accounts-api-pipeline/buildWithParameters user=ci-bot query={} form={'PUSHED_SHA': ['1dcebe61f3180da9036803c351d8bbbe6c60fc77'], 'DELIVERY_ID': ['d-1001'], 'token': ['made-up-job-token']}
INFO build triggered (jenkins 201) for 1dcebe6, delivery d-1001
202 {"status":"build triggered","via":"jenkins 201","sha":"1dcebe61f3180da9036803c351d8bbbe6c60fc77","delivery":"d-1001"}

--- the same delivery once more
$ sign_and_send push_main.json push d-1001
INFO duplicate delivery d-1001 ignored
200 {"status":"duplicate","delivery":"d-1001"}
```

**How to read this output:** three steps. **Jenkins is down:** the push is valid, but the call to Jenkins is refused (`Connection refused`), so the receiver logs `ERROR`, answers `502`, and forgets the delivery id. **Jenkins is up (the fake) and GitHub redelivers the same id:** the fake prints what it received, `POST /job/accounts-api-pipeline/buildWithParameters user=ci-bot`, with the commit id and delivery id in the form body (and the made-up job token); the receiver answers `202 build triggered via jenkins 201`. The id was accepted this time precisely because it was forgotten after the failure. **The same delivery once more:** `200 duplicate`, no second build. This is the retry behaviour the 502 exists for.

**10. Where the receiver would run, and the GitHub side (labelled sample, not run here).** On a real setup the receiver runs somewhere GitHub can reach through HTTPS (a small container behind the company's reverse proxy), with `GITHUB_WEBHOOK_SECRET` and `JENKINS_API_TOKEN` taken from a secret store, never written in a file of the repository. In the GitHub repository settings, a webhook is created with the receiver's address, the content type `application/json`, the same secret and the `push` event; GitHub then sends a `ping` at once, which the receiver answers with `pong`. None of this could be run here: no GitHub, no public address. The `JENKINS_API_TOKEN` is a Jenkins **API token** of a technical user (made in the user's page, as [doc 14 section 8](14%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) explains); inside Jenkins the same kind of value would be stored as the secret-text credential `api-token` ([doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)), and the job's own checkout uses the credential `git-https` (a user name and token for `https://github.com/example/accounts-api.git`) in the job's source setting.

**11. Why a webhook and not polling.** Polling asks GitHub every few minutes "anything new?" and builds late, and many pushes coalesce into one build; a webhook is a message **when** something happens. [doc 14 section 6](14%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured) measured both on this machine (about 27 ms for the hook against 1.6 to 3.5 s for polling) and [doc 14 section 5](14%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) compares the four ways to start a job.

**12. What the build does with `PUSHED_SHA`.** The receiver passes the commit id as the parameter `PUSHED_SHA` and the delivery id as `DELIVERY_ID` ([section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line), lines 14 and 15 of the Jenkinsfile). They are **recorded** in the build (they show on the build page and can be printed), but `checkout scm` fetches the head of the branch, not the pushed commit. If two pushes arrive close together the build may therefore build a newer commit than the one named; the image tag always uses the commit actually checked out (`git rev-parse` in [section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install)), so the tag stays true. A stricter pipeline could compare the two and stop, or check out `PUSHED_SHA` by name; this one does not, and the doc says so rather than pretend.

### Connecting back

The simple version said GitHub calls an address with a note and a signature, and the receiver lets a build start only if the signature fits. The vector test shows that recipe matches GitHub's own example; the nine requests show one build out of nine; the eight tests keep that fixed; and the fake Jenkins shows the call itself, and what happens when Jenkins is down. The envelope example fits: a forged stamp is refused at the desk, a changed letter breaks the stamp, and a second envelope with the same tracking number is put aside.
