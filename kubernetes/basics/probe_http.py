# does what the kubelet does for an httpGet probe: one GET request, a timeout, and a verdict.
# rule (from the kubernetes documentation): any status from 200 to 399 is success, anything else is failure.
# usage: python3 probe_http.py URL [timeout_seconds]   (the default timeout of a probe is 1 second)
import sys, time, urllib.request, urllib.error, socket

url = sys.argv[1]
timeout = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
start = time.time()
try:
    with urllib.request.urlopen(url, timeout=timeout) as r:
        code = r.status
except urllib.error.HTTPError as e:
    code = e.code
except (urllib.error.URLError, socket.timeout, ConnectionError, TimeoutError) as e:
    reason = getattr(e, "reason", e)
    kind = "timeout" if "timed out" in str(reason) else "connection error"
    print(f"probe {url}: FAILURE ({kind}: {reason}) after {time.time()-start:.1f}s")
    sys.exit(1)
verdict = "SUCCESS" if 200 <= code < 400 else "FAILURE"
print(f"probe {url}: {verdict} (HTTP {code}) after {time.time()-start:.1f}s")
sys.exit(0 if verdict == "SUCCESS" else 1)
