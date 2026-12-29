# 09 — The commands behind the microservices docs, part 6 of 6: every helper file in full, how the output was captured, and the questions

Parts 1 to 5 took the commands apart. This last part has three jobs. It prints **every helper file** of the doc in full, with line numbers and an explanation of every line, so that the doc can be followed from the page alone ([section 13](#13-every-helper-file-in-full)). It says exactly what was run for real, what was a stand-in and what was not run at all ([section 14](#14-how-the-output-was-captured-real-runs-labelled-samples-surprises)). And it gives the interview questions and the practice file ([section 15](#15-interview-questions-and-the-practice-file)).

**Common questions about this part, and where each one is answered:**

- What do the seven helper files contain, line by line? → [section 13](#13-every-helper-file-in-full)
- Which commands were run for real, which were not run, and what surprised me? → [section 14](#14-how-the-output-was-captured-real-runs-labelled-samples-surprises)
- What would an interviewer ask about these commands, and what is a good short answer? → [section 15](#15-interview-questions-and-the-practice-file)
- Where are the practice questions, and how do I run them? → [section 15](#15-interview-questions-and-the-practice-file)

---

## 13. Every helper file in full

### Simple version

Everything the runs needed beyond the four services of [doc 08](08%20microservices%20in%20practice_1.md) is seven small files. They are printed here in full, with line numbers, and each line is explained. If you type them in, in a folder of your own called `microservices/commands/`, every command of this doc works on your machine as it did here.

### Real-life example

The list of tools printed at the back of a handbook: the chapters say "use the small test server", and the back pages show exactly how that server is built, so that you can build it without asking anyone.

### Real-world use case

A runbook that points to a file in a repository breaks when the file moves. A runbook that prints the file inside it does not. That is why the series prints every file ([doc 06 section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full), [doc 04 section 12](04%20docker%20compose_5.md#12-every-helper-file-of-this-doc-in-full) and [doc 08 section 9](08%20microservices%20in%20practice_5.md#9-every-helper-file-of-this-doc-in-full) do the same for theirs). Small helper scripts like these (wait for a URL, time a call, gather the logs of one request) are what real teams keep in a `scripts/` folder.

### Technical deep dive

**1. `commands/compose.d09.yaml`: the override for the machine of the series.** It is used only because the shared test machine needs its own image names and ports ([section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)). On your machine you do not need it; run `docker compose up -d` with the files of [doc 08](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file).

```
 1  # override used only on the shared test machine: its own image names, its own host ports, and one extra published port
 2  # run: docker compose -p d09-accounts -f compose.yaml -f compose.offline.yaml -f compose.d09.yaml up -d --build
 3  services:
 4    accounts:
 5      image: d09-accounts:1
 6    notifications:
 7      image: d09-notifications:1
 8      # published only for the signing demo, in doc 08 this service has no port on the host
 9      ports: ["127.0.0.1:20901:8000"]
10    transfers:
11      image: d09-transfers:1
12    gateway:
13      image: d09-gateway:1
14      # replace the port list of the base file instead of adding to it
15      ports: !override ["127.0.0.1:20900:8000"]
```

**What each line does:**

- Lines 1 and 2 are comments: why the file exists, and the full command that uses it (`-p` is the project name, each `-f` adds a Compose file, later files override earlier ones).
- Line 3, `services:`, starts the list of services; only the settings that differ from the base file are written.
- Lines 4 and 5: the accounts service gets the image name `d09-accounts:1`, so that it does not touch the images of doc 08.
- Lines 6 to 9: the same for notifications (6 and 7), plus `ports: ["127.0.0.1:20901:8000"]` (9): publish container port 8000 on port 20901 of this computer only. Line 8 is a comment. In doc 08 this service has no port on the host; it is published here so that a signed request can be sent from the host ([section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl)).
- Lines 10 and 11: the image name of the transfers service.
- Lines 12 to 15: the gateway: its image name (13), and a port list (15) that begins with `!override`. Without `!override` Compose would add this port to the list of the base file; with it, the list is replaced, so only 20900 is published. Line 14 is a comment that says so.

**2. `commands/echo_server.py`: the test server for the `curl` runs.** Start it with `python3 echo_server.py 20902` ([section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer), [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)).

```
 1  # a tiny test server for the curl demonstrations: it answers every method and describes the request it got
 2  # usage: python3 echo_server.py 20902
 3  import json
 4  import sys
 5  import threading
 6  import time
 7  from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
 8
 9  PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 20902
10  calls = {"flaky": 0}
11  lock = threading.Lock()
12
13
14  class Handler(BaseHTTPRequestHandler):
15      protocol_version = "HTTP/1.1"
16
17      def log_message(self, fmt, *args):
18          pass
19
20      def reply(self, status, payload, headers=None):
21          body = json.dumps(payload).encode()
22          self.send_response(status)
23          self.send_header("Content-Type", "application/json")
24          self.send_header("Content-Length", str(len(body)))
25          for key, value in (headers or {}).items():
26              self.send_header(key, value)
27          self.end_headers()
28          if self.command != "HEAD":
29              self.wfile.write(body)
30
31      def handle_any(self):
32          length = int(self.headers.get("Content-Length") or 0)
33          body = self.rfile.read(length) if length else b""
34          path = self.path
35          if path.startswith("/status/"):
36              code = int(path.split("/")[2])
37              return self.reply(code, {"status": code})
38          if path.startswith("/slow/"):
39              time.sleep(float(path.split("/")[2]))
40              return self.reply(200, {"slept_seconds": path.split("/")[2]})
41          if path == "/reset":
42              calls["flaky"] = 0
43              return self.reply(200, {"reset": True})
44          if path == "/flaky":
45              with lock:
46                  calls["flaky"] += 1
47                  n = calls["flaky"]
48              if n % 3 != 0:
49                  return self.reply(503, {"error": "try again", "call": n}, {"Retry-After": "1"})
50              return self.reply(200, {"ok": True, "call": n})
51          if path == "/secret":
52              if self.headers.get("Authorization") == "Basic ZGVtbzptYWRlLXVwLXBhc3M=":
53                  return self.reply(200, {"secret": "a made-up secret"})
54              return self.reply(401, {"error": "login needed"}, {"WWW-Authenticate": 'Basic realm="demo"'})
55          seen = {k.lower(): v for k, v in self.headers.items() if k.lower() in ("content-type", "x-demo", "authorization", "user-agent", "accept")}
56          self.reply(200, {"method": self.command, "path": path, "body_bytes": len(body), "body": body.decode(errors="replace"), "headers": seen})
57
58      do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = handle_any
59
60
61  if __name__ == "__main__":
62      ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
```

**What each line does:**

- Lines 1 and 2: what it is and how to start it. Lines 3 to 7 import only the standard library: `json`, `sys` (for the port argument), `threading` (a lock), `time` (for the slow route) and the web server classes.
- Line 9: the port is the first command-line argument, or 20902.
- Lines 10 and 11: `calls` counts how often `/flaky` was called; the `lock` stops two threads from changing the counter at the same moment.
- Lines 14 and 15: the handler class; `HTTP/1.1` lets a connection be reused.
- Lines 17 and 18: switch off the server's own access log, so that nothing is printed.
- Lines 20 to 29: `reply` sends a JSON answer: it encodes the payload (21), sends the status (22), the two headers a client needs (23 and 24), any extra headers (25 and 26), ends the header block (27) and writes the body unless the method is `HEAD` (28 and 29), because a `HEAD` answer has no body.
- Lines 31 to 34: the common code for every method: read the body of the request, as many bytes as `Content-Length` says (32 and 33), and take the path (34).
- Lines 35 to 37: `/status/N` answers with status N; the routes used in [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries).
- Lines 38 to 40: `/slow/N` sleeps N seconds before answering; the route used for `--max-time`.
- Lines 41 to 43: `/reset` sets the `/flaky` counter back to 0.
- Lines 44 to 50: `/flaky` counts the call (45 to 47) and answers `503` with a `Retry-After: 1` header for two calls out of three, and `200` for every third call (48 to 50): the route used for `--retry`.
- Lines 51 to 54: `/secret` answers `200` only when the header `Authorization` is the Basic login `demo:made-up-pass` (that string is its base64 form), otherwise `401` with a `WWW-Authenticate` header.
- Lines 55 and 56: any other path: collect the few request headers of interest (55) and answer with the method, the path, the number of body bytes, the body and those headers (56). This is what the `curl` runs of [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer) print.
- Line 58: use the same function for `GET`, `POST`, `PUT`, `PATCH`, `DELETE` and `HEAD`.
- Lines 61 and 62: start the server on `127.0.0.1` only (not reachable from other machines), with one thread per request (`ThreadingHTTPServer`), so that the slow route does not block the others.

**3. `commands/loadtest.py`: the load and latency tool.** Run it with `python3 loadtest.py URL -n 200 -c 10` ([section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)).

```
 1  # a tiny load and latency tool: n requests, c at a time, then a summary with percentiles
 2  # usage: python3 loadtest.py URL [-n 200] [-c 10] [-H "Name: value"] [--timeout 5]
 3  import argparse
 4  import math
 5  import time
 6  import urllib.error
 7  import urllib.request
 8  from collections import Counter
 9  from concurrent.futures import ThreadPoolExecutor
10
11
12  def one(url, headers, timeout):
13      start = time.perf_counter()
14      try:
15          request = urllib.request.Request(url, headers=headers)
16          with urllib.request.urlopen(request, timeout=timeout) as response:
17              response.read()
18              status = str(response.status)
19      except urllib.error.HTTPError as error:
20          status = str(error.code)
21      except Exception as error:
22          status = type(error).__name__
23      return status, (time.perf_counter() - start) * 1000
24
25
26  def percentile(sorted_values, p):
27      rank = math.ceil(p / 100 * len(sorted_values))
28      return sorted_values[max(rank, 1) - 1]
29
30
31  def main():
32      parser = argparse.ArgumentParser()
33      parser.add_argument("url")
34      parser.add_argument("-n", type=int, default=200)
35      parser.add_argument("-c", type=int, default=10)
36      parser.add_argument("-H", action="append", default=[])
37      parser.add_argument("--timeout", type=float, default=5)
38      args = parser.parse_args()
39      headers = dict(h.split(": ", 1) for h in args.H)
40      started = time.perf_counter()
41      with ThreadPoolExecutor(max_workers=args.c) as pool:
42          results = list(pool.map(lambda _: one(args.url, headers, args.timeout), range(args.n)))
43      wall = time.perf_counter() - started
44      times = sorted(ms for _, ms in results)
45      statuses = Counter(status for status, _ in results)
46      print(f"url          {args.url}")
47      print(f"requests     {args.n}   concurrency {args.c}")
48      print(f"wall time    {wall:.2f} s   throughput {args.n / wall:.1f} requests/s")
49      print("statuses     " + "  ".join(f"{k}:{v}" for k, v in sorted(statuses.items())))
50      print(f"latency ms   min {times[0]:.1f}  avg {sum(times) / len(times):.1f}  p50 {percentile(times, 50):.1f}  p95 {percentile(times, 95):.1f}  p99 {percentile(times, 99):.1f}  max {times[-1]:.1f}")
51
52
53  if __name__ == "__main__":
54      main()
```

**What each line does:**

- Lines 1 and 2: what it does and the usage. Lines 3 to 9: standard-library imports: `argparse` (the options), `math` (for `ceil`), `time`, `urllib` (the HTTP client), `Counter` (to count statuses) and `ThreadPoolExecutor` (the workers).
- Lines 12 to 23: `one` makes one request and returns its status and its time in milliseconds. It notes the start time (13), builds the request with the headers (15), sends it and reads the whole body (16 and 17) and keeps the status as text (18). An HTTP error status such as 404 or 503 raises `HTTPError`; it is turned into its status number (19 and 20). Any other failure (a timeout, a refused connection) becomes the name of the exception, for example `TimeoutError` (21 and 22), so it is counted instead of stopping the run. The time is the difference of two clock readings times 1000 (23).
- Lines 26 to 28: `percentile` is the nearest-rank rule: the position is `p/100 × N` rounded up (27), the value at that position is returned (28; the `- 1` turns a position into a list index, and `max(rank, 1)` stops p0 from asking for position 0).
- Lines 31 to 38: the options: the URL, `-n` (default 200), `-c` (default 10), `-H` which may be repeated (`action="append"`) and `--timeout` (default 5 seconds).
- Line 39: turn each `"Name: value"` text into a dictionary entry, splitting at the first `": "`.
- Lines 40 to 43: start the clock, create a pool of `c` threads and run `one` N times, `c` at a time; `pool.map` keeps the order and `list` waits for all of them; then stop the clock.
- Lines 44 and 45: sort the times; count the statuses.
- Lines 46 to 50: print the settings, the wall time and throughput, the statuses, and the latency line with min, average, p50, p95, p99 and max.
- Lines 53 and 54: run `main` when the file is started as a script.

**4. `commands/wait_healthy.sh`: wait until a URL answers.** Run it with `wait_healthy.sh URL 30` ([section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)).

```
 1  #!/bin/sh
 2  # wait until a url answers with a 2xx status, or give up after a number of seconds
 3  # usage: wait_healthy.sh URL [SECONDS]
 4  url="$1"
 5  limit="${2:-30}"
 6  waited=0
 7  until curl -fsS --max-time 2 -o /dev/null "$url" 2>/dev/null; do
 8    waited=$((waited + 1))
 9    if [ "$waited" -ge "$limit" ]; then
10      echo "not healthy after $limit s: $url"
11      exit 1
12    fi
13    sleep 1
14  done
15  echo "healthy after $waited s: $url"
```

**What each line does:**

- Line 1 names the shell. Lines 2 and 3: what it does and the usage.
- Lines 4 and 5: the first argument is the URL; the second is the limit in seconds, 30 if absent (`${2:-30}`). Line 6: a counter of seconds waited.
- Line 7: `until COMMAND; do ... done` repeats the loop body as long as the command **fails**. The command is `curl -fsS --max-time 2 -o /dev/null "$url"`: `-f` turns a bad status into a failure, `--max-time 2` stops a hanging call, the body is thrown away, and `2>/dev/null` hides curl's error text.
- Lines 8 to 12: one more second has passed (8); if the limit is reached (9), print the failure message (10) and leave with exit code 1 (11).
- Line 13: wait one second before the next try.
- Line 15: reached only when `curl` succeeded: print how many seconds it took.

**5. `commands/trace.sh`: every log line of one request id.** Run it with `trace.sh d09-trace-0001` ([section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services)).

```
1  #!/bin/sh
2  # show every log line of one correlation id from all services of a compose project, in time order, then a count per service
3  # usage: trace.sh CORRELATION_ID [PROJECT]
4  id="$1"
5  project="${2:-d09-accounts}"
6  lines=$(docker compose -p "$project" logs --no-log-prefix 2>/dev/null | grep "cid=$id" | sort)
7  echo "$lines"
8  echo "--- lines per service"
9  echo "$lines" | sed -E 's/.* service=([a-z]+) .*/\1/' | sort | uniq -c | sort -rn
```

**What each line does:**

- Lines 1 to 3: the shell, what it does, the usage.
- Lines 4 and 5: the id is the first argument; the Compose project name is the second, `d09-accounts` by default (change it for your own project).
- Line 6: collect the lines: all logs of the project without the service prefix (the stderr of Compose is hidden), keep the lines that contain `cid=` and the id, sort them by their start (the time). The result is kept in the variable `lines`.
- Line 7: print the lines (quoted, so that the line breaks stay).
- Line 8: a separator line.
- Line 9: cut each line down to its service name with `sed`, sort, count equal names with `uniq -c` and list the largest count first.

**6. `commands/listening.py`: the listening ports of a container.** Run it with `docker compose exec -T SERVICE python3 - < listening.py` ([section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)); it exists because `ss` and `netstat` are not installed in the images.

```
 1  # list the tcp ports a container listens on, by reading the kernel table: the same facts that ss -ltn prints
 2  # usage inside a container: python3 - < listening.py
 3  import socket
 4
 5
 6  def listening(path, ipv6=False):
 7      found = []
 8      try:
 9          lines = open(path).read().splitlines()[1:]
10      except FileNotFoundError:
11          return found
12      for line in lines:
13          fields = line.split()
14          address, port = fields[1].split(":")
15          if fields[3] != "0A":
16              continue
17          if ipv6:
18              shown = "::" if set(address) == {"0"} else address
19          else:
20              shown = socket.inet_ntoa(bytes.fromhex(address)[::-1])
21          found.append((shown, int(port, 16)))
22      return found
23
24
25  for ip, port in listening("/proc/net/tcp") + listening("/proc/net/tcp6", ipv6=True):
26      print(f"LISTEN  {ip}:{port}")
```

**What each line does:**

- Lines 1 and 2: what it does and how to run it (`python3 -` reads the program from standard input, and `<` feeds the file from the host).
- Line 3: `socket` is imported only to turn a packed address into text.
- Lines 6 to 22: `listening(path, ipv6)` reads one of the kernel's tables of TCP sockets, `/proc/net/tcp` (IPv4) or `/proc/net/tcp6`. It skips the header line (9), and returns an empty list if the file does not exist (10 and 11).
- Lines 12 to 16: for each socket line, split the fields (13), split the local address field at the colon into an address and a port (14) and skip every socket whose state field is not `0A`, which is the code for `LISTEN` (15 and 16).
- Lines 17 to 21: turn the address into text. In the IPv6 table an address of all zeros is shown as `::` (18); in the IPv4 table the address is 8 hex digits in the byte order of the machine, so the bytes are reversed (`[::-1]`) and `inet_ntoa` makes the dotted form (20). The port is hex, so `int(port, 16)` turns it into a number (21).
- Lines 25 and 26: for every listening socket of both tables, print one `LISTEN ip:port` line.

**7. `commands/sign_and_send.sh`: sign a webhook and post it.** Run it with `sign_and_send.sh '{"id":"x"}'` ([section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl)).

```
 1  #!/bin/sh
 2  # sign a webhook body with the shared secret and post it to the notifications service
 3  # usage: sign_and_send.sh BODY [SECRET] [TIMESTAMP]
 4  body="$1"
 5  secret="${2:-whsec-made-up-test-value}"
 6  ts="${3:-$(date +%s)}"
 7  sig=$(printf '%s.%s' "$ts" "$body" | openssl dgst -sha256 -hmac "$secret" -r | cut -d' ' -f1)
 8  curl -sS -w '  [%{http_code}]\n' -X POST http://127.0.0.1:20901/events \
 9    -H "Content-Type: application/json" \
10    -H "X-Webhook-Timestamp: $ts" \
11    -H "X-Webhook-Signature: sha256=$sig" \
12    --data-binary "$body"
```

**What each line does:**

- Lines 1 to 3: the shell, what it does, the usage: the body, then an optional secret and an optional timestamp.
- Line 4: the body is the first argument. Line 5: the secret is the second argument or the made-up test value `whsec-made-up-test-value`. Line 6: the timestamp is the third argument or the present time in seconds (`date +%s`); passing a number makes it possible to test an old timestamp.
- Line 7: the signature: print timestamp, a dot and the body with `printf` (no newline), compute the HMAC-SHA256 with `openssl dgst -sha256 -hmac`, `-r` for the plain format, and keep only the first word, the digest ([section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl)).
- Lines 8 to 12: the `curl` call: `-sS` quiet but with errors, `-w '  [%{http_code}]\n'` prints the status after the body, `-X POST` to the published port of the notifications service, the three headers (`Content-Type`, the timestamp and the signature with its `sha256=` prefix) and `--data-binary "$body"`, which sends the body byte for byte.

**8. Files made inside the runs.** Two more files appear only in single commands and are shown where they are used: the small JSON files written in [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) and [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer) with `printf`, and the follower output file of [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services). They are shown in full next to the command that writes them. The base Compose project of doc 08 is not repeated here: it is listed in [doc 08 section 9](08%20microservices%20in%20practice_5.md#9-every-helper-file-of-this-doc-in-full).

### Connecting back

The simple version said seven small files make every command of the doc work on your machine. They are all here: one override, one test server, one load tool, three small helpers for waiting, tracing and signing, and one port lister. The handbook story fits: the chapters used the tools, and the back pages show how to build each one. The next section says exactly what was real in the runs.

---

## 14. How the output was captured: real runs, labelled samples, surprises

### Simple version

Everything in this doc was run on one machine, in a cloud workspace, and the output on the page was pasted from those runs. A few tools were not available, and the doc says so each time and shows no output for them. This section is the full list.

### Real-life example

The notes on the back of a lab report: which instruments were used, which readings were taken by hand, which measurement was not done because the instrument was missing.

### Real-world use case

When a teammate follows a runbook and a number differs, the first question is "was this run, or copied?". A page that answers it in advance saves a conversation, and a reader who knows what is not proven reads the rest more carefully.

### Technical deep dive

**1. The machine and the tools.** Docker 29.10.2 with Docker Compose v5.8.1; `curl` 8.5.0, `jq` 1.7, OpenSSL 3.0.13 and Python 3.13 on the host. The four service images contain only Python of these tools ([section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)). The machine has 2 CPU cores that were shared with the services, the load tool and everything else, so the timings in [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer), [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) and [section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99) describe this machine on this day only.

**2. Real runs.** Everything in the doc that shows output was run for real: all the `curl` commands against the test server and the four services; `jq` and `python3 -m json.tool`; every `docker compose`, `docker inspect`, `docker network inspect` and `docker logs` command; `openssl dgst`, `openssl rand` and `openssl base64`; the three helper scripts and the load tool; the name and port checks with Python. The run files are in the doc's own folder `docs/09/runs/`; each starts with a comment line that says what it shows. Everything created in the engine started with `d09-` (images `d09-gateway:1`, `d09-accounts:1`, `d09-transfers:1`, `d09-notifications:1`, containers `d09-accounts-*-1`, the network `d09-accounts_backend` and three volumes) and all of it was removed at the end.

**3. The services are the ones of doc 08, rebuilt.** The four images were built again from the same files as [doc 08](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file), with the stand-in base image `pybase:2` for `python:3.13-slim` and the offline Dockerfile with the wheels folder, because no package index could be reached for the build ([doc 08 section 9](08%20microservices%20in%20practice_5.md#9-every-helper-file-of-this-doc-in-full)). Only the image names, the host ports and the extra port 20901 of the notifications service differ ([section 13](#13-every-helper-file-in-full), file 1). The behaviour is the same code.

**4. Not installed, not run.** `nslookup`, `dig`, `ss` and `netstat` are not installed on the host or in the images. The doc lists their flags and shows **no output** for them, and says so in [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open). The flags of `ss` were checked against its manual page, [ss(8) on man7.org](https://man7.org/linux/man-pages/man8/ss.8.html), through a search excerpt only; I did not read the whole page. The lines for `nslookup`, `dig` and `netstat` come from my knowledge of those tools and were not checked against a fetched page. In their place the doc ran `docker network inspect`, `getent hosts`, a Python lookup, `nc -z`, a Python connect test and `listening.py`, which answer the same questions. Also not run: any load tool other than the one in [section 13](#13-every-helper-file-in-full) (`ab`, `wrk`, `hey`, `k6`, `locust`) and any tracing system (Jaeger, Zipkin); they are only named.

**5. Not used.** No registry, no internet host and no package index was contacted by any command of this doc; the `curl` runs go to `127.0.0.1` only.

**6. Small edits to outputs.** Only these: a few run files hold the output of several commands side by side; lines of long outputs were cut with `cut` or `head` inside the command itself, never afterwards by hand; the comment line above a command in a run file is my own wording. One comment in `m3_failure.txt` was reworded after the breaker log showed that no breaker had been involved in that call. Private values are made up: the API key `key-made-up-test-value`, the webhook secret `whsec-made-up-test-value`, and the login `demo:made-up-pass`.

**7. What did not go as expected (kept on purpose).**

- `curl --retry 3 -o /dev/null` failed with exit code 23 on the first retry, while the same call with a shell redirect worked ([section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)). I report it as observed with this `curl` version and do not know the cause.
- A paused service showed `unhealthy` with a failing streak of 0 in `docker inspect` ([section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)); I did not look into why the two numbers disagree.
- The load test of a paused service returned `503`, not the `504` of the earlier single call: the circuit breaker had opened in the middle of the run, which the gateway's log proved ([section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)).

**8. Pending links.** The doc links back to docs 03 to 08 and forward to the Kubernetes docs ([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), [doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)); links to docs that are not written yet resolve from their manifests and are counted as pending by the checker.

### Connecting back

The simple version said the output was pasted from real runs and that missing tools are named. The list shows that: four tools not run, one stand-in image, one kind of service rebuilt, and three surprises kept. The lab-report story fits: instruments, hand readings, and the measurement not taken.

---

## 15. Interview questions, and the practice file

### Simple version

These are the questions an interviewer asks about the everyday tools of microservice work. Each has a plain answer, a technical answer and a link to the section where the command was run. After them comes the practice file with eight solved questions.

### Real-life example

A driving test has a written part and a road part. The questions below are the written part; the practice file is the road part, because it makes you run the commands and compare with the output.

### Real-world use case

Interviews for backend, DevOps and platform roles often start with "a call to a service fails, what do you do?". An answer that names the command, says what each flag does and says what the exit code means is rated well above "I check the logs".

### Technical deep dive

**1. What does `curl -sS -o /dev/null -w '%{http_code}\n' URL` do?** Plain: it makes the call, shows nothing of the answer and prints only the status number. Technical: `-s` removes the progress meter, `-S` brings errors back, `-o /dev/null` discards the body, `-w` prints a format after the transfer with variables such as `%{http_code}` and `%{time_total}`. → [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer).

**2. Why does `curl` return exit code 0 for a 404, and how do you change it?** Plain: because for `curl` the call itself worked; the server answered. Technical: an HTTP error status is not a transfer failure; `-f` (`--fail`) makes statuses of 400 and above an exit code 22 and prints no body. → [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries).

**3. What do `curl` exit codes 6, 7, 22 and 28 mean?** Plain: 6 the name does not exist, 7 nobody listens at that port, 22 the status was an error with `-f`, 28 it took too long. Technical: 6 is a failed name resolution, 7 a refused or failed connection, 22 an HTTP status of 400 or above with `-f`, 28 an operation timeout (`--max-time` or `--connect-timeout`). → [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries), [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open).

**4. What is the difference between `--max-time` and `--connect-timeout`?** Plain: one limits the whole call, the other only the time to connect. Technical: `--connect-timeout` covers name lookup and the connection; `--max-time` covers the whole operation including the transfer. A service that accepts the connection and then stalls is caught only by `--max-time`. → [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries).

**5. What does `curl --retry` retry, and what does it not?** Plain: only failures that might pass by themselves. Technical: timeouts and the statuses 408, 429, 500, 502, 503 and 504; not a 404 and not, by default, a refused connection (that needs `--retry-connrefused`); `--retry-delay` sets the wait. Retrying a write is safe only with an idempotency key ([doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)). → [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries).

**6. What is the difference between `-d`, `--json` and `--data-binary`?** Plain: all three send a body; they differ in how much they change it. Technical: `-d` sends form-style data and, with `@file`, strips line breaks; `--json` sends the body and sets the `Content-Type` and `Accept` headers to JSON; `--data-binary` sends the bytes exactly as given, which matters when you sign the body. → [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer), [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl).

**7. How do you pick one field out of a JSON answer in a script?** Plain: pipe the answer to `jq` and name the field. Technical: `jq -r '.field'` prints it without quotes; `jq -e` exits with 1 when the result is `false` or `null`; without `jq`, `python3 -m json.tool` only pretty-prints and `python3 -c` with `json.load` can pick fields. → [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool).

**8. How does a container find another one by name, and how do you check it?** Plain: the Docker network has a name book and the container asks it. Technical: on a user-defined network, Docker's embedded DNS at `127.0.0.11` answers for service and container names; check with `docker network inspect`, `getent hosts` or a Python `socket.gethostbyname_ex` inside the container. A name that works inside does not work on the host (`getent` exit code 2). → [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open), [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name).

**9. `nslookup` and `ss` are missing in the image. What do you do?** Plain: use what is there, or bring a tool. Technical: Python can resolve a name and connect to a port; `/proc/net/tcp` lists the listening sockets (the idea of `listening.py`); or attach a debug container to the same network. → [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open).

**10. What is an HMAC, and how do you check a webhook signature by hand?** Plain: a fingerprint of a message made with a shared secret. Technical: `printf '%s.%s' "$TS" "$BODY" | openssl dgst -sha256 -hmac "$SECRET" -r | cut -d' ' -f1`; the receiver recomputes it from the raw body, compares in constant time and refuses an old timestamp. → [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl).

**11. How do you read the logs of four services at once?** Plain: ask Compose to stack them. Technical: `docker compose logs --no-log-prefix --since 10m`, with `-t` for Docker's own times, `-f --tail 0` to follow; `grep`, `sed`, `sort | uniq -c` and `awk` to count. → [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services).

**12. What do p50, p95 and p99 mean, and why not the average?** Plain: the usual call, the bad day, the very bad day. Technical: the value that 50, 95 or 99 percent of the requests are at or below; a mix of fast and slow answers gives an average that matches no real request; report percentiles with the concurrency. → [section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99).

**13. Why can a health check say "ok" while the service is useless?** Plain: it asks only "are you awake?". Technical: a liveness-style check proves that the process answers; it does not test the dependencies. In the runs the gateway said `ok` while accounts was frozen. A readiness check calls the dependencies, with the risk that one outage makes every instance look dead. → [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows), [doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup).

**14. What does `docker compose up -d --wait` do?** Plain: it starts the services and returns when they are healthy. Technical: it waits for every service with a health check to be `healthy` and fails if one becomes `unhealthy`; without a health check it waits only for `running`. → [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows).

**15. How do you follow one request through the gateway and three services?** Plain: give it an id and search the logs for the id. Technical: the caller sends `X-Correlation-ID` (or the gateway makes one and returns it), every service logs `cid=ID`, and `docker compose logs --no-log-prefix | grep cid=ID | sort` gives the journey; a service with no lines is the one the request never reached or the one that was frozen. → [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services), [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line).

**16. The practice questions.** Eight solved questions are in the practice file `09 microservices commands.sh` in the `practice` folder. Each is a few commands, a lowercase note block, and the real output of every command, generated by running them. Run the file with `bash "09 microservices commands.sh"` after setting `CMDS` to the folder `microservices/commands` of your copy; it needs `bash`, `curl`, `python3`, `jq` and `openssl`, and question 5 also needs Docker (write `python:3.13-slim` where it says `pybase:2`). The questions:

| No. | Question | Sections |
|---|---|---|
| 1 | start the test server and make a GET, a POST with a JSON body, a header and a login, reading status and timing with `-i`, `-v` and `-w` | [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer) |
| 2 | provoke the exit codes 6, 7, 22 and 28 and fix the last with `--max-time` | [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) |
| 3 | pick fields out of a JSON answer with `jq` and with `python3 -m json.tool`, and build a body with `jq -n --arg` | [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) |
| 4 | sign a body with `openssl`, compare with Python, and show that one changed character changes the signature | [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl) |
| 5 | start two Compose services, check the name lookup, `up -d --wait`, the health state and `down -v` | [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down), [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open), [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) |
| 6 | measure a slow route with `loadtest.py`: one caller and five callers | [section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99) |
| 7 | use `wait_healthy.sh` on a server that starts late, and on one that never starts | [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) |
| 8 | count and trace made-up log lines with `grep`, `sed`, `sort`, `uniq -c`, `awk` and `trace.sh`-style steps | [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services), [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services) |

### Connecting back

The simple version said the questions are the written part and the practice file is the road part. The fifteen questions cover the whole doc: the call and its failures, JSON, names, signing, logs, health, load and tracing; each answer points to the section that ran the command. If you can answer the first three without the page, and explain the p95 and the correlation id in your own words, you have the part of this doc that interviews ask about most.
