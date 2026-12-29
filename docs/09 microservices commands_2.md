# 09 — The commands behind the microservices docs, part 2 of 6: curl when things go wrong, and reading JSON

Part 1 gave the folder, the table of commands and `curl` for a call that works. This part has two sections. [section 4](#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) is `curl` when a call does not go well: how long it took, how long to wait, what the exit codes mean and how `--retry` really behaves. [section 5](#5-reading-json-jq-and-python--m-jsontool) reads the answers with `jq` and `python3 -m json.tool`. The runs use the test server (`echo_server.py`, port 20902) for the failure demonstrations, and the four services (gateway on port 20900) for the JSON ones; [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down) in the next part shows how those four services were started.

**Common questions about this part, and where each one is answered:**

- Where does the time of a call go (name lookup, connection, first byte, total)? → [section 4](#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)
- How do I stop `curl` from waiting forever, and what is the exit code when it gives up? → [section 4](#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)
- Why does `curl` exit with 0 on a 404, and how do I make it fail? → [section 4](#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)
- What do exit codes 2, 3, 6, 7, 22, 23 and 28 mean? → [section 4](#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)
- How does `curl --retry` behave, and what does it not retry? → [section 4](#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)
- How do I pretty-print JSON, pick a field, filter, add up numbers, or test a value in a script? → [section 5](#5-reading-json-jq-and-python--m-jsontool)
- How do I build a JSON body from shell values without quoting mistakes? → [section 5](#5-reading-json-jq-and-python--m-jsontool)

---

## 4. curl when things go wrong: time limits, exit codes and retries

### Simple version

Real calls fail in four ways: the shop is slow, the shop is closed, the number does not exist, or the shop answers "try again later". `curl` has a word for each. **Timing variables** say where the time went. **`--max-time`** says how long you are willing to wait. **Exit codes** say how the call ended (a different number for each kind of failure). **`-f`** makes an HTTP error count as a failure. **`--retry`** makes `curl` call again by itself. A script that uses `curl` without these will wait forever or call a broken service a success.

### Real-life example

Waiting for a bus. The timetable says 10 minutes. You decide: "if it has not come after 15, I walk" (`--max-time`). You notice whether the delay was at the stop, on the road or at the doors (timing variables). If the sign says "no service today" you walk at once (connection refused); if the bus comes but says "full, take the next one" you may wait for the next (`--retry` with a 503).

### Real-world use case

Every deployment script, health probe and nightly job that calls a service needs a time limit and a way to tell success from failure, because without them one slow service freezes the whole pipeline. In [doc 07](07%20microservices%20fundamentals_1.md) the same ideas appear in code: timeouts, retries and the circuit breaker ([doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)); the gateway of [doc 08 section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) answers 504 for a timeout, 502 for an unreachable service and 503 for an open circuit. `curl` is the tool that lets you see those answers and measure them.

### Technical deep dive: proven for real

The runs use the test server of this doc ([section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full)). It has routes for the failure cases: `/slow/N` sleeps N seconds, `/status/N` answers with status N, `/flaky` answers 503 with `Retry-After: 1` for two of every three calls, and `/reset` starts the count again.

**1. `-w` with timing variables: where did the time go.**

- What it does: prints how long each step of the call took, in seconds, measured from the start of the call.
- What every part means:

| Part | Meaning |
|---|---|
| `%{time_namelookup}` | seconds until the name was turned into an address (near zero for `127.0.0.1`, which needs no lookup) |
| `%{time_connect}` | seconds until the connection was open |
| `%{time_starttransfer}` | seconds until the first byte of the answer arrived ("time to first byte") |
| `%{time_total}` | seconds until the whole answer was read |
| `-s -o /dev/null` | no meter, body thrown away, so only the `-w` text prints |

- Example and output (real run):

```
# -w with timing variables: where did the time go (seconds)
$ curl -s -o /dev/null -w 'lookup %{time_namelookup}  connect %{time_connect}  first byte %{time_starttransfer}  total %{time_total}\n' http://127.0.0.1:20902/hello
lookup 0.000031  connect 0.000243  first byte 0.001264  total 0.001316

$ curl -s -o /dev/null -w 'status %{http_code}  total %{time_total}s\n' http://127.0.0.1:20902/slow/1
status 200  total 1.001450s
```

**How to read this output:** the numbers grow from left to right because each is measured from the start. The first call took 0.0013 s in total: 0.03 ms for the name, 0.24 ms to connect, 1.26 ms until the first byte. The slow call (`/slow/1`) took 1.001 s in total: the server slept one second before answering, and the number shows it. If `time_connect` were large, the network or the port would be the problem; if `time_starttransfer` minus `time_connect` is large, the service is slow to think.
- Remember: `time_starttransfer - time_connect` is the service's own thinking time; compare it with the total before blaming the network.

**2. `--max-time` and `--connect-timeout`: stop waiting.**

- What it does: `--max-time N` ends the whole call after N seconds; `--connect-timeout N` limits only the step of opening the connection.
- What every part means:

| Part | Meaning |
|---|---|
| `--max-time 1` | give up when one second has passed since the start, whatever step it is in |
| `--connect-timeout 1` | give up if no connection is open after one second (a separate, shorter limit for the first step only) |
| `%{http_code}` is `000` | no answer arrived, so there is no status |
| `echo "exit code $?"` | print the exit code of the last command; `$?` is where the shell keeps it |

- Example and output (real run):

```
# --max-time stops the whole transfer after a number of seconds, --connect-timeout only the connection step
$ curl -s -o /dev/null -w 'status %{http_code}  total %{time_total}s\n' --max-time 1 http://127.0.0.1:20902/slow/3; echo "exit code $?"
status 000  total 1.001360s
exit code 28

$ curl -sS --max-time 1 http://127.0.0.1:20902/slow/3; echo "exit code $?"
curl: (28) Operation timed out after 1001 milliseconds with 0 bytes received
exit code 28

$ curl -s -o /dev/null -w 'status %{http_code}  total %{time_total}s\n' --max-time 4 http://127.0.0.1:20902/slow/3
status 200  total 3.001921s
```

**How to read this output:** the server needs 3 seconds; with `--max-time 1` curl stopped after 1.001 s, the status is `000` and the exit code is **28** ("operation timed out"). With `-sS` the same failure prints a message in words: `Operation timed out after 1001 milliseconds with 0 bytes received`. With `--max-time 4` the call fits and returns 200 after 3.0 s. Pick the limit from what the caller can afford, not from what the server usually needs: the gateway of [doc 08](08%20microservices%20in%20practice_1.md) waits 2 seconds per attempt ([doc 08 section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)).
- A second run, for `--connect-timeout` (real run, but with a result that is not the one the flag is made for):

```
# --connect-timeout limits only the step of opening the connection: 192.0.2.1 is a documentation address that nothing answers, so the connection never opens
$ curl -sS --connect-timeout 1 http://192.0.2.1:20999/; echo "exit code $?"
curl: (7) Failed to connect to 192.0.2.1 port 20999 after 0 ms: Couldn't connect to server
exit code 7

$ curl -sS -o /dev/null -w 'connect %{time_connect}  total %{time_total}  status %{http_code}\n' --connect-timeout 1 http://192.0.2.1:20999/; echo "exit code $?"
curl: (7) Failed to connect to 192.0.2.1 port 20999 after 0 ms: Couldn't connect to server
connect 0.000000  total 0.000793  status 000
exit code 7
```

**How to read this output:** the address `192.0.2.1` is reserved for documentation, so nothing answers there. On this machine the network has no route to it, so the system refused at once: curl failed in under a millisecond with exit code **7**, and `time_connect` is `0.000000`. The flag never had to act. On a network that silently drops the packets, the same command waits one second and ends with exit code **28**; that behaviour is what the curl manual describes, and it could not be shown here.
- Remember: `--max-time` covers the whole call, including a slow body; `--connect-timeout` covers only the start.

**3. The exit code, and `-f`: a 404 is still a success for curl.**

- What it does: `curl` reports whether it **got an answer**, not whether the answer was good. `-f` / `--fail` changes that for HTTP errors.
- What every part means:

| Part | Meaning |
|---|---|
| exit code 0 | curl got an answer (any status, even 404 or 500) |
| `-f` / `--fail` | an HTTP status of 400 or more becomes a failure with exit code **22**, and the body is not printed |
| `-sS` | quiet, but print the error message in words |
| `/status/404`, `/status/503` | routes of the test server that answer with that status |

- Example and output (real run):

```
# curl itself exits with 0 when it got any answer, even a 404 or a 500
$ curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:20902/status/404; echo "exit code $?"
404
exit code 0

# -f (--fail) turns an http error status (400 and up) into exit code 22; -sS keeps the error message while hiding the progress meter
$ curl -sS -f http://127.0.0.1:20902/status/404; echo "exit code $?"
curl: (22) The requested URL returned error: 404
exit code 22

$ curl -sS -f -o /dev/null http://127.0.0.1:20902/status/503; echo "exit code $?"
curl: (22) The requested URL returned error: 503
exit code 22
```

**How to read this output:** the first call got a 404 and curl still exited with **0**; a script that tests `$?` would call it a success. With `-f` the same call prints `The requested URL returned error: 404` and exits with **22**; the 503 does the same. For health checks and deployment scripts use `-f`.
- Remember: `curl -f` is the difference between "the service answered" and "the service answered well".

**4. The exit codes for "no answer at all".**

- What it does: a different number tells which step failed. The table lists the ones this doc ran for real, with the command that produced each.
- What every part means:

| Exit code | Meaning | What produced it here |
|---|---|---|
| 0 | got an answer (any status) | a 404 without `-f` |
| 2 | wrong use of curl: failed to initialize, here a missing option value | `curl -sS -X` |
| 3 | the address is malformed | an address with a space in it |
| 6 | could not resolve the host name | `no-such-host.invalid` (the top-level name `.invalid` never resolves) |
| 7 | could not connect: nothing listens there, or it refuses | port 20999, where nothing runs |
| 22 | HTTP status 400 or more, with `-f` | `/status/404` with `-f` |
| 23 | write error: curl could not write the body | `--retry` with `-o /dev/null`, item 7 |
| 28 | the time limit passed | `--max-time 1` on a 3-second route |

- Example and output (real run):

```
# exit codes that mean the request never got an answer
$ curl -sS http://no-such-host.invalid/; echo "exit code $?"
curl: (6) Could not resolve host: no-such-host.invalid
exit code 6

$ curl -sS http://127.0.0.1:20999/; echo "exit code $?"
curl: (7) Failed to connect to 127.0.0.1 port 20999 after 0 ms: Couldn't connect to server
exit code 7

$ curl -sS --max-time 1 http://127.0.0.1:20902/slow/3; echo "exit code $?"
curl: (28) Operation timed out after 1001 milliseconds with 0 bytes received
exit code 28

$ curl -sS 'http://127.0.0.1:20902/a b'; echo "exit code $?"
curl: (3) URL rejected: Malformed input to a URL function
exit code 3

$ curl -sS -X; echo "exit code $?"
curl: option -X: requires parameter
curl: try 'curl --help' or 'curl --manual' for more information
exit code 2
```

**How to read this output:** each failure prints its own message and a different number. **6** means the name is wrong or DNS is down; **7** means the name is fine but the port is closed (the service is not running or listens elsewhere); **28** means the service accepted the call but did not answer in time; **22** (with `-f`) means it answered with an error. This is the order in which to look: name, port, time, status. The curl manual lists more codes (for example 35 for a TLS handshake failure, 52 for an empty reply and 56 for a failure while receiving); those are from `man curl`, section EXIT CODES, and were not run here.
- Remember: 6 name, 7 port, 28 time, 22 status (with `-f`).

**5. `--retry`: call again by itself.**

- What it does: repeats a call that failed in a way that may pass on the next try. `curl` waits between tries, and if the server sent `Retry-After`, it waits that long.
- What every part means:

| Part | Meaning |
|---|---|
| `--retry 3` | up to 3 more tries after the first one |
| `--retry-delay 1` | wait this many seconds between tries (without it, curl starts with 1 second and doubles each time; a `Retry-After` header from the server takes its place) |
| `--retry-connrefused` | also retry when the connection is refused; without it, a refused connection is **not** retried |
| what counts as "may pass" | a timeout, or the statuses 408, 429, 500, 502, 503 and 504 |
| `-f` | together with `--retry`, the final failure becomes exit code 22 |
| `/reset` first | starts the test server's counter, so that call 1 and 2 fail and call 3 works |

- Example and output (real run):

```
# --retry repeats on timeouts and on 408, 429, 500, 502, 503 and 504; the server here fails 2 of every 3 calls with 503 and retry-after: 1
$ curl -s http://127.0.0.1:20902/reset > /dev/null; curl -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:20902/flaky
503

$ curl -s http://127.0.0.1:20902/reset > /dev/null; curl -sS --retry 3 -w '  status %{http_code} after %{time_total}s\n' http://127.0.0.1:20902/flaky
{"error": "try again", "call": 1}{"error": "try again", "call": 2}{"ok": true, "call": 3}  status 200 after 0.000650s

$ curl -s http://127.0.0.1:20902/reset > /dev/null; curl -sS --retry 1 -f http://127.0.0.1:20902/flaky; echo "exit code $?"
curl: (22) The requested URL returned error: 503
curl: (22) The requested URL returned error: 503
exit code 22

# a refused connection is only retried with --retry-connrefused
$ curl -sS --retry 2 --retry-delay 1 http://127.0.0.1:20999/; echo "exit code $?"
curl: (7) Failed to connect to 127.0.0.1 port 20999 after 0 ms: Couldn't connect to server
exit code 7

$ curl -sS --retry 2 --retry-delay 1 --retry-connrefused http://127.0.0.1:20999/; echo "exit code $?"
curl: (7) Failed to connect to 127.0.0.1 port 20999 after 0 ms: Couldn't connect to server
curl: (7) Failed to connect to 127.0.0.1 port 20999 after 0 ms: Couldn't connect to server
curl: (7) Failed to connect to 127.0.0.1 port 20999 after 0 ms: Couldn't connect to server
exit code 7
```

**How to read this output:** the first call, with no retry, got `503`. With `--retry 3` curl called again and printed the body of each failed try (`call 1`, `call 2`) and then the good one (`call 3`), ending with status 200: three calls were needed and curl made them by itself. With `--retry 1 -f` only one more try was allowed, so both tries failed and the exit code is 22 (the message appears twice, one per try). A refused connection (nothing listens on 20999) was tried **once** with `--retry 2` (one message, exit 7), but **three times** with `--retry-connrefused` (three messages, still exit 7 at the end because nothing ever started listening).
- Remember: a retry is only safe for calls that can be repeated without harm: reads, and writes with an idempotency key ([doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [doc 08 section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)).

**6. Where the waiting goes: `time_total` is only the last try.**

- What it does: shows that the time curl spends *waiting between tries* is not counted in `time_total`, so you have to measure the whole command with the clock.
- What every part means:

| Part | Meaning |
|---|---|
| `date +%s%N` | the current time in nanoseconds since 1970 |
| `s=$(...)` and `e=$(...)` | store the time before and after the command |
| `$(( (e-s)/1000000 ))` | shell arithmetic: the difference in milliseconds |

- Example and output (real run):

```
# the same retry measured on the wall clock: time_total only covers the last attempt, the waits between attempts (here the 1 second of retry-after, twice) are not in it
$ curl -s http://127.0.0.1:20902/reset > /dev/null; s=$(date +%s%N); curl -sS --retry 3 http://127.0.0.1:20902/flaky > /dev/null; echo "exit code $?"; e=$(date +%s%N); echo "wall $(( (e-s)/1000000 )) ms"
exit code 0
wall 2015 ms
```

**How to read this output:** the command succeeded (exit 0) after three calls, and the whole thing took **2015 ms**: two waits of one second each, as the server asked with `Retry-After: 1`, plus the calls themselves. A `-w '%{time_total}'` on this command would have printed only the last call, well under a second. When you measure a command that retries, measure it from outside.
- Remember: `--retry` hides the failed attempts: from the outside you only see a slow success.

**7. A surprise: `--retry` together with `-o /dev/null`.**

- What it does: shows a behaviour of this curl version (8.5.0) that was not expected.
- What every part means:

| Part | Meaning |
|---|---|
| `-o /dev/null --retry 3` | write the body to the null device and retry on failure |
| `> /dev/null` (a shell redirect) | the same effect, but done by the shell, not by curl |
| `-o /tmp/d09-work/f.out` | write the body to a real file |

- Example and output (real run):

```
# a surprise of this curl version: --retry together with -o /dev/null failed on the first retry with exit code 23 (write error), while the shell redirect above worked
$ curl -s http://127.0.0.1:20902/reset > /dev/null; curl -sS -o /dev/null --retry 3 http://127.0.0.1:20902/flaky; echo "exit code $?"
exit code 23

$ curl -s http://127.0.0.1:20902/reset > /dev/null; curl -sS -o /tmp/d09-work/f.out --retry 3 http://127.0.0.1:20902/flaky; echo "exit code $?"; cat /tmp/d09-work/f.out
exit code 0
{"ok": true, "call": 3}
```

**How to read this output:** with `-o /dev/null` and `--retry 3` against the flaky route, curl ended with exit code **23** (write error), although the earlier run with a shell redirect (`> /dev/null`, item 5) worked and a real file works too (exit 0, and the file holds the final answer, `call 3`). The cause was not investigated; the practical advice is to use a shell redirect or a real file when you combine `--retry` with a body you do not need, and to test a script with the failure it is meant to survive.
- Remember: test the retry path on purpose; this is a bug you only meet when the first call fails.

### Connecting back

The simple version said real calls fail in four ways and `curl` has a word for each. The runs showed all four: where the time went (timing variables), how long to wait (`--max-time`, exit 28), the call that did not get an answer (exit 6 and 7) and the call that got a bad one (exit 22 with `-f`, and the 503 that `--retry` repeated). The bus story fits: the timetable is the timing variable, the "I walk after 15 minutes" is `--max-time`, and the sign "no service" is the refused connection. The next section reads the answers that arrive.

---

## 5. Reading JSON: jq and python -m json.tool

### Simple version

The services of [doc 08](08%20microservices%20in%20practice_1.md) answer in JSON: curly brackets, names and values, all in one long line. A person cannot read that line, and a script should not search it with text tricks. `jq` is a small program that understands JSON: it can print it nicely, pick out one field, keep only the items that match, add up numbers, and say "yes" or "no" with its exit code. Python has a built-in `json.tool` for the first job when `jq` is not installed.

### Real-life example

A parcel that arrives wrapped in tape. `jq .` cuts the tape and lays everything out on the table. `jq '.[0].holder'` takes out the one item you asked for. `jq 'select(...)'` is a helper who puts only the red items into a box. `jq length` counts the items.

### Real-world use case

Reading an API answer in a terminal, pulling an id out of one call to use in the next (`ID=$(curl ... | jq -r .id)`), checking a value in a deployment script (`jq -e`), and summarising a list ("how much money do these accounts hold?") are daily jobs. The same `jq` filters are used on `kubectl ... -o json` output later in the series.

### Technical deep dive: proven for real

The runs use the gateway of the four services ([section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)). The first run creates four made-up accounts (money in whole cents, as in [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)); the others read them.

**1. Four accounts to work with.**

- What it does: sends POST requests through the gateway to create accounts, then lists them. This is the setup for the rest of the section.
- What every part means:

| Part | Meaning |
|---|---|
| `-X POST` | create something |
| `http://127.0.0.1:20900/accounts` | the gateway, route `/accounts` (the gateway forwards it to the accounts service, [doc 08 section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)) |
| `-H 'X-API-Key: key-made-up-test-value'` | the made-up key the gateway wants |
| `-H 'Content-Type: application/json'` | the body is JSON |
| `-d '{"holder":"Asha","balance_cents":10000}'` | the new account: holder and starting balance in cents (10000 cents is 100.00) |

- Example and output (real run; the fourth account, Dev, is created in item 7):

```
# create three accounts through the gateway (made-up names and amounts, money is whole cents), then list them
$ curl -sS -X POST http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' -H 'Content-Type: application/json' -d '{"holder":"Asha","balance_cents":10000}'
{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false}

$ curl -sS -X POST http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' -H 'Content-Type: application/json' -d '{"holder":"Ben","balance_cents":500}'
{"id":2,"holder":"Ben","balance_cents":500,"frozen":false}

$ curl -sS -X POST http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' -H 'Content-Type: application/json' -d '{"holder":"Chloe","balance_cents":25000}'
{"id":3,"holder":"Chloe","balance_cents":25000,"frozen":false}

$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value'
[{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false},{"id":2,"holder":"Ben","balance_cents":500,"frozen":false},{"id":3,"holder":"Chloe","balance_cents":25000,"frozen":false}]
```

**How to read this output:** each POST answered with the new account: an id, the holder, the balance in cents and `frozen: false`. The last call lists all three. The answers are one long line each, which is exactly the problem the next items solve.

**2. `jq .` and `python3 -m json.tool`: make it readable.**

- What it does: prints the JSON with line breaks and indentation. The dot is the filter "the whole input".
- What every part means:

| Part | Meaning |
|---|---|
| `\| jq .` | read JSON from the pipe and print it pretty; `.` means "everything" |
| `\| python3 -m json.tool` | the same with Python's built-in module (it ships with Python, so it works where `jq` is not installed); indentation is 4 spaces instead of 2 |

- Example and output (real run):

```
# the json is one long line: jq . prints it indented, python -m json.tool does the same job
$ curl -sS http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value' | jq .
{
  "id": 1,
  "holder": "Asha",
  "balance_cents": 10000,
  "frozen": false
}

$ curl -sS http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value' | python3 -m json.tool
{
    "id": 1,
    "holder": "Asha",
    "balance_cents": 10000,
    "frozen": false
}
```

**How to read this output:** the same account, once with `jq` (2 spaces) and once with `json.tool` (4 spaces). The content is identical; only the layout differs.
- Remember: `jq .` for people, `jq -c .` for one compact line per record in a log or a pipe.

**3. `jq -r` and filters: pick fields.**

- What it does: a filter walks into the JSON. `.[]` goes through every item of a list, `.holder` takes one field, `|` passes the result on, `-r` prints text without quotes.
- What every part means:

| Part | Meaning |
|---|---|
| `.[]` | every element of the list |
| `.[0]` | the first element (counting from 0) |
| `.holder` | the field `holder` |
| `.[] \| .holder` | for every element, its holder |
| `-r` / `--raw-output` | print strings as plain text, without the quote marks |
| `"\(.id)\t\(.holder)"` | build a text line: `\( ... )` inserts a value, `\t` is a tab |

- Example and output (real run):

```
# pick fields: .[] walks the list, -r prints plain text without quotes
$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq -r '.[] | .holder'
Asha
Ben
Chloe

$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq -r '.[] | "\(.id)\t\(.holder)\t\(.balance_cents)"'
1	Asha	10000
2	Ben	500
3	Chloe	25000

$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq '.[0].balance_cents'
10000
```

**How to read this output:** the first command prints the three holders, one per line, without quotes. The second builds one tab-separated line per account (id, holder, balance), the shape that `cut`, `awk` and `sort` like. The third takes the balance of the first account: `10000`. (Inside the quotes of a `jq` filter, the shell sees a single-quoted string, so `\(` and `\t` reach `jq` unchanged.)

**4. `length`, `map | add`, `select`: count, sum, filter.**

- What it does: small functions that work on a list.
- What every part means:

| Part | Meaning |
|---|---|
| `length` | the number of elements |
| `map(.balance_cents)` | a new list with only the balances |
| `\| add` | add up the numbers of a list |
| `select(.balance_cents > 1000)` | keep only the elements for which the test is true |
| `{holder, balance_cents}` | build a new object with just these two fields |
| `-c` | compact output: one JSON value per line |

- Example and output (real run):

```
# compute and filter: length, add, select
$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq 'length'
3

$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq 'map(.balance_cents) | add'
35500

$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq -c '.[] | select(.balance_cents > 1000) | {holder, balance_cents}'
{"holder":"Asha","balance_cents":10000}
{"holder":"Chloe","balance_cents":25000}
```

**How to read this output:** there are 3 accounts; their balances add up to 35500 cents; and only Asha (10000) and Chloe (25000) have more than 1000 cents, printed as two compact objects. Money is kept in whole cents so that adding is exact ([doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)).

**5. `jq -e` and `--arg`: use the answer in a script, and pass a value in.**

- What it does: `-e` makes the exit code say whether the last result was false or null (exit 1) or something else (exit 0). `--arg` hands a shell value to the filter without pasting it into the filter text.
- What every part means:

| Part | Meaning |
|---|---|
| `jq -e '.frozen == false'` | prints `true` or `false`; exit 0 if true, exit 1 if false or null |
| `jq -e '.nothing'` | a field that does not exist is `null`, so exit 1 |
| `--arg who Ben` | defines the variable `$who` with the text `Ben` |
| `select(.holder == $who)` | use the variable in the test |

- Example and output (real run):

```
# -e makes the exit code say whether the result was false or null, handy in a script
$ curl -sS http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value' | jq -e '.frozen == false'; echo "exit code $?"
true
exit code 0

$ curl -sS http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value' | jq -e '.nothing'; echo "exit code $?"
null
exit code 1

# an argument from the shell goes in with --arg (never build the filter text by pasting a variable into it)
$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq --arg who Ben '.[] | select(.holder == $who) | .balance_cents'
500
```

**How to read this output:** the first call printed `true` and exited 0 (the account is not frozen). The second printed `null` and exited 1, so `if curl ... | jq -e '.field' > /dev/null; then ...` branches on the content of the answer. The third found Ben's balance, 500, with the name passed in as a variable: pasting `Ben` straight into the filter text would break the day a name contains a quote.
- Remember: `-e` for tests in scripts, `--arg` for any value that comes from outside.

**6. When the answer is not JSON.**

- What it does: shows what both tools do with a reply that is an error page instead of JSON, which is what a failing proxy or a crashing service sends.
- What every part means:

| Part | Meaning |
|---|---|
| `echo '<html>bad gateway</html>'` | a stand-in for an HTML error page |
| `jq .` | tries to parse it as JSON |
| `python3 -m json.tool` | the same with Python |

- Example and output (real run):

```
# when the reply is not json (an error page, an empty reply) jq says so and exits with 5 (python3 -m json.tool exits with 1)
$ echo '<html>bad gateway</html>' | jq .; echo "exit code $?"
jq: parse error: Invalid numeric literal at line 1, column 10
exit code 5

$ echo '<html>bad gateway</html>' | python3 -m json.tool; echo "exit code $?"
Expecting value: line 1 column 1 (char 0)
exit code 1
```

**How to read this output:** `jq` printed `parse error: Invalid numeric literal at line 1, column 10` and exited with **5**; `json.tool` printed `Expecting value: line 1 column 1 (char 0)` and exited with **1**. Either way, the exit code is not 0, so a script with `set -e` or `set -o pipefail` stops, which is what you want when a service answers with something unexpected.
- Remember: a pipe hides the exit code of the first command unless you use `set -o pipefail` in bash.

**7. `jq -n` with `--arg` and `--argjson`, then `curl -d @-`: build a body safely.**

- What it does: builds a JSON body from shell values, without hand-written quotes, and sends it from standard input.
- What every part means:

| Part | Meaning |
|---|---|
| `jq -n` | do not read input; make a value from the filter alone |
| `--arg holder 'Dev'` | a text variable `$holder` |
| `--argjson cents 700` | a variable `$cents` that keeps its JSON type (a number, not the text `"700"`) |
| `{holder: $holder, balance_cents: $cents}` | the object to build |
| `\| curl ... -d @-` | read the body from standard input (`@-` means "from the pipe") |

- Example and output (real run):

```
# build a json body safely with jq -n, then send it from standard input with -d @-
$ jq -n --arg holder 'Dev' --argjson cents 700 '{holder: $holder, balance_cents: $cents}'
{
  "holder": "Dev",
  "balance_cents": 700
}

$ jq -n --arg holder 'Dev' --argjson cents 700 '{holder: $holder, balance_cents: $cents}' | curl -sS -X POST http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' -H 'Content-Type: application/json' -d @-
{"id":4,"holder":"Dev","balance_cents":700,"frozen":false}
```

**How to read this output:** the first command only prints the body it builds. The second sends that body to the gateway and gets the new account back, id 4. If `--argjson` were written `--arg`, the balance would be the text `"700"` and the service would reject it as the wrong type.

### Connecting back

The simple version said the services answer in one long line and `jq` understands it. The runs showed the jobs in order: lay it out (`jq .`), pick fields (`-r`, `.[]`), count and filter (`length`, `select`, `map | add`), test in a script (`-e`), pass values in (`--arg`), and build a body (`jq -n`). The parcel story fits: cut the tape, take out one item, put the red ones in a box, count. The accounts created here are the data for the rest of the doc. The next section shows how the four services that hold them are started.
