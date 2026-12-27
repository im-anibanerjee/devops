# a tiny stand-in for an ingress controller: it reads Ingress rules (as JSON) and routes by host and path.
# it is NOT nginx and NOT a real ingress controller. it shows the decisions a controller makes.
# usage: python3 mini_ingress.py rules.json [cert.pem key.pem]
import http.server, http.client, json, ssl, sys, socketserver

ING = json.load(open(sys.argv[1]))
RULES = ING["spec"]["rules"]
TLS = len(sys.argv) == 4

def prefix_match(rule_path, req_path):
    # Prefix compares whole path elements: /api matches /api and /api/x, not /apiary
    if rule_path == "/":
        return True
    a = rule_path.rstrip("/").split("/")
    b = req_path.split("?")[0].rstrip("/").split("/")
    return b[:len(a)] == a

def route(host, path):
    host = (host or "").split(":")[0]
    for r in RULES:
        if r["host"] != host:
            continue
        best = None
        for p in r["http"]["paths"]:
            ok = (path.split("?")[0] == p["path"]) if p["pathType"] == "Exact" else prefix_match(p["path"], path)
            if not ok:
                continue
            # Exact beats Prefix, then the longest path wins
            score = (p["pathType"] == "Exact", len(p["path"]))
            if best is None or score > best[0]:
                best = (score, p)
        if best:
            b = best[1]["backend"]["service"]
            return b["name"], b["port"]["number"], best[1]["path"], best[1]["pathType"]
    return None

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        host = self.headers.get("Host")
        hit = route(host, self.path)
        if not hit:
            body = b"404 no rule for this host and path (the default backend answers)\n"
            self.send_response(404); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
            print(f"{host} {self.path} -> 404", flush=True)
            return
        svc, port, rpath, ptype = hit
        print(f"{host} {self.path} -> rule {ptype} {rpath} -> service {svc}:{port}", flush=True)
        c = http.client.HTTPConnection(svc, port, timeout=5)
        c.request("GET", self.path, headers={"Host": host, "X-Forwarded-Proto": "https" if TLS else "http",
                                             "X-Forwarded-For": self.client_address[0]})
        r = c.getresponse(); body = r.read()
        self.send_response(r.status); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass

class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True

srv = S(("0.0.0.0", 8443 if TLS else 8080), H)
if TLS:
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(sys.argv[2], sys.argv[3])
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
print("router ready, tls:", TLS, flush=True)
srv.serve_forever()
