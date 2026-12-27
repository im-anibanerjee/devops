# a tiny server that answers after 3 seconds, to show what a probe timeout looks like. stop it with kill.
import http.server, time
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        time.sleep(3)
        try:
            self.send_response(200); self.end_headers(); self.wfile.write(b"late")
        except BrokenPipeError:
            pass   # the prober gave up before the answer was ready
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", 20902), H).serve_forever()
