# 10 — Services, DNS, Ingress and network policy, part 3 of 4: Ingress and TLS

Parts 1 and 2 ([part 1](10%20services%20and%20ingress_1.md), [part 2](10%20services%20and%20ingress_2.md)) gave the Accounts API a stable address and name **inside** the cluster. This part is about the **front door**: how a request from a browser outside reaches the Service. [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls) covers the Ingress object, the ingress controller that follows it, host and path routing, how an Ingress differs from a LoadBalancer Service, and the Gateway API that is replacing it. [section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends) covers HTTPS: where encryption ends and how a certificate is attached.

**What is real here.** No ingress controller can run on this machine (it needs a cluster). To show the decisions a controller makes without pretending to be one, a **small stand-in router** written in Python ([section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) was run in Docker with two backend containers: it reads the rules of a real, validated Ingress file and routes by host and path. It is a teaching tool, not nginx, and it says so in its first lines. The TLS part uses a **real certificate**, made with the `cryptography` Python package, and a real HTTPS handshake checked with `curl`.

**Common questions about this part, and where each one is answered:**

- What is an Ingress, and why does it do nothing without an ingress controller? → [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls)
- How do host-based and path-based routing work, and which rule wins when two match? → [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls)
- What is the difference between an Ingress and a Service of type LoadBalancer? → [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls)
- Which ingress controller should I use, and what happened to ingress-nginx? → [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls)
- What is the Gateway API and is it replacing Ingress? → [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls)
- What does "TLS termination" mean, and is the traffic inside the cluster encrypted? → [section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)
- How do I attach a certificate to an Ingress, and what is a `kubernetes.io/tls` Secret? → [section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)
- Why does `curl` refuse a self-signed certificate, and what does `-k` do? → [section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)

---

## 7. Ingress and ingress controllers: host and path routing, TLS

### Simple version

A Service of type LoadBalancer gives **one public address to one Service**. A cluster with twenty services would need twenty load balancers. An **Ingress** is a set of **rules** for one shared front door: "requests for `accounts.example.test` go to the Service `accounts-api`; requests for `admin.example.test` go to the Service `admin`; and under one host, the path `/api` goes to one Service and everything else to another". The Ingress object is **only the rules**. A separate program, the **ingress controller** (nginx, Traefik, HAProxy and others), reads the rules and does the routing. Without a controller installed, creating an Ingress changes nothing at all.

### Real-life example

A hotel with one entrance and a reception desk. Guests say who they are visiting (the host name) and which department (the path), and reception sends them to the right floor. The paper list at reception is the Ingress; the receptionist who reads it and walks people there is the controller. A hotel with a paper list but no receptionist is just a paper list.

### Real-world use case

The company runs the Accounts API, a web front end and an admin page in one cluster, under one public address and one TLS certificate ([section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)). The Ingress sends `/api` to the API and everything else to the web site. Adding a new service later means adding one rule, not buying a new load balancer. The Ingress also gives a natural place for things that every request needs: HTTPS, rate limits, redirects, access logs.

### Technical deep dive — a stand-in router run for real, and the rules read from a real file

![Ingress flow](../diagrams/doc10_ingress_flow.png)

**How to read this diagram:** from the left, a **browser** (blue) asks for `https://accounts.example.test`. The request reaches the **load balancer** (grey) which has the cluster's one public address, then the **ingress controller** (amber). Inside it, the purple box says **TLS ends here**: the controller holds the certificate (from a Secret named `accounts-tls`) and decrypts the request. The lower amber box, **reads Ingress rules**, decides by host and path which **Service** (green, on the right) gets the request: `/api` goes to `accounts-api`, `/` goes to `web`, and the host `admin.example.test` goes to `admin`. The arrows to the right are labelled `http`: inside the cluster the traffic is plain HTTP, and the first note says a header tells the app the original request was HTTPS. The last note repeats the key fact: the Ingress object is only the rules, and the controller is the program that follows them.

**1. The Ingress of the Accounts API** (`kubernetes/networking/accounts-api-ingress.yaml`):

```
 1  apiVersion: networking.k8s.io/v1
 2  kind: Ingress
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8      app.kubernetes.io/part-of: accounts
 9  spec:
10    ingressClassName: nginx
11    tls:
12      - hosts:
13          - accounts.example.test
14        secretName: accounts-tls
15    rules:
16      - host: accounts.example.test
17        http:
18          paths:
19            - path: /
20              pathType: Prefix
21              backend:
22                service:
23                  name: accounts-api
24                  port:
25                    name: http
```

**What each line does:**

- Lines 1 and 2: the group `networking.k8s.io/v1` and `kind: Ingress`.
- Lines 3 to 8: the name `accounts-api` (an Ingress and a Service may share a name: they are different kinds), the namespace, and labels. An Ingress can only point at Services in **its own** namespace.
- Line 10, `ingressClassName: nginx`: **which controller should handle this Ingress.** A cluster can run several controllers; each registers an **IngressClass** object with a name, and the Ingress picks one by that name. If your cluster runs another controller, this one word changes; it is not part of the routing rules.
- Lines 11 to 14, `tls`: for the host `accounts.example.test`, the certificate and key are in the Secret `accounts-tls` ([section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)). Without this block the controller serves plain HTTP only (or a default certificate of its own).
- Lines 15 and 16, `rules` and `host`: this rule applies to requests whose `Host` header is `accounts.example.test`. A rule without `host` matches any host.
- Lines 17 to 20: under that host, one path, `/`, with `pathType: Prefix`. `pathType` is **required** in `networking.k8s.io/v1`: the validator of part 1 rejected the file when it was removed.
- Lines 21 to 25, `backend`: the destination is the Service `accounts-api`, and the port is given by **name**, `http` (the name from line 14 of the Service file of part 1), so the Ingress follows if the number ever changes. A number (`number: 80`) is also allowed.

**2. Path types and which rule wins.** The documentation defines three. **Exact** matches the URL path exactly, with case sensitivity. **Prefix** matches by a prefix split at the `/` characters, **element by element**, case sensitive, so `/api` matches `/api` and `/api/accounts/7` but **not** `/apiary`. **ImplementationSpecific** leaves the decision to the controller. When several paths match one request, the longest matching path wins, and if two match equally well, an `Exact` beats a `Prefix`. (This is the documented rule; the stand-in below implements it, and I could not run a real controller to compare.)

**3. A stand-in controller, to see the decisions.** Here are the rules, as the multi-route Ingress file `variants/ingress-multi-route.yaml` (a different Ingress from the Accounts API one; it is also validated). It sends `/` to `web`, `/api` to `accounts-api` and the **exact** path `/health` to `accounts-api`, and gives `admin.example.test` its own rule:

```
 1  apiVersion: networking.k8s.io/v1
 2  kind: Ingress
 3  metadata:
 4    name: routing-demo
 5    namespace: accounts-dev
 6  spec:
 7    ingressClassName: nginx
 8    rules:
 9      - host: accounts.example.test
10        http:
11          paths:
12            - path: /
13              pathType: Prefix
14              backend:
15                service:
16                  name: web
17                  port:
18                    number: 8000
19            - path: /api
20              pathType: Prefix
21              backend:
22                service:
23                  name: accounts-api
24                  port:
25                    number: 8000
26            - path: /health
27              pathType: Exact
28              backend:
29                service:
30                  name: accounts-api
31                  port:
32                    number: 8000
33      - host: admin.example.test
34        http:
35          paths:
36            - path: /
37              pathType: Prefix
38              backend:
39                service:
40                  name: web
41                  port:
42                    number: 8000
```

**What each part does:** lines 1 to 8 are the same kind of header as before (the name is `routing-demo`). Line 9 starts the first host; lines 12 to 18 are its first path, `/` (Prefix) to the Service `web` on port 8000; lines 19 to 25 add `/api` (Prefix) to `accounts-api`; lines 26 to 32 add `/health` (Exact) to `accounts-api`. Lines 33 to 42 are the second host, `admin.example.test`, which sends everything to `web`.

The program that follows those rules is `mini_ingress.py`, a Python web server of about 60 lines. **It is a stand-in for an ingress controller, not a real one** (its first lines say so); it was run in a Docker container on the same network as two backend containers whose network aliases are `accounts-api` and `web`, which play the roles of the two Services:

```
 1  # a tiny stand-in for an ingress controller: it reads Ingress rules (as JSON) and routes by host and path.
 2  # it is NOT nginx and NOT a real ingress controller. it shows the decisions a controller makes.
 3  # usage: python3 mini_ingress.py rules.json [cert.pem key.pem]
 4  import http.server, http.client, json, ssl, sys, socketserver
 5
 6  ING = json.load(open(sys.argv[1]))
 7  RULES = ING["spec"]["rules"]
 8  TLS = len(sys.argv) == 4
 9
10  def prefix_match(rule_path, req_path):
11      # Prefix compares whole path elements: /api matches /api and /api/x, not /apiary
12      if rule_path == "/":
13          return True
14      a = rule_path.rstrip("/").split("/")
15      b = req_path.split("?")[0].rstrip("/").split("/")
16      return b[:len(a)] == a
17
18  def route(host, path):
19      host = (host or "").split(":")[0]
20      for r in RULES:
21          if r["host"] != host:
22              continue
23          best = None
24          for p in r["http"]["paths"]:
25              ok = (path.split("?")[0] == p["path"]) if p["pathType"] == "Exact" else prefix_match(p["path"], path)
26              if not ok:
27                  continue
28              # Exact beats Prefix, then the longest path wins
29              score = (p["pathType"] == "Exact", len(p["path"]))
30              if best is None or score > best[0]:
31                  best = (score, p)
32          if best:
33              b = best[1]["backend"]["service"]
34              return b["name"], b["port"]["number"], best[1]["path"], best[1]["pathType"]
35      return None
36
37  class H(http.server.BaseHTTPRequestHandler):
38      def do_GET(self):
39          host = self.headers.get("Host")
40          hit = route(host, self.path)
41          if not hit:
42              body = b"404 no rule for this host and path (the default backend answers)\n"
43              self.send_response(404); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
44              print(f"{host} {self.path} -> 404", flush=True)
45              return
46          svc, port, rpath, ptype = hit
47          print(f"{host} {self.path} -> rule {ptype} {rpath} -> service {svc}:{port}", flush=True)
48          c = http.client.HTTPConnection(svc, port, timeout=5)
49          c.request("GET", self.path, headers={"Host": host, "X-Forwarded-Proto": "https" if TLS else "http",
50                                               "X-Forwarded-For": self.client_address[0]})
51          r = c.getresponse(); body = r.read()
52          self.send_response(r.status); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
53      def log_message(self, *a): pass
54
55  class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
56      daemon_threads = True
57
58  srv = S(("0.0.0.0", 8443 if TLS else 8080), H)
59  if TLS:
60      ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
61      ctx.load_cert_chain(sys.argv[2], sys.argv[3])
62      srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
63  print("router ready, tls:", TLS, flush=True)
64  srv.serve_forever()
```

**What each part does:**

- Lines 6 to 8: read the Ingress rules from a JSON file (the YAML converted with PyYAML, because the bare Docker image has no YAML library) and note whether TLS was asked for (a certificate and key were given on the command line).
- Lines 10 to 16, `prefix_match`: the **element by element** rule. The rule path and the request path are split at `/`; the rule matches if the request starts with the same elements. That is why `/api` matches `/api/x` but `/apiary` does not (`apiary` is a different element). The path `/` matches everything.
- Lines 18 to 35, `route`: find the rule with the right **host** (line 21), test every path of that host (lines 24 to 27: an `Exact` path must be equal, a `Prefix` path uses the function above), and choose the best (lines 28 to 31: the score `(is_exact, length)` makes **Exact beat Prefix**, then the **longest** path win). It returns the Service, port and the rule used, or nothing.
- Lines 37 to 53, `do_GET`: for each request read the `Host` header and the path; no match gives the 404 of lines 41 to 45 (a real controller's **default backend**); a match prints which rule fired (line 47), opens a connection to the Service **by name** (line 48: the name is resolved by Docker's DNS here, as the cluster DNS does in a real cluster, [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)), forwards the request with two added headers (`X-Forwarded-Proto` and `X-Forwarded-For`, lines 49 and 50), and returns the answer.
- Lines 55 to 64: start the server on port 8080 (or 8443 with TLS, wrapped with the certificate, [section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)).

The router container was started with `-p 127.0.0.1:21001:8080` ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)) and seven requests were sent with `curl`, setting the `Host` header by hand (a real browser sets it from the address you type, so no change to `/etc/hosts` was needed). The final lines are the router's own log:

```
$ docker run -d --name d10-api --network d10-net --network-alias accounts-api -e WHO=accounts-api d10-server:2
$ docker run -d --name d10-web --network d10-net --network-alias web -e WHO=web d10-server:2
$ docker run -d --name d10-router --network d10-net -p 127.0.0.1:21001:8080 -v $PWD/rules.json:/rules.json:ro d10-router:1 /rules.json
$ curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21001/
hello from web | path=/ | host=accounts.example.test | x-forwarded-proto=http | x-forwarded-for=172.19.0.1
$ curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21001/api/accounts/7
hello from accounts-api | path=/api/accounts/7 | host=accounts.example.test | x-forwarded-proto=http | x-forwarded-for=172.19.0.1
$ curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21001/apiary
hello from web | path=/apiary | host=accounts.example.test | x-forwarded-proto=http | x-forwarded-for=172.19.0.1
$ curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21001/health
hello from accounts-api | path=/health | host=accounts.example.test | x-forwarded-proto=http | x-forwarded-for=172.19.0.1
$ curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21001/health/deep
hello from web | path=/health/deep | host=accounts.example.test | x-forwarded-proto=http | x-forwarded-for=172.19.0.1
$ curl -s -H 'Host: admin.example.test' http://127.0.0.1:21001/api/x
hello from web | path=/api/x | host=admin.example.test | x-forwarded-proto=http | x-forwarded-for=172.19.0.1
$ curl -s -H 'Host: unknown.example.test' http://127.0.0.1:21001/
404 no rule for this host and path (the default backend answers)
$ docker logs d10-router
router ready, tls: False
accounts.example.test / -> rule Prefix / -> service web:8000
accounts.example.test /api/accounts/7 -> rule Prefix /api -> service accounts-api:8000
accounts.example.test /apiary -> rule Prefix / -> service web:8000
accounts.example.test /health -> rule Exact /health -> service accounts-api:8000
accounts.example.test /health/deep -> rule Prefix / -> service web:8000
admin.example.test /api/x -> rule Prefix / -> service web:8000
unknown.example.test / -> 404
```

**How to read this output:** the first three commands start the two backends and the router (the output is the command lines only). Then seven requests, each followed by the backend's answer, which names itself (`hello from web` or `hello from accounts-api`) and echoes what it received. Request 1, host `accounts.example.test`, path `/`: answered by `web` (the `/` rule). Request 2, `/api/accounts/7`: answered by `accounts-api` (the `/api` rule is longer than `/`, so it wins). Request 3, `/apiary`: answered by **`web`**, not the API: `apiary` is a different path element from `api`, so `/api` does not match it. Request 4, exactly `/health`: answered by `accounts-api` through the **Exact** rule. Request 5, `/health/deep`: the Exact rule no longer matches (it is not equal), so it falls through to `/` and `web` answers. Request 6, host `admin.example.test` with path `/api/x`: it goes to `web`, because for that host the only rule is `/`: **rules belong to a host**. Request 7, an unknown host: the `404` of the default backend. The `host=` text that each backend echoes shows the original host being passed on, and the `x-forwarded-for=172.19.0.1` is the address of the client as the router saw it (the Docker bridge gateway). The log at the bottom says, for every request, which rule fired: `rule Prefix /api -> service accounts-api:8000` and so on, the same decisions in the router's words.

**4. Ingress against a Service of type LoadBalancer.**

| | Service type LoadBalancer | Ingress (with a controller) |
|---|---|---|
| works at | layer 4: TCP or UDP connections | layer 7: HTTP and HTTPS (hosts, paths, headers) |
| addresses | one cloud load balancer **per Service** | **one** entry point for many Services |
| routing by host or path | no | yes |
| TLS certificates | not handled (passes the bytes through) | can terminate TLS ([section 8](#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)) |
| can carry a database or other non-HTTP traffic | yes | not in the standard API |
| needs | a platform that makes load balancers | an ingress controller installed in the cluster, which itself usually sits behind one LoadBalancer Service |

**5. Controllers, and an important change.** The controller is a separate product. Common ones are Traefik, HAProxy, the F5 NGINX Ingress Controller, Envoy-based ones, and the ones that cloud providers supply. The most widely used one, the community **Ingress NGINX** project (the one behind `ingressClassName: nginx` and a namespace called `ingress-nginx` in many tutorials), was **retired in March 2026**: the Kubernetes project announced it in November 2025 (best-effort maintenance only until March 2026, then no releases, bug fixes or security fixes), and the Steering and Security Response Committees repeated the warning in a statement in January 2026, saying a switch to another solution needs planning because no alternative is a drop-in replacement. Sources: [Ingress NGINX Retirement: What You Need to Know](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/) and [Ingress NGINX: Statement from the Kubernetes Steering and Security Response Committees](https://kubernetes.io/blog/2026/01/29/ingress-nginx-statement/). What this means for this doc: the names `nginx` (the class) and `ingress-nginx` (the namespace, used by the network policy of [section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)) are **placeholders for whichever controller your cluster runs**; the Ingress routing rules, the `rules` and `tls` blocks, are the same for every controller, and that is what this part teaches. Many controllers add their own behaviour through **annotations** (key-value notes on the Ingress, such as a redirect or a rewrite); those differ from controller to controller and are not portable, which is one of the reasons the next step exists.

**6. The Gateway API, in outline.** The Ingress API is described as frozen: it still works and is not going away, but new features go to the **Gateway API**, a newer family of objects that splits the work between roles. A **GatewayClass** names a kind of implementation (like an IngressClass), a **Gateway** is the front door itself (listeners, ports, certificates), owned by the platform team, and an **HTTPRoute** holds the routing rules for one application, owned by the application team, and may reference a Gateway in another namespace. Header matching, traffic weights and redirects are part of the standard objects instead of annotations. Our file `variants/gateway-api-httproute.yaml` is the same rule as our Ingress in that form:

```
 1  apiVersion: gateway.networking.k8s.io/v1
 2  kind: HTTPRoute
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6  spec:
 7    parentRefs:
 8      - name: example-gateway
 9        namespace: gateway-system
10    hostnames:
11      - accounts.example.test
12    rules:
13      - matches:
14          - path:
15              type: PathPrefix
16              value: /
17        backendRefs:
18          - name: accounts-api
19            port: 80
```

**What each part does:** `apiVersion: gateway.networking.k8s.io/v1` and `kind: HTTPRoute` are not core Kubernetes: they come from custom resource definitions that a cluster only has after Gateway API is installed. `parentRefs` (lines 7 to 9) names the Gateway that carries this route; `hostnames` is the host; `rules` has a `matches` block (a `PathPrefix` of `/`) and `backendRefs` naming the Service `accounts-api` and its port 80. **It was not validated**: the offline validator has no schema for a custom resource, and printed `Couldn't find schema for kind HTTPRoute` for both versions tried (the run is in [section 11](10%20services%20and%20ingress_4.md#11-how-the-output-in-this-doc-was-actually-captured)). That is a real limit of this method, recorded as it happened. A Gateway API controller was also not available here.

**7. What the Ingress objects do not do.** An Ingress does not create the controller; it does not open any port by itself; and nothing in it limits who may reach the Services (that is [section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)). If something is wrong, the checks are: is a controller installed and is its class the one named; does the host and path match; does the backend Service exist and have endpoints ([section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)). [Doc 12's method](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) (events, then describe, then logs) applies to each.

### Connecting back

The simple version said an Ingress is a set of rules for one shared front door, followed by a controller. The Ingress file shows the rules and the one word (`ingressClassName`) that names the controller; the stand-in router shows the decisions a controller makes, including the two that surprise people (`/apiary` does not match `/api`; rules belong to a host); the table separates Ingress from a LoadBalancer Service; and the notes on the retirement and the Gateway API say plainly that the controller is the part that changes while the rules stay readable.

---

## 8. TLS at the Ingress: a real certificate, and where encryption ends

### Simple version

HTTPS is HTTP wrapped in encryption, set up with a **certificate** (proof of who the server is, signed by someone the browser trusts) and a **private key** (kept secret by the server). In Kubernetes the usual design is **TLS termination at the front door**: the ingress controller holds the certificate and the key, the browser talks encrypted to the controller, and the controller talks **plain HTTP** to the Pods inside the cluster. The certificate and key are stored in a Secret of a special type, `kubernetes.io/tls`, and the Ingress names it in its `tls` block.

### Real-life example

An armoured van between your house and the bank. The van (HTTPS) protects the money on the public road. At the bank's front door the guards unlock the van and carry the money on trolleys through the corridors inside the building (plain HTTP). The certificate is the van company's licence, which the bank checks at the door.

### Real-world use case

The company wants `https://accounts.example.test` to show the padlock. The Accounts API container knows nothing about certificates: it speaks HTTP on port 8000. One certificate is installed once at the Ingress, covering every Service behind that host, and a certificate manager (outline below) renews it before it expires. When the Pods are replaced, nothing about the certificate changes.

### Technical deep dive — a real certificate and a real handshake

**1. Make a real certificate.** For learning, a **self-signed** certificate is enough: the certificate is signed by its own key, so no outside authority vouches for it (browsers and `curl` will refuse it by default, shown below). The program uses the `cryptography` Python package to make a key pair (an elliptic-curve key), a certificate for the made-up host `accounts.example.test`, valid for two days:

```
 1  # makes a throwaway self-signed certificate for accounts.example.test (a test host name, not a real site)
 2  # usage: python3 tls_cert.py OUTDIR
 3  import sys, datetime
 4  from cryptography import x509
 5  from cryptography.x509.oid import NameOID
 6  from cryptography.hazmat.primitives import hashes, serialization
 7  from cryptography.hazmat.primitives.asymmetric import ec
 8
 9  out = sys.argv[1]
10  key = ec.generate_private_key(ec.SECP256R1())
11  name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "accounts.example.test")])
12  now = datetime.datetime.now(datetime.timezone.utc)
13  cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
14          .serial_number(x509.random_serial_number()).not_valid_before(now).not_valid_after(now + datetime.timedelta(days=2))
15          .add_extension(x509.SubjectAlternativeName([x509.DNSName("accounts.example.test")]), critical=False)
16          .sign(key, hashes.SHA256()))
17  open(f"{out}/tls.crt", "wb").write(cert.public_bytes(serialization.Encoding.PEM))
18  open(f"{out}/tls.key", "wb").write(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
19  print("wrote tls.crt and tls.key (a private key: never commit one, never paste one into a doc)")
20  print("subject      :", cert.subject.rfc4514_string())
21  print("issuer       :", cert.issuer.rfc4514_string(), "(same as subject: self-signed)")
22  print("names (SAN)  :", cert.extensions.get_extension_for_class(x509.SubjectAlternativeName).value.get_values_for_type(x509.DNSName))
23  print("valid until  :", cert.not_valid_after_utc.strftime("%Y-%m-%d %H:%M UTC"))
24  print("fingerprint  :", cert.fingerprint(hashes.SHA256()).hex()[:32] + "...")
```

**What each part does:**

- Lines 3 to 7: imports from the `cryptography` package.
- Lines 9 and 10: the output folder from the command line, and a new private key (the curve `SECP256R1`).
- Lines 11 and 12: the certificate's **name** (`CN=accounts.example.test`) and the current time.
- Lines 13 to 16: build the certificate: the subject and the **issuer** are the same name (that is what self-signed means), the public half of the key goes in, a random serial number, valid from now for two days, and a `SubjectAlternativeName` extension listing the host name (modern clients check this list, not the `CN`); then `.sign(key, ...)` signs it with the private key.
- Lines 17 and 18: write the certificate (`tls.crt`) and the private key (`tls.key`) as PEM files (a text format with `-----BEGIN ...-----` lines). The key is written **without a password**, which is how a Secret holds it.
- Lines 19 to 24: print what the certificate says, but **never the key**.

```
wrote tls.crt and tls.key (a private key: never commit one, never paste one into a doc)
subject      : CN=accounts.example.test
issuer       : CN=accounts.example.test (same as subject: self-signed)
names (SAN)  : ['accounts.example.test']
valid until  : 2026-12-29 12:03 UTC
fingerprint  : 19aa0aea9ade2cfbade75c8cf6386e12...
```

**How to read this output:** the files `tls.crt` and `tls.key` were written (the line warns that a private key is never to be committed or pasted). `subject` and `issuer` are both `CN=accounts.example.test`, with the comment that this is self-signed. `names (SAN)` lists the one host name. `valid until` is two days after the run (2026-12-29 here). `fingerprint` is a hash of the certificate, shortened; it changes on every run because a new key is made each time. These files live in a scratch folder and are not part of the repo.

**2. Put them in a Secret.** The Ingress's `secretName` points to a Secret of type `kubernetes.io/tls` with exactly two keys, `tls.crt` and `tls.key`. The documented command to create one from the two files is `kubectl create secret tls accounts-tls --cert=tls.crt --key=tls.key -n accounts-dev` (not run here). Underneath, the object stores both files **base64-encoded**, which is *encoding, not encryption* ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) proves this with real Python). The next program builds that object from the throwaway certificate, writes it outside the repo, validates it offline, and prints only its shape:

```
 1  # builds the Secret that an Ingress names in spec.tls[].secretName, from the throwaway certificate of tls_cert.py,
 2  # writes it to a file OUTSIDE the repo, and prints only the shape (the key is never printed).
 3  # usage: python3 tls_secret_shape.py CERTDIR OUTFILE
 4  import base64, sys, yaml
 5  d, out = sys.argv[1], sys.argv[2]
 6  crt = open(f"{d}/tls.crt", "rb").read(); key = open(f"{d}/tls.key", "rb").read()
 7  secret = {"apiVersion": "v1", "kind": "Secret", "metadata": {"name": "accounts-tls", "namespace": "accounts-dev"},
 8            "type": "kubernetes.io/tls",
 9            "data": {"tls.crt": base64.b64encode(crt).decode(), "tls.key": base64.b64encode(key).decode()}}
10  yaml.safe_dump(secret, open(out, "w"), sort_keys=False)
11  print("type        :", secret["type"])
12  print("data keys   :", list(secret["data"]))
13  print("tls.crt     :", secret["data"]["tls.crt"][:36] + "...  (decodes to a PEM text starting:", repr(crt.decode().splitlines()[0]) + ")")
14  print("tls.key     : <" + str(len(secret["data"]["tls.key"])) + " characters of base64, not printed>")
```

**What each part does:** lines 5 and 6 read the two files; lines 7 to 9 build the Secret as a dictionary: `type: kubernetes.io/tls` and `data` with the two keys, each value base64 of the file; line 10 writes the YAML; lines 11 to 14 print the type, the key names, the first characters of the encoded certificate (which decode to the PEM header) and only the **length** of the encoded key.

```
type        : kubernetes.io/tls
data keys   : ['tls.crt', 'tls.key']
tls.crt     : LS0tLS1CRUdJTiBDRVJUSUZJQ0FURS0tLS0t...  (decodes to a PEM text starting: '-----BEGIN CERTIFICATE-----')
tls.key     : <324 characters of base64, not printed>
$ kubernetes-validate --strict -k 1.34 accounts-tls.yaml
INFO accounts-tls.yaml passed for resource secret/accounts-tls against version 1.34
```

**How to read this output:** the type is `kubernetes.io/tls`, the data keys are `tls.crt` and `tls.key`, the encoded certificate starts with `LS0tLS1CRUdJTiBDRVJUSUZJQ0FURS0tLS0t`, which is the base64 spelling of `-----BEGIN CERTIFICATE-----`, and the key is 324 characters of base64 that were not printed. The last line is the offline validation: the **shape** of the Secret passes the real schema for Kubernetes 1.34. **What this does not prove:** the validator checks types and field names, not that the key matches the certificate; only a controller loading it would find that out.

**3. Where encryption ends: a real HTTPS handshake.** The stand-in router of [section 7](#7-ingress-and-ingress-controllers-host-and-path-routing-tls) can wrap its port in TLS when it is given the two files. It was started with the throwaway certificate, and `curl` was used with `--resolve` (to map the host name to `127.0.0.1` without editing any file) and `--noproxy '*'` (this machine sends outgoing web traffic through a proxy; a local test must not):

```
$ docker run -d --name d10-router --network d10-net -p 127.0.0.1:21002:8443 -v $PWD/rules.json:/rules.json:ro -v $PWD/tls:/tls:ro d10-router:1 /rules.json /tls/tls.crt /tls/tls.key
$ curl -s --resolve accounts.example.test:21002:127.0.0.1 --cacert tls/tls.crt https://accounts.example.test:21002/api/accounts/7
hello from accounts-api | path=/api/accounts/7 | host=accounts.example.test:21002 | x-forwarded-proto=https | x-forwarded-for=172.19.0.1
$ curl -sS --resolve accounts.example.test:21002:127.0.0.1 https://accounts.example.test:21002/     (no --cacert: not trusted)
curl: (60) SSL certificate problem: self-signed certificate
More details here: https://curl.se/docs/sslcerts.html

curl failed to verify the legitimacy of the server and therefore could not
$ curl -sk --resolve ... https://accounts.example.test:21002/     (-k: skip the check, the data still travels encrypted)
hello from web | path=/ | host=accounts.example.test:21002 | x-forwarded-proto=https | x-forwarded-for=172.19.0.1
$ curl -sv ... --cacert tls/tls.crt ... | grep -E "SSL connection|subject:|issuer:|verify"
* TLSv1.3 (IN), TLS handshake, CERT verify (15):
* SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / [blank] / id-ecPublicKey
*  subject: CN=accounts.example.test
*  issuer: CN=accounts.example.test
*  SSL certificate verify ok.
$ curl -sS -m 5 http://127.0.0.1:21002/     (plain http to the https port)
curl: (52) Empty reply from server
```

**How to read this output:** (1) with `--cacert tls/tls.crt` (`curl` is told to trust this one certificate) the request succeeds and `accounts-api` answers, and the line it echoes ends `x-forwarded-proto=https`: **the backend saw plain HTTP, with a header telling it the original request was HTTPS**. The backend container has no certificate at all. (2) Without `--cacert`: `curl: (60) SSL certificate problem: self-signed certificate`. The browser or client refuses a certificate that no trusted authority signed, which is the correct behaviour. (3) With `-k` (skip the check) the request goes through: the data was still encrypted on the way, but `curl` no longer verified **who** it was talking to, which defeats half of the point (never use `-k` in a script that talks to a real service). (4) The verbose handshake lines show `TLSv1.3` with the cipher `TLS_AES_256_GCM_SHA384`, the `subject` and `issuer` both `CN=accounts.example.test`, and `SSL certificate verify ok.` because the trust was given. (5) Plain HTTP sent to the HTTPS port gets `Empty reply from server`: the server expected a TLS handshake and got ordinary text.

**4. The options for the last hop.**

| name | what it does | where it is set |
|---|---|---|
| **edge termination** (the default design, shown here) | TLS ends at the controller; plain HTTP to the Pods | `tls` block of the Ingress |
| **passthrough** | the controller forwards the encrypted bytes unopened; the Pod holds the certificate; the controller cannot route by path | a controller-specific setting |
| **re-encryption** | TLS ends at the controller, which opens a **new** TLS connection to the Pod | a controller-specific setting |

The cost of edge termination is that traffic between the controller and the Pods is readable by anything that can watch the cluster network. A **service mesh** (a small proxy next to every Pod, a pattern that comes up with microservices, [doc 06](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery)) can encrypt Pod-to-Pod traffic as well; it is not covered in this series. For a first cluster, edge termination plus network policies ([section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)) is the normal start.

**5. Who gets the real certificate?** A browser trusts a certificate signed by a public certificate authority. The common free one is **Let's Encrypt**, and the usual Kubernetes tool that obtains and renews such certificates and writes them into the `accounts-tls` Secret by itself is **cert-manager**. Both are described here in words only: nothing of them was run, because it needs a public domain name and the internet. For `accounts.example.test`, which can never be public, a company would use an internal certificate authority.

### Connecting back

The simple version said TLS usually ends at the front door, with the key held in a special Secret. The certificate program made a real certificate; the Secret program showed the exact shape that the Ingress's `secretName` points to; and the `curl` run showed the three facts that matter: the backend saw plain HTTP with an `https` header, a self-signed certificate is refused until it is trusted, and `-k` throws away the check that makes TLS worth having.
