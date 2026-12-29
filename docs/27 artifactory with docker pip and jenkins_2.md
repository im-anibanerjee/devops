# 27 — Artifactory with Docker, pip and Jenkins, part 2 of 4: what the Docker client really sends (a registry stand-in), and pip and twine through a PyPI repository

Part 1 ([part 1](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md)) used the Docker commands against a registry and said what they look like against Artifactory. This part opens the box. [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) shows the **registry stand-in** in full (199 lines of Python) and the log of requests it received while the real Docker client logged in, pushed, pulled and was refused: that is the conversation Artifactory has with Docker, because Artifactory implements the same registry API. [section 4](#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) does the same for Python packages: `pip` reading from one address with a login, and `twine` publishing a package, both real, against `pypiserver` with a password file.

**Common questions about this part, and where each one is answered:**

- What does `docker push` actually send over the network, step by step? → [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)
- Why does the second push move nothing? → [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)
- What is the 401 and the token that appear before every push? → [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)
- What does it look like when a user without push rights tries to push? → [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)
- What is inside an image as the registry sees it (index, manifest, layers)? → [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)
- How do I point pip at Artifactory, and where do I put the login? → [section 4](#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)
- How do I publish a package, and what happens if I publish the same version twice? → [section 4](#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)
- Why must I not use `--extra-index-url`? → [section 4](#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)

---

## 3. What the Docker client really sends: a stand-in registry, run for real

### Simple version

`docker push` is not magic. It is a short conversation of web requests: "who are you?", "here is my password, give me a pass", "do you already have this layer?", "no, here it is", "and here is the list of layers: call it `44-1dcebe6`". Writing the other side of the conversation in 199 lines of Python makes the steps visible, and the log shows each one.

### Real-life example

A bank counter. You walk in and ask for the counter (request 1: refused, go to the desk). At the desk you show your ID and receive a numbered ticket (the token). You go back with the ticket, hand over documents one by one and the clerk says "we have this one already" or "give it to me" (the layers). Last, you hand over the cover sheet that lists all documents (the manifest), and only then does the case exist.

### Real-world use case

When a push to a real Artifactory fails with `unauthorized`, `denied` or `blob unknown`, the person who knows the conversation can say **which step** failed. And the proxy people at a company ask: "which URLs does Docker need through the firewall?". The answer is this list: `/v2/`, the token URL, `/blobs/` and `/manifests/`.

### Technical deep dive

**1. The stand-in registry, in full.** `mini_registry.py` implements enough of the Docker Registry HTTP API (version 2) for login, push and pull. It keeps data in a folder, hands out tokens, and prints one log line per request. **It is not Artifactory**: it has no repositories of its own (every path is accepted), no database, no TLS, no cleanup, and two hard-coded users. It exists to show the conversation. The file, numbered:

```
  1  """stand-in for a docker registry (registry v2 http api), enough for docker login, push and pull.
  2  not artifactory: it only shows what the docker client sends and expects."""
  3  import base64, hashlib, json, os, re, secrets, sys, uuid
  4  from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
  5  from urllib.parse import urlparse, parse_qs
  6
  7  PORT, DATA = int(sys.argv[1]), sys.argv[2]
  8  HOST = f"127.0.0.1:{PORT}"
  9  USERS = {"deployer": ("made-up-pw-5", {"pull", "push"}), "reader": ("made-up-pw-6", {"pull"})}
 10  TOKENS = {}                       # token -> (user, allowed actions)
 11  UPLOADS = {}                      # upload id -> temp file path
 12  for d in ("blobs", "uploads", "manifests"):
 13      os.makedirs(os.path.join(DATA, d), exist_ok=True)
 14
 15
 16  def blob_path(digest):
 17      h = digest.split(":", 1)[1]
 18      return os.path.join(DATA, "blobs", h[:2], h)
 19
 20
 21  class H(BaseHTTPRequestHandler):
 22      protocol_version = "HTTP/1.1"
 23
 24      def send(self, code, body=b"", headers=None):
 25          self.send_response(code)
 26          self.send_header("Docker-Distribution-Api-Version", "registry/2.0")
 27          for k, v in (headers or {}).items():
 28              self.send_header(k, v)
 29          self.send_header("Content-Length", str(len(body)))
 30          self.end_headers()
 31          if self.command != "HEAD" and body:
 32              self.wfile.write(body)
 33          self.logline = code
 34
 35      def err(self, code, ecode, msg):
 36          self.send(code, json.dumps({"errors": [{"code": ecode, "message": msg}]}).encode(),
 37                    {"Content-Type": "application/json"})
 38
 39      def unauthorized(self, scope="", error=""):
 40          h = f'Bearer realm="http://{HOST}/v2/token",service="{HOST}"'
 41          if scope:
 42              h += f',scope="{scope}"'
 43          if error:
 44              h += f',error="{error}"'
 45          body = json.dumps({"errors": [{"code": "UNAUTHORIZED", "message": "authentication required"}]}).encode()
 46          self.send(401, body, {"WWW-Authenticate": h, "Content-Type": "application/json"})
 47
 48      def token_of(self):
 49          a = self.headers.get("Authorization", "")
 50          return TOKENS.get(a[7:]) if a.startswith("Bearer ") else None
 51
 52      def need(self, action, name):
 53          tok = self.token_of()
 54          if tok and action in tok[1]:
 55              return True
 56          # a valid token without the right action is the "insufficient_scope" case of the token spec
 57          self.unauthorized(f"repository:{name}:{action}", "insufficient_scope" if tok else "")
 58          return False
 59
 60      def body(self):
 61          return self._data
 62
 63      def route(self):
 64          # read the request body first: a reply sent before the body is read would leave the bytes on the connection
 65          n = int(self.headers.get("Content-Length", 0))
 66          self._data = self.rfile.read(n) if n else b""
 67          u = urlparse(self.path)
 68          p, q = u.path, parse_qs(u.query)
 69          if p == "/v2/":
 70              return self.root()
 71          if p == "/v2/token":
 72              return self.token(q)
 73          m = re.match(r"^/v2/(.+)/blobs/uploads/([0-9a-f-]*)$", p)
 74          if m:
 75              return self.upload(m.group(1), m.group(2), q)
 76          m = re.match(r"^/v2/(.+)/blobs/(sha256:[0-9a-f]{64})$", p)
 77          if m:
 78              return self.blob(m.group(1), m.group(2))
 79          m = re.match(r"^/v2/(.+)/manifests/(.+)$", p)
 80          if m:
 81              return self.manifest(m.group(1), m.group(2))
 82          m = re.match(r"^/v2/(.+)/tags/list$", p)
 83          if m:
 84              d = os.path.join(DATA, "manifests", m.group(1))
 85              tags = sorted(t for t in os.listdir(d) if not t.startswith("sha256:") and not t.endswith(".type")) if os.path.isdir(d) else []
 86              return self.send(200, json.dumps({"name": m.group(1), "tags": tags}).encode(), {"Content-Type": "application/json"})
 87          self.err(404, "NAME_UNKNOWN", "not found")
 88
 89      do_GET = do_HEAD = do_POST = do_PUT = do_PATCH = lambda self: self.route()
 90
 91      def root(self):
 92          if self.token_of():
 93              self.send(200, b"{}", {"Content-Type": "application/json"})
 94          else:
 95              self.unauthorized()
 96
 97      def token(self, q):
 98          # docker may ask in two ways: GET with basic auth, or POST with a form (oauth2 password grant)
 99          user = None
100          if self.command == "POST":
101              form = parse_qs(self.body().decode())
102              n, pw = form.get("username", [""])[0], form.get("password", [""])[0]
103          else:
104              a = self.headers.get("Authorization", "")
105              n, _, pw = base64.b64decode(a[6:]).decode().partition(":") if a.startswith("Basic ") else ("", "", "")
106          if n in USERS and USERS[n][0] == pw:
107              user = n
108          if not user:
109              return self.err(401, "UNAUTHORIZED", "bad username or password")
110          t = secrets.token_hex(16)
111          TOKENS[t] = (user, set(USERS[user][1]))
112          self.send(200, json.dumps({"token": t, "access_token": t, "expires_in": 3600}).encode(),
113                    {"Content-Type": "application/json"})
114
115      def blob(self, name, digest):
116          if not self.need("pull", name):
117              return
118          p = blob_path(digest)
119          if not os.path.exists(p):
120              return self.err(404, "BLOB_UNKNOWN", "blob unknown")
121          data = open(p, "rb").read()
122          self.send(200, data, {"Content-Type": "application/octet-stream", "Docker-Content-Digest": digest})
123
124      def upload(self, name, uid, q):
125          if not self.need("push", name):
126              return
127          if self.command == "POST":
128              mount = q.get("mount", [None])[0]
129              if mount and os.path.exists(blob_path(mount)):
130                  return self.send(201, b"", {"Location": f"/v2/{name}/blobs/{mount}", "Docker-Content-Digest": mount})
131              uid = str(uuid.uuid4())
132              UPLOADS[uid] = os.path.join(DATA, "uploads", uid)
133              open(UPLOADS[uid], "wb").close()
134              return self.send(202, b"", {"Location": f"/v2/{name}/blobs/uploads/{uid}", "Range": "0-0", "Docker-Upload-UUID": uid})
135          if uid not in UPLOADS:
136              return self.err(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
137          data = self.body()
138          with open(UPLOADS[uid], "ab") as f:
139              f.write(data)
140          size = os.path.getsize(UPLOADS[uid])
141          if self.command == "PATCH":
142              return self.send(202, b"", {"Location": f"/v2/{name}/blobs/uploads/{uid}", "Range": f"0-{size - 1}", "Docker-Upload-UUID": uid})
143          if self.command == "PUT":
144              digest = q.get("digest", [""])[0]
145              got = "sha256:" + hashlib.sha256(open(UPLOADS[uid], "rb").read()).hexdigest()
146              if got != digest:
147                  return self.err(400, "DIGEST_INVALID", f"declared {digest} but the bytes hash to {got}")
148              os.makedirs(os.path.dirname(blob_path(digest)), exist_ok=True)
149              os.replace(UPLOADS.pop(uid), blob_path(digest))
150              return self.send(201, b"", {"Location": f"/v2/{name}/blobs/{digest}", "Docker-Content-Digest": digest})
151          self.err(405, "UNSUPPORTED", "method")
152
153      def manifest(self, name, ref):
154          d = os.path.join(DATA, "manifests", name)
155          if self.command == "PUT":
156              if not self.need("push", name):
157                  return
158              data = self.body()
159              digest = "sha256:" + hashlib.sha256(data).hexdigest()
160              os.makedirs(d, exist_ok=True)
161              ct = self.headers.get("Content-Type", "application/vnd.docker.distribution.manifest.v2+json")
162              for key in {digest, ref}:
163                  open(os.path.join(d, key), "wb").write(data)
164                  open(os.path.join(d, key + ".type"), "w").write(ct)
165              return self.send(201, b"", {"Location": f"/v2/{name}/manifests/{digest}", "Docker-Content-Digest": digest})
166          if not self.need("pull", name):
167              return
168          f = os.path.join(d, ref)
169          if not os.path.exists(f):
170              return self.err(404, "MANIFEST_UNKNOWN", "manifest unknown")
171          data = open(f, "rb").read()
172          self.send(200, data, {"Content-Type": open(f + ".type").read(),
173                                "Docker-Content-Digest": "sha256:" + hashlib.sha256(data).hexdigest()})
174
175      def log_message(self, fmt, *args):
176          pass
177
178      def send_error(self, code, message=None, explain=None):
179          # bytes that are not http (for example a tls hello) end up here.
180          # the plain http answer is what lets the docker client see "this is not tls" and fall back to http
181          self.command = self.command or "-"
182          self.path = "(not an http request: probably a tls hello)"
183          try:
184              super().send_error(code, message, explain)
185          except OSError:
186              pass
187
188      def end_headers(self):
189          super().end_headers()
190          path = getattr(self, "path", "(not an http request)").split("?")[0]
191          sys.stdout.write(f"{self.command} {path} -> {self._code}\n")
192          sys.stdout.flush()
193
194      def send_response(self, code, message=None):
195          self._code = code
196          super().send_response(code, message)
197
198
199  ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
```

**What each part does:**

| lines | what they do |
|---|---|
| 1-5 | the module note says it is a stand-in, then the imports: `http.server` for the web server, `hashlib` for sha256, `secrets` and `uuid` for tokens and upload ids |
| 7-8 | the port and the data folder come from the command line (`mini_registry.py 21800 /tmp/d18-work/registry`); `HOST` is used in the login challenge |
| 9 | the two made-up users: `deployer` (password `made-up-pw-5`) may `pull` and `push`; `reader` (`made-up-pw-6`) may only `pull` |
| 10-11 | two in-memory tables: issued tokens, and uploads that are not finished yet |
| 12-13 | three folders: `blobs` (layers and configs), `uploads` (temporary files), `manifests` (tags and manifests) |
| 16-18 | a blob is stored under its digest: `blobs/<first two hex characters>/<digest>`; this is the **checksum-based storage** idea of [doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) in three lines |
| 24-33 | `send` writes any answer; every answer carries the header `Docker-Distribution-Api-Version: registry/2.0`, which tells the client it is talking to a registry; for `HEAD` no body is sent |
| 35-37 | `err` makes the standard JSON error body: a code and a message |
| 39-46 | `unauthorized` makes the **401 challenge**: the header `WWW-Authenticate: Bearer realm=...,service=...` tells the client where to get a token, plus the scope that was needed and an optional error |
| 48-58 | `token_of` looks up the bearer token; `need` checks that the token allows the action (`pull` or `push`) and, if it does not, answers 401 again; with a valid token that lacks the action it adds `error="insufficient_scope"`, the case of [section 3](#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) point 5 |
| 63-89 | `route` reads the request body first (a reply sent before the body is read would leave bytes on the connection), then picks the handler by the URL shape: `/v2/`, `/v2/token`, blob uploads, blobs, manifests, tag list; any other URL gets `404 NAME_UNKNOWN`; line 89 sends every HTTP method to `route` |
| 91-95 | `GET /v2/`: 200 if the caller has a valid token, otherwise the 401 challenge; this is the first request of every login |
| 97-113 | the token endpoint: Docker may ask with `GET` and basic authentication, or with a `POST` form (the "oauth2 password grant"); if the user and password match, a random 32-character token is issued and remembered with the user's allowed actions |
| 115-122 | `GET` or `HEAD` of a blob: needs `pull`; `404 BLOB_UNKNOWN` if the digest is not stored, otherwise the bytes; the client uses `HEAD` to ask "do you have it?" |
| 124-151 | the upload protocol: `POST .../blobs/uploads/` opens an upload (`202` with a `Location` and an id; or `201` at once if the client asks to **mount** a blob that exists), `PATCH` appends bytes, and `PUT ...?digest=sha256:...` finishes it: the server hashes what it received, answers `400 DIGEST_INVALID` if the hash differs from the declared digest, otherwise moves the file to its digest name and answers `201` |
| 153-173 | manifests: `PUT` stores the manifest under **both** its own digest and the tag name (needs `push`); `GET` or `HEAD` needs `pull` and returns the content type that was stored, plus the digest header |
| 82-86 | the tag list: every file in the repository's manifest folder that is neither a digest nor a `.type` helper is a tag |
| 175-196 | the log: `log_message` is silenced, and `end_headers` prints `METHOD path -> status` for every answer; `send_error` catches bytes that are not HTTP at all, such as a TLS hello, and answers in plain HTTP so the client sees "this is not TLS" |
| 199 | the server starts, threaded so several layers can upload at once, on `127.0.0.1` only |

The run of the stand-in is `python3 mini_registry.py 21800 /tmp/d18-work/registry`; it was started in the background by pid and stopped by pid at the end of the work.

**2. The log of one login.** Docker talks to `127.0.0.1:21800`. The registry prints one line per request. Two logins (a wrong password, then the right one) as the log shows them, then the first push, the second push, a push of a second tag and a pull; each part starts with a line `--- registry log: ...`.

```
--- registry log: docker login with a wrong password
- (not an http request: probably a tls hello) -> 400
GET /v2/ -> 401
GET /v2/token -> 401
--- registry log: docker login with the right password
- (not an http request: probably a tls hello) -> 400
GET /v2/ -> 401
GET /v2/token -> 200
GET /v2/ -> 200
--- registry log: first docker push
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:7b54d3d9343c... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:2c974a4c12ff... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:44136fa355b3... -> 401
POST /v2/token -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:3af1cfa15b38... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:23f39afe7446... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:44136fa355b3... -> 404
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:2c974a4c12ff... -> 404
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:7b54d3d9343c... -> 404
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:23f39afe7446... -> 404
POST /v2/token -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:3af1cfa15b38... -> 404
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:144774027a40... -> 404
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:009609bde2a1... -> 404
POST /v2/docker-virtual/accounts-api/blobs/uploads/ -> 202
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-virtual/accounts-api/blobs/uploads/<id> -> 201
HEAD /v2/docker-virtual/accounts-api/manifests/sha256:54fc3944bd89... -> 404
HEAD /v2/docker-virtual/accounts-api/manifests/sha256:e3616cd6e648... -> 404
PUT /v2/docker-virtual/accounts-api/manifests/sha256:54fc3944bd89... -> 201
PUT /v2/docker-virtual/accounts-api/manifests/sha256:e3616cd6e648... -> 201
HEAD /v2/docker-virtual/accounts-api/manifests/1.0 -> 404
PUT /v2/docker-virtual/accounts-api/manifests/1.0 -> 201
--- registry log: second docker push of the same image
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:2c974a4c12ff... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:7b54d3d9343c... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:3af1cfa15b38... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:23f39afe7446... -> 401
POST /v2/token -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:44136fa355b3... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:2c974a4c12ff... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:3af1cfa15b38... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:7b54d3d9343c... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:009609bde2a1... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:144774027a40... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:44136fa355b3... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:23f39afe7446... -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/sha256:54fc3944bd89... -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/sha256:e3616cd6e648... -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/1.0 -> 200
--- registry log: push of a second tag of the same image (44-1dcebe6, the tag style of doc 24)
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:3af1cfa15b38... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:2c974a4c12ff... -> 401
POST /v2/token -> 200
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:44136fa355b3... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:23f39afe7446... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:7b54d3d9343c... -> 401
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:3af1cfa15b38... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:2c974a4c12ff... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:144774027a40... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:7b54d3d9343c... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:44136fa355b3... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:009609bde2a1... -> 200
HEAD /v2/docker-virtual/accounts-api/blobs/sha256:23f39afe7446... -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/sha256:e3616cd6e648... -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/sha256:54fc3944bd89... -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/44-1dcebe6 -> 404
PUT /v2/docker-virtual/accounts-api/manifests/44-1dcebe6 -> 201
--- registry log: docker pull after removing the local tag
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-virtual/accounts-api/manifests/1.0 -> 401
POST /v2/token -> 200
HEAD /v2/docker-virtual/accounts-api/manifests/1.0 -> 200
GET /v2/docker-virtual/accounts-api/referrers/sha256:54fc3944bd89... -> 404
GET /v2/docker-virtual/accounts-api/manifests/sha256-54fc3944bd89a49a029613525dc7f00a2f7f417dd3a5ace180c83074c8b670be -> 404
```

**How to read this output:**

- **A line `- (not an http request: probably a tls hello) -> 400`** appears before most conversations. It is the Docker client trying **HTTPS first** on port 21800. My server speaks plain HTTP, so it cannot read the bytes and answers `400` in plain text; Docker sees a plain-HTTP answer to a TLS handshake and **falls back to HTTP**, which it allows for the loopback range `127.0.0.0/8`. Without that fallback answer (an early version of the stand-in closed the connection instead) the client printed `EOF`, a useful thing to know when a login to a registry fails with `EOF`: it often means the other side does not speak what the client tried. On the real `artifactory.example.com` the HTTPS handshake succeeds, so these lines do not exist.
- **Login with a wrong password:** `GET /v2/ -> 401` (no credentials yet: the registry answers with the challenge), then `GET /v2/token -> 401` (Docker sent the user and the wrong password to the token URL). Docker prints `unauthorized: bad username or password`.
- **Login with the right password:** `GET /v2/ -> 401`, `GET /v2/token -> 200` (the token is issued), `GET /v2/ -> 200` (the token now works). That last request is how `docker login` confirms the login before it saves anything. This is the **Bearer token flow** of the Docker token specification: a credential is exchanged once for a short-lived pass.
- **First push:** the `HEAD .../blobs/sha256:... -> 401` lines come first, **before** the token: Docker starts several layer checks in parallel without a pass and each one is refused; then `POST /v2/token -> 200` gets the pass for the push scope (it appears twice: once for the layers and once for the manifest), after which the same `HEAD` requests return **404** (the registry does not have those layers: send them). The seven `HEAD` 404s are the five files of the image (a config and four layers) and two more (see point 4). Then `POST .../blobs/uploads/ -> 202` opens an upload for each missing blob, and `PUT .../blobs/uploads/<id> -> 201` finishes each one (`<id>` replaces a random upload id in the log). The **two manifests** are put next: `PUT .../manifests/sha256:54fc... -> 201` and `PUT .../manifests/sha256:e361... -> 201` (the image and its attestation, point 4), and the last line is `PUT .../manifests/1.0 -> 201`: **the tag is created last**, when everything it points to is in place. A push that stops half way therefore leaves unreferenced blobs but never a tag pointing at a missing layer.
- **Second push of the same image:** every `HEAD .../blobs/...` answers `200` and the three `HEAD .../manifests/... -> 200` lines (two digests and the tag) say everything already exists. **No `POST`, no `PUT`:** nothing is uploaded. That is why the Docker client printed `Layer already exists` for each layer.
- **Push of a second tag (`44-1dcebe6`):** the blobs answer `200`, the two digest manifests answer `200`, then `HEAD .../manifests/44-1dcebe6 -> 404` (the tag does not exist yet) and `PUT .../manifests/44-1dcebe6 -> 201`. Adding a tag costs one small request, not an upload.
- **Pull after removing the local tags:** `HEAD .../manifests/1.0 -> 401`, token, `HEAD .../manifests/1.0 -> 200`, then two lookups with `404`: `GET .../referrers/sha256:54fc...` and `GET .../manifests/sha256-54fc...`. These look for signatures and attestations that refer to the image (the "referrers" feature of the registry API and the older tag-based way of storing them); the stand-in has none, so `404` is the right answer and Docker accepts it. No blob requests appear because the layers were still in the local store.

![What docker push sends](../diagrams/doc27_push_sequence.png)

**How to read this diagram:** the docker client is on the left and the registry on the right; each pair of arrows is one request and its answer, drawn in the same colour. Step 1 (red) is `GET /v2/` without credentials: the answer is 401 with the place to get a token. Step 2 (green) is the token request with the user and the password: the answer is a token. Step 3 (amber) is one `HEAD` per layer: the answer is 404 (send it) or 200 (skip it). Step 4 (blue) is `POST` to open an upload and `PUT` to finish it: 202, then 201 for each new layer. Step 5 (green) is the `PUT` of the manifest under the tag: 201, and the tag exists. The note at the bottom says each step is a line of the log above and that Artifactory implements the same registry API.

**3. Reading the image by hand.** A registry stores an image as a small JSON **manifest** that names a **config** and the **layers** by digest. A tag points to an **index** (a list of manifests, here one per platform) in this build. The two commands below do by hand with `curl` what `docker pull` does: get a token, ask for the manifest of the tag, take the first entry, ask for it, and list its parts. A last command counts the files in the stand-in's data folder.

```
$ TOKEN=$(curl -s -u deployer:made-up-pw-5 'http://127.0.0.1:21800/v2/token?service=127.0.0.1:21800&scope=repository:docker-virtual/accounts-api:pull' | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])'); echo "token length: ${#TOKEN}"; curl -s -D - -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.oci.image.index.v1+json' http://127.0.0.1:21800/v2/docker-virtual/accounts-api/manifests/1.0 -o /tmp/d18-work/index.json | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'; sha256sum /tmp/d18-work/index.json | cut -c1-20
token length: 32
HTTP/1.1 200 OK
Server: BaseHTTP/0.6 Python/3.13.18
Date: Sun, 27 Dec 2026 18:11:27 GMT
Docker-Distribution-Api-Version: registry/2.0
Content-Type: application/vnd.oci.image.index.v1+json
Docker-Content-Digest: sha256:3c820864134f...
Content-Length: 856

3c820864134f263f81e3
$ TOKEN=$(curl -s -u deployer:made-up-pw-5 'http://127.0.0.1:21800/v2/token?service=127.0.0.1:21800&scope=repository:docker-virtual/accounts-api:pull' | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])'); D=$(python3 -c 'import json; print(json.load(open("/tmp/d18-work/index.json"))["manifests"][0]["digest"])'); curl -s -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.oci.image.manifest.v1+json' http://127.0.0.1:21800/v2/docker-virtual/accounts-api/manifests/$D | python3 -c 'import json,sys; m=json.load(sys.stdin); print("config:", m["config"]["digest"][:19], m["config"]["size"]); [print("layer :", l["digest"][:19], l["size"], l["mediaType"].split(".")[-1]) for l in m["layers"]]'
config: sha256:3af1cfa15b38 2162
layer : sha256:23f39afe7446 33164683 tar+gzip
layer : sha256:7b54d3d9343c 94 tar+gzip
layer : sha256:144774027a40 19986578 tar+gzip
layer : sha256:009609bde2a1 22728 tar+gzip
$ cd /tmp/d18-work/registry && find blobs -type f | wc -l && du -sh blobs | cut -f1
7
51M
```

**How to read this output:** (1) The first command asks for a token (the user and password go in, `token length: 32` comes out), then fetches the manifest of tag `1.0`, asking in the `Accept` header for the OCI index type. The headers show `200 OK`, the content type `application/vnd.oci.image.index.v1+json`, and `Docker-Content-Digest: sha256:3c82...`, which is **the digest of the tag**. `sha256sum` of the saved body starts with `3c820864134f263f81e3`, the same number: **the digest is the sha256 of the manifest's own bytes**, so a client can check what it received. The size, 856 bytes, matches the line `size: 856` that `docker push` printed in part 1. (2) The second command takes the first manifest listed in the index (the `amd64` image) and prints its parts: one **config** (`sha256:3af1cfa15b38`, 2162 bytes, the JSON with the environment, entrypoint and history of the image) and **four layers** (about 33 MB, 94 bytes, 20 MB and 22 KB, all `tar+gzip`). These are the layers of the Dockerfile of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line): the Python base, the installs and the app code. A `RUN` step that changes no file (like setting a variable) gives the tiny 94-byte layer. (3) The last command counts the files in the data folder: **7 files, 51 MB**. Five are the config and four layers above; the other two are the attestation (point 4). That the whole image is 51 MB on disk while `docker images` says 215 MB is the difference between **compressed** layers (what travels and is stored) and **unpacked** layers (what the engine keeps).

**4. What the two extra files are.** The index of tag `1.0` lists two manifests: the `amd64` image (`e3616cd6e648`) and one with `architecture: unknown` and the annotation `vnd.docker.reference.type: attestation-manifest` (`54fc3944bd89`). I read the second one from the stand-in's folder: it has an **empty config** (`{}`, 2 bytes, `sha256:44136fa355b3`) and **one layer** of type `application/vnd.in-toto+json` (1116 bytes, `sha256:2c974a4c12ff`) tagged with the predicate type `https://slsa.dev/provenance/v1`. It is a **provenance attestation**, a small signed-style statement of how the image was built, that BuildKit (the engine of `docker build`) attaches. This explains the two extra `Already exists` lines for the small layers in the push output. It also matters for Artifactory: a JFrog knowledge-base article on duplicate pushes with the containerd image store (https://jfrog.com/help/r/artifactory-duplicate-docker-pushes-with-containerd-image-store-enabled) says the containerd store pushes a manifest list or index and then the manifest, which can show up twice in a repository; and I met the same engine message myself in point 5 below, so an Artifactory push from a Docker 29 machine can show those extra manifests in the repository tree. I did not test that against Artifactory.

**5. A user who may not push.** The second user, `reader`, has only `pull`. The run logs in as `reader` (that works), tries to push a new tag, and then pulls.

```
$ echo made-up-pw-6 | docker login 127.0.0.1:21800 -u reader --password-stdin 2>&1 | tail -1
Login Succeeded
$ docker push 127.0.0.1:21800/docker-virtual/accounts-api:2.0-test 2>&1 | tail -3 | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
144774027a40: Layer already exists
009609bde2a1: Layer already exists
failed commit on ref "index-sha256:3c820864134f...": server message: insufficient_scope: authorization failed
$ docker pull 127.0.0.1:21800/docker-virtual/accounts-api:1.0 2>&1 | tail -3 | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
Digest: sha256:3c820864134f...
Status: Image is up to date for 127.0.0.1:21800/docker-virtual/accounts-api:1.0
127.0.0.1:21800/docker-virtual/accounts-api:1.0
```

**How to read this output:** (1) `Login Succeeded`: a login only proves **who you are**, not what you may do. (2) The push shows the layers as `Layer already exists` (the reader can **check** layers, which needs only pull) and then fails with `failed commit on ref ... server message: insufficient_scope: authorization failed`. `insufficient_scope` is the word of the token specification for "you are known, but the pass you hold does not cover this action"; the stand-in sends it in the `error` part of the `WWW-Authenticate` header (line 57 of the file). A real Artifactory answer to an unauthorized push is the same idea, usually printed by the client as `denied` or `unauthorized`; the exact words I cannot show without the product. (3) The pull by `reader` works: `Image is up to date`. So a **read-only token** for the cluster ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens), `k8s-puller`) is enough to run images and cannot overwrite them, which is the point of the `artifactory-pull` Secret of [doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app). The message mentions `ref "index-sha256:..."` because Docker 29 (containerd image store) pushes the index first; older Docker versions print different words.

**6. What the real Artifactory adds on top.** The stand-in is the protocol; the product adds, from the JFrog documentation used in this doc and in [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories), [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) and [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens): repositories as separate places with their own permissions; a database of paths and checksums; build info linked to the artifacts ([section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)); promotion between repositories; retention and garbage collection; Xray scanning that can block a download ([doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)); and high availability ([doc 26 section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live)). None of that is in the stand-in, and nothing in this section tells you how any of it behaves.

### Connecting back

The simple version listed the questions: who are you, here is my password, do you have this, here it is, and here is the list. The log shows each one as a line: `GET /v2/ 401`, `POST /v2/token 200`, `HEAD blobs 404 or 200`, `POST uploads 202` then `PUT 201`, `PUT manifests 201`. The bank counter story maps to the ticket (token), the one-by-one documents (layers) and the cover sheet that makes the case exist (the manifest, put last). The failures map to steps: a 401 before the token is normal; a 401 **with** a token means a missing permission; a 404 on a blob head is a request to upload, not an error.

---

## 4. pip through a virtual PyPI repository, and publishing a package

### Simple version

pip finds packages by asking **one address**. Pointing that address at Artifactory's `pypi-virtual` makes pip read from your own packages and from a cache of the public index through the same door. A login goes in a file, not in the command. Publishing is done by another tool, `twine`, which uploads to the **local** repository, and a release repository says no to a second upload of the same version.

### Real-life example

A company library with one front desk. You ask the desk for a book. The desk looks first on the company shelves, then in the city library's copies the company has already borrowed, and only then asks the city library. You never go to the city library yourself, and you show your staff card at the desk (the login). To donate a book you go to a different window (the local repository, with twine).

### Real-world use case

Every build agent and every developer laptop has one line in `pip.conf` pointing at `artifactory.example.com/artifactory/api/pypi/pypi-virtual/simple`. The company then has **one place** to audit what is installed, to keep a copy when the public index is down, and to block a bad package ([doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)). The Jenkins pipeline of [doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) installs its test tools this way on a real agent.

### Technical deep dive

**1. `pip.conf`: one address for every install.** This file is the one the runs use. The first line of comments gives the real address, which cannot run here.

```
1  # pip.conf: one address for every install (the stand-in; the real one is shown in the doc)
2  # real: index-url = https://artifactory.example.com/artifactory/api/pypi/pypi-virtual/simple
3  [global]
4  index-url = http://127.0.0.1:21801/simple/
5  trusted-host = 127.0.0.1
6  disable-pip-version-check = true
```

**What each line does:** line 1 is a comment saying this is the stand-in version. Line 2 names the **real** address of the series: `https://artifactory.example.com/artifactory/api/pypi/pypi-virtual/simple` (the install URL shape of the JFrog PyPI page, https://docs.jfrog.com/artifactory/docs/pypi-repositories: `https://<host>/artifactory/api/pypi/<repository>/simple`). Line 3 `[global]` starts the section pip reads for every command. Line 4 `index-url` is the **only** index pip uses (it replaces the default `https://pypi.org/simple`). Line 5 `trusted-host` lets pip use plain HTTP to this host (needed only because the stand-in has no TLS; remove it for the real HTTPS host). Line 6 turns off the "a new pip is available" check, which would otherwise call the public index.

The runs set `PIP_CONFIG_FILE` to this file so no real pip config is touched. In real life the file is `~/.config/pip/pip.conf` (Linux and macOS) or `%APPDATA%\pip\pip.ini` (Windows), or the environment variable `PIP_INDEX_URL` in a pipeline ([doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).

```
$ cat /home/claude/work/series/docs/18/files/pip.conf
# pip.conf: one address for every install (the stand-in; the real one is shown in the doc)
# real: index-url = https://artifactory.example.com/artifactory/api/pypi/pypi-virtual/simple
[global]
index-url = http://127.0.0.1:21801/simple/
trusted-host = 127.0.0.1
disable-pip-version-check = true
$ /tmp/d18-work/v1/bin/pip config list 2>&1 | grep -E 'index-url|trusted-host|config-file'
global.index-url='http://127.0.0.1:21801/simple/'
global.trusted-host='127.0.0.1'
:env:.config-file='/home/claude/work/series/docs/18/files/pip.conf'
$ /tmp/d18-work/v1/bin/pip install --no-cache-dir accounts-utils 2>&1 | tail -4
Looking in indexes: http://127.0.0.1:21801/simple/
ERROR: Could not find a version that satisfies the requirement accounts-utils (from versions: none)
ERROR: No matching distribution found for accounts-utils
$ /tmp/d18-work/v1/bin/pip install --no-cache-dir --index-url http://jenkins-bot:made-up-token-abc123@127.0.0.1:21801/simple/ accounts-utils 2>&1 | grep -E 'Looking|Downloading|Successfully'
Looking in indexes: http://jenkins-bot:****@127.0.0.1:21801/simple/
  Downloading accounts_utils-1.1.0-py3-none-any.whl (1.4 kB)
Successfully installed accounts-utils-1.1.0
$ HOME=/tmp/d18-work/home /tmp/d18-work/v1/bin/pip install --no-cache-dir accounts-utils 2>&1 | grep -E 'Looking|Downloading|Successfully|ERROR'
Looking in indexes: http://127.0.0.1:21801/simple/
  Downloading accounts_utils-1.1.0-py3-none-any.whl (1.4 kB)
Successfully installed accounts-utils-1.1.0
$ HOME=/tmp/d18-work/home /tmp/d18-work/v1/bin/pip install --no-cache-dir 'accounts-utils==1.1.0' six 2>&1 | grep -E 'Looking|Downloading|Collecting|Successfully|ERROR'
Looking in indexes: http://127.0.0.1:21801/simple/
Collecting accounts-utils==1.1.0
  Downloading accounts_utils-1.1.0-py3-none-any.whl (1.4 kB)
Collecting six
  Downloading six-1.17.0-py2.py3-none-any.whl.metadata (1.7 kB)
Downloading six-1.17.0-py2.py3-none-any.whl (11 kB)
Successfully installed accounts-utils-1.1.0 six-1.17.0
$ curl -s -i http://127.0.0.1:21801/simple/accounts-utils/ | head -4 | tr -d '\r'
HTTP/1.0 401 Unauthorized
Date: Sun, 27 Dec 2026 18:11:19 GMT
Server: WSGIServer/0.2 CPython/3.13.18
Www-Authenticate: Basic realm="pypi"
$ curl -s -o /dev/null -w '%{http_code}\n' -u jenkins-bot:made-up-token-abc123 http://127.0.0.1:21801/simple/accounts-utils/
200
```

**How to read this output:** The runs use a stand-in `pypiserver` on port 21801 that requires a login and holds one package, `accounts-utils` 1.1.0. (1) `cat` shows the file. (2) `pip config list` shows what pip read: `global.index-url` and `global.trusted-host`, and `:env:.config-file` confirms the file came from the environment variable. (3) **Install without a login:** `Looking in indexes: http://127.0.0.1:21801/simple/` then `Could not find a version that satisfies the requirement accounts-utils (from versions: none)`. This message is the thing to remember: a **401** from the index does not say "unauthorized"; pip reports **no versions**. When pip says "from versions: none" for a package you know exists in a private index, suspect the login first. (4) **Login inside the URL:** `http://jenkins-bot:made-up-token-abc123@127.0.0.1:21801/simple/` works: `Downloading accounts_utils-1.1.0-py3-none-any.whl` and `Successfully installed`. Pip masks the password as `****` in the `Looking in indexes` line, but the full URL is still in the shell history and in `ps`, so this is the form to **avoid**. (5) **Login from `~/.netrc`** (point 2): the same install works with the plain address. (6) **A public package through the same address:** the pinned install of `accounts-utils==1.1.0` and `six` works; `six` came from the public index (the lines show `six-1.17.0`). In this stand-in that happened because pypiserver **redirects** unknown package names to `pypi.org` by default; it is a redirect, not a cache. A real `pypi-remote` behind `pypi-virtual` downloads once, keeps the file and serves it from then on ([doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories)); the stand-in cannot show the cache. (7) The last two `curl` lines show the login at the HTTP level: without credentials the answer is `401 Unauthorized` with `Www-Authenticate: Basic realm="pypi"`, with `-u jenkins-bot:...` it is `200`. The **Basic** scheme is a base64 of `user:password` on every request, so real use needs HTTPS.

**2. `.netrc`: the login kept out of the command.** `.netrc` is a very old Unix file that tools such as `curl` and `pip` read to find a login for a host.

```
1  # ~/.netrc: credentials for one host, kept out of pip.conf and out of the command line
2  # real: machine artifactory.example.com
3  machine 127.0.0.1
4    login jenkins-bot
5    password made-up-token-abc123
```

**What each line does:** line 1 explains the file; line 2 shows the host of the real setup, `artifactory.example.com`; line 3 `machine 127.0.0.1` says "these lines are for this host"; line 4 `login jenkins-bot` is the user (a service account); line 5 `password made-up-token-abc123` is the password or, better, an **access token** ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)). The file lives at `~/.netrc` and must be readable only by its owner (`chmod 600`); the run copied it to a private home folder and set that mode. Do not commit it.

One finding from the JFrog PyPI page (https://docs.jfrog.com/artifactory/docs/pypi-repositories): it states that **`twine` does not work with `.netrc`**, while `pip` does. That is why publishing uses a second file, `.pypirc`, in point 4.

**3. The package that gets published.** `accounts-utils` version 1.1.0 is a made-up example package with one constant and one function. Its two files:

```
 1  [build-system]
 2  requires = ["setuptools>=68"]
 3  build-backend = "setuptools.build_meta"
 4
 5  [project]
 6  name = "accounts-utils"
 7  version = "1.1.0"
 8  description = "small internal helpers of the Accounts API (made-up example package)"
 9  requires-python = ">=3.9"
10
11  [tool.setuptools.packages.find]
12  where = ["src"]
```

**What each line does:** line 1-3 `[build-system]` says the build needs `setuptools` 68 or newer and names the build function; lines 5-9 `[project]` give the name `accounts-utils` (pip treats `-`, `_` and `.` as the same), the version `1.1.0` (the thing that must be new for every release), a description, and the Python versions it supports; lines 11-12 tell setuptools to look for packages under `src`.

```
1  """accounts_utils: tiny internal helpers (stand-in for a company package)."""
2
3  SOURCE = "internal"
4
5
6  def format_money(cents: int) -> str:
7      return f"{cents // 100}.{cents % 100:02d}"
```

**What each line does:** line 1 is the module description; line 3 `SOURCE = "internal"` is a marker that the earlier dependency-confusion run of [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) used to show which index a package came from; lines 6-7 `format_money` turns an amount in cents into text such as `12.05`.

The package was built into a wheel and a source archive with the standard `python -m build`. The build is not repeated here, because **building again would change the checksum** ([doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail): the zip stores file times), and the build-info record of [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) uses the checksum of the very file that was uploaded. What the two files contain:

```
$ cd /tmp/d18-work/pkg/dist && ls -l | awk '{print $5, $9}' | tail -n +2
1417 accounts_utils-1.1.0-py3-none-any.whl
1072 accounts_utils-1.1.0.tar.gz
$ cd /tmp/d18-work/pkg/dist && unzip -l accounts_utils-1.1.0-py3-none-any.whl | awk '{print $1, $4}' | tail -n +4 | head -n -2
185 accounts_utils/__init__.py
159 accounts_utils-1.1.0.dist-info/METADATA
91 accounts_utils-1.1.0.dist-info/WHEEL
15 accounts_utils-1.1.0.dist-info/top_level.txt
407 accounts_utils-1.1.0.dist-info/RECORD
$ cd /tmp/d18-work/pkg/dist && tar tzf accounts_utils-1.1.0.tar.gz
accounts_utils-1.1.0/
accounts_utils-1.1.0/PKG-INFO
accounts_utils-1.1.0/pyproject.toml
accounts_utils-1.1.0/setup.cfg
accounts_utils-1.1.0/src/
accounts_utils-1.1.0/src/accounts_utils/
accounts_utils-1.1.0/src/accounts_utils/__init__.py
accounts_utils-1.1.0/src/accounts_utils.egg-info/
accounts_utils-1.1.0/src/accounts_utils.egg-info/PKG-INFO
accounts_utils-1.1.0/src/accounts_utils.egg-info/SOURCES.txt
accounts_utils-1.1.0/src/accounts_utils.egg-info/dependency_links.txt
accounts_utils-1.1.0/src/accounts_utils.egg-info/top_level.txt
```

**How to read this output:** (1) The folder has two distribution files: the **wheel** (1417 bytes, `...-py3-none-any.whl`, ready to unpack: "pure Python, any platform") and the **source archive** (1072 bytes, `.tar.gz`, which pip would have to build). (2) The wheel is a zip with the package, a `dist-info` folder with the metadata (`METADATA`, `WHEEL`, `top_level.txt`) and `RECORD`, the list of files with their hashes. (3) The archive holds the source and the `pyproject.toml`, plus `PKG-INFO`.

**4. Publishing with twine and `.pypirc`.** `twine` uploads the two files. Its settings file names where to upload:

```
1  # ~/.pypirc: where twine publishes (the stand-in; real: .../artifactory/api/pypi/pypi-local)
2  [distutils]
3  index-servers =
4      pypi-local
5
6  [pypi-local]
7  repository = http://127.0.0.1:21801/
8  username = jenkins-bot
9  password = made-up-token-abc123
```

**What each line does:** line 1 is a comment (the real repository would be `.../artifactory/api/pypi/pypi-local`); lines 2-4 `[distutils] index-servers` list the names of the sections below; line 6 `[pypi-local]` is the section for this repository; line 7 `repository` is the **upload URL**. Note the difference with the install URL: the JFrog page says the publish URL is the repository URL **without `/simple`**, so for the real product it would be `https://artifactory.example.com/artifactory/api/pypi/pypi-local`. Lines 8-9 are the user and the password (or token). The file lives at `~/.pypirc`; it holds a secret, so it is not committed, and in a pipeline it is written from a Jenkins credential at run time.

The stand-in checks logins against `htpasswd`, a one-line file of user and **hashed** password (the hash is of the made-up password `made-up-token-abc123`):

```
1  jenkins-bot:$apr1$AgenTLhe$5YGGT.j9YNVbl5EotMOlz.
```

**What each part does:** `jenkins-bot` is the user; `$apr1$...` is an Apache-style MD5 hash with a salt, the format `pypiserver` reads; the password itself is not in the file. The server was started with `pypi-server run -p 21801 -i 127.0.0.1 -a list,download,update -P htpasswd <folder>`, where `-a list,download,update` says which actions need a login and `-P` names the file.

```
$ cat /home/claude/work/series/docs/18/files/pypirc
# ~/.pypirc: where twine publishes (the stand-in; real: .../artifactory/api/pypi/pypi-local)
[distutils]
index-servers =
    pypi-local

[pypi-local]
repository = http://127.0.0.1:21801/
username = jenkins-bot
password = made-up-token-abc123
$ cd /tmp/d18-work/pkg/dist && ls && /tmp/d17-venv/bin/twine check accounts_utils-1.1.0-py3-none-any.whl accounts_utils-1.1.0.tar.gz 2>&1
accounts_utils-1.1.0-py3-none-any.whl
accounts_utils-1.1.0.tar.gz
Checking accounts_utils-1.1.0-py3-none-any.whl: PASSED with warnings
WARNING  `long_description_content_type` missing. defaulting to `text/x-rst`.   
WARNING  `long_description` missing.                                            
Checking accounts_utils-1.1.0.tar.gz: PASSED with warnings
WARNING  `long_description_content_type` missing. defaulting to `text/x-rst`.   
WARNING  `long_description` missing.                                            
$ cd /tmp/d18-work/pkg/dist && /tmp/d17-venv/bin/twine upload --disable-progress-bar --non-interactive --config-file /home/claude/work/series/docs/18/files/pypirc -r pypi-local accounts_utils-1.1.0-py3-none-any.whl accounts_utils-1.1.0.tar.gz 2>&1
Uploading distributions to http://127.0.0.1:21801/
Uploading accounts_utils-1.1.0-py3-none-any.whl
Uploading accounts_utils-1.1.0.tar.gz
$ cd /tmp/d18-work/pkg/dist && /tmp/d17-venv/bin/twine upload --disable-progress-bar --non-interactive --config-file /home/claude/work/series/docs/18/files/pypirc -r pypi-local accounts_utils-1.1.0-py3-none-any.whl 2>&1 | sed 's/ *$//'
Uploading distributions to http://127.0.0.1:21801/
Uploading accounts_utils-1.1.0-py3-none-any.whl
WARNING  Error during upload. Retry with the --verbose option for more details.
ERROR    HTTPError: 400 Bad Request from http://127.0.0.1:21801/
         Bad Request
$ ls -l /tmp/d18-work/pkgs-art
total 8
-rw-r--r-- 1 root root 1417 Dec 27 18:11 accounts_utils-1.1.0-py3-none-any.whl
-rw-r--r-- 1 root root 1072 Dec 27 18:11 accounts_utils-1.1.0.tar.gz
```

**How to read this output:** (1) `cat pypirc` shows the file. (2) `twine check` validates the two files: `PASSED with warnings`; the warnings say the package has no long description (a README), which does not matter for an internal package. (3) `twine upload` with `-r pypi-local` and the `--config-file` option uploads the wheel and the archive: two `Uploading` lines and no error. (4) **A second upload of the wheel** (same name, same version) fails: `HTTPError: 400 Bad Request`. The stand-in refuses to overwrite a file, which is the behaviour that makes a release trustworthy: **a version is published once.** A real Artifactory repository can be set to allow or forbid overwrite; a release repository forbids it, and the answer there is a `403` in the shape I could not run ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens): no `delete` and no overwrite for normal users). (5) The last command lists the repository folder: the two files with their sizes.

**What the real repository does at upload.** From the JFrog PyPI page: it accepts the upload at the publish URL, stores the files, and **calculates the index** that pip reads, so the new version is visible under the `/simple` URL almost at once. A virtual repository gets it through its members. The page does not say, in the part I read, that a **virtual** repository accepts uploads; so the series uploads to `pypi-local` and installs from `pypi-virtual`, which is also the safe habit.

**5. Why not `--extra-index-url`.** Two indexes in one `pip` command look like a virtual repository, but they are not: pip takes the **highest version from any index**. The real run in [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) showed an outsider's `accounts-utils 99.0.0` on a second index beating the internal `1.0.0`. The fix is the one address: `index-url` pointing at `pypi-virtual`, which does the ordering on the server (local first). Google's documentation of its virtual repositories says the same thing from the other side: pip picks the latest version regardless of source, so the order in a client command is no protection (docs.cloud.google.com/artifact-registry/docs/repositories/virtual-overview).

**6. In the pipeline.** On a real agent the Jenkinsfile of doc 24 does not change; the index is set from the environment. A sample in the shape of [doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container), **not run here** (no Jenkins, no Artifactory):

```
withCredentials([usernamePassword(credentialsId: 'registry-creds',
                                  usernameVariable: 'ART_USER', passwordVariable: 'ART_PASS')]) {
    sh '''
        export PIP_INDEX_URL="https://$ART_USER:$ART_PASS@artifactory.example.com/artifactory/api/pypi/pypi-virtual/simple"
        pip install -r requirements.txt
    '''
}
```

**What each part does:** `withCredentials` makes the secret available only inside the block and masks it in the log ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)); `PIP_INDEX_URL` is the environment form of `index-url`; the password is inside the URL here because the block lives for one command, which is the smaller risk than a file on the agent; `pip install -r requirements.txt` is the unchanged line. A **Docker build** that installs packages must not bake the login into a layer: pass it as a BuildKit secret (`RUN --mount=type=secret,...`) so it exists only during that step. I did not run that here.

### Connecting back

The simple version said one address, a login in a file, and a separate tool for publishing. Points 1 to 3 ran pip against a stand-in with a login and showed the confusing "from versions: none" message for a missing login; point 4 ran twine and showed the refusal to publish the same version twice. The library story maps to the front desk (`pypi-virtual`), the staff card (`.netrc`) and the donation window (`pypi-local` with `.pypirc`). Next, [section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli) shows the JFrog command line that wraps all of this, and [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) puts it into the Jenkinsfile.
