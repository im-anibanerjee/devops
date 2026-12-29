# 09 — The commands behind the microservices docs, part 4 of 6: signing a request, and reading the logs

Part 3 started the four services and showed how names and ports are checked. This part has two sections. [section 8](#8-signing-and-checking-a-request-with-openssl) uses `openssl` to sign a webhook the way the transfers service signs it for the notifications service, and shows what the receiver does with a good request and with four bad ones. [section 9](#9-reading-the-logs-of-several-services) reads the logs of several services at once with `docker compose logs` and counts what they say with the usual text tools. The runs use the four services of [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down) (gateway on port 20900, notifications also on 20901 for the signing demonstration).

**Common questions about this part, and where each one is answered:**

- What is an HMAC, and how do I make one with `openssl`? → [section 8](#8-signing-and-checking-a-request-with-openssl)
- Why does the same body sent twice not store twice? → [section 8](#8-signing-and-checking-a-request-with-openssl)
- What happens to a changed body, an old timestamp, a wrong secret or missing headers? → [section 8](#8-signing-and-checking-a-request-with-openssl)
- Why is the body sent with `--data-binary` and not with `-d`? → [section 8](#8-signing-and-checking-a-request-with-openssl)
- How do I read the logs of one service, of several, and of all of them in time order? → [section 9](#9-reading-the-logs-of-several-services)
- What do `--tail`, `--since`, `-t`, `-f` and `--no-log-prefix` change? → [section 9](#9-reading-the-logs-of-several-services)
- How do I count requests per service and status, or list the slowest and the failed ones? → [section 9](#9-reading-the-logs-of-several-services)

---

## 8. Signing and checking a request with openssl

### Simple version

When one service sends a message to another, the receiver needs to be sure of two things: the message really came from a service that knows the shared secret, and nobody changed it on the way. The sender solves this by computing a **fingerprint** of the message mixed with the secret and sending the fingerprint along. The receiver computes the same fingerprint from what it received and compares. If even one character differs, the fingerprints differ and the message is thrown away. The command that makes such a fingerprint is `openssl dgst -sha256 -hmac SECRET`.

### Real-life example

A wax seal on a letter, with one extra rule. The seal stamp exists only in the sender's office and in the receiver's office. The receiver looks at the seal and checks that the letter matches it. If someone opens the letter and changes a number, the old seal no longer fits the new text. The extra rule is the date: a letter dated three weeks ago is not accepted even with a perfect seal, because someone could be replaying an old one.

### Real-world use case

Payment providers, Git hosting sites and chat tools all call your service with a **webhook**: an HTTP request that says "something happened". They sign it with HMAC-SHA256 and put the result in a header, and your code must check it before it acts. Developers test such endpoints by hand with `openssl` and `curl`, exactly as this section does, because the failing cases (wrong secret, old timestamp) are the ones that matter and they are hard to produce from a browser. [doc 07 section 4](07%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) explained why services use webhooks and [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) built the receiver; this section is the hands-on side.

### Technical deep dive: proven for real

The signing rule of the Accounts services is in the file `common/signing.py` of [doc 08](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file): the message is the timestamp, a dot and the exact body bytes; the signature is `sha256=` followed by the HMAC-SHA256 of that message, in lowercase hexadecimal; the receiver rejects a timestamp more than 300 seconds away from its own clock. The secret in these runs, `whsec-made-up-test-value`, is made up; so are all other secrets in this doc.

![signing and checking a request: the same four steps on the sender and on the receiver](../diagrams/doc09_hmac_steps.png)

**How to read this diagram:** the top row is the sender and the bottom row is the receiver. The sender takes a timestamp (`date +%s`, the number of seconds since 1970), builds the message by joining the timestamp, a dot and the body, runs it through HMAC-SHA256 with the secret, and sends the result in the header `X-Webhook-Signature` next to `X-Webhook-Timestamp`. The blue arrow is the request, with the body sent unchanged. The receiver first checks that the timestamp is recent (it never even computes anything for an old one), then repeats the sender's steps with its own copy of the secret, then compares the two signatures with a function that always takes the same time (`hmac.compare_digest`), so that the comparison itself leaks nothing. The answer is 200 or 401. The sentence at the bottom is the whole idea: any change to body, timestamp or secret gives a different signature.

**1. `openssl dgst -sha256 -hmac SECRET`: make the fingerprint.**

- What it does: reads everything on standard input (or the files you name), mixes it with the secret and prints the HMAC-SHA256 digest, 64 hexadecimal characters.
- What every part means:

| Part | Meaning |
|---|---|
| `printf 'hello'` | print the text without a trailing newline; `echo hello` would add a newline, which is one more byte in the message and gives a different fingerprint |
| `\|` | pipe: the text becomes the standard input of `openssl` |
| `openssl dgst` | the digest (hash) command of the OpenSSL toolkit |
| `-sha256` | the hash function; 256 bits, 64 hex characters |
| `-hmac 'k'` | make a keyed hash (HMAC) with this key instead of a plain hash; `'k'` is a made-up key |
| `-r` | print in the format `HEX *name` of `sha256sum` (the text before the first space is the digest only) |
| `cut -d' ' -f1` | keep the first space-separated field, which is the digest with no label |

- Example and output (real run):

```
# an hmac is a fingerprint of a message made with a shared secret. same message and secret: same fingerprint; one changed character: a different one (the key k is made up)
$ printf 'hello' | openssl dgst -sha256 -hmac 'k'
SHA2-256(stdin)= 406e4b43f87095aa86ca6299d25e875921fefa180f02043bb29bec5681c0c2d0

$ printf 'hellp' | openssl dgst -sha256 -hmac 'k'
SHA2-256(stdin)= 9c09f468df11f131187be6362cbb571f233432f241624024d44c8540363e5dda

$ printf 'hello' | openssl dgst -sha256 -hmac 'k' -r | cut -d' ' -f1
406e4b43f87095aa86ca6299d25e875921fefa180f02043bb29bec5681c0c2d0
```

**How to read this output:** the first line prints a label, `SHA2-256(stdin)=`, then 64 hex characters. The second run changes one letter of the message (`hello` to `hellp`) and the whole digest is different: that is the property signing relies on. The third run adds `-r` and `cut` so that only the digest remains, which is what a script wants to put in a header. A note for later: the key given with `-hmac` appears in the command line, so on a shared machine other users can see it in the process list, and your shell keeps it in its history. For real secrets, read them from a file or an environment variable of a script, not from a typed command.
- Remember: the message must match byte for byte. A newline, a space or a different JSON key order changes the signature.

**2. The webhook signature: timestamp, dot, body.**

- What it does: builds the same signature the transfers service sends to notifications, by hand, and compares it with the service's own function.
- What every part means:

| Part | Meaning |
|---|---|
| `TS=1700000000` | a fixed timestamp for the demonstration (a real sender uses `$(date +%s)`) |
| `BODY='{...}'` | the JSON body, in single quotes so the shell leaves it alone |
| `printf '%s.%s' "$TS" "$BODY"` | joins the timestamp, a dot and the body, with no newline |
| `openssl dgst -sha256 -hmac '...' -r \| cut -d' ' -f1` | as in block 1; the result is the signature without the `sha256=` prefix |
| `docker compose exec -T notifications python3 -c "..."` | run Python inside the notifications container ([section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down) explained `exec -T`) |
| `from common.signing import sign` | the service's own signing function, the one the transfers service calls |
| `sign(secret, ts, body)` | returns `sha256=` followed by the hex digest |

- Example and output (real run):

```
# what the webhook between transfers and notifications signs: the timestamp, a dot, then the body (the secret is the made-up one of the compose file)
$ TS=1700000000; BODY='{"id":"d09-evt-0","transfer_id":"t0","message":"demo"}'; printf '%s.%s' "$TS" "$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
be39153052765e64796eb87cd2661654a9072373c5b6c472b0d6221de83610b2

# the service's own function gives the same value, with sha256= in front
$ docker compose exec -T notifications python3 -c "from common.signing import sign; print(sign('whsec-made-up-test-value', '1700000000', b'{\"id\":\"d09-evt-0\",\"transfer_id\":\"t0\",\"message\":\"demo\"}'))"
sha256=be39153052765e64796eb87cd2661654a9072373c5b6c472b0d6221de83610b2
```

**How to read this output:** the first line is the digest made by `openssl` on the host; the second is the digest made by the service's Python code inside the container. They are the same 64 characters, and the service's version has `sha256=` in front. That proves the `openssl` command and the service agree on the rule, which is the whole point of knowing the command: when a real signature does not verify, you can recompute it by hand and see which side is wrong.
- Remember: sign the **exact bytes** that go on the wire. If a framework re-formats the JSON before you hash it, the receiver, which hashes the raw bytes it received, will disagree.

**3. `sign_and_send.sh`: sign, send, and see the answer.**

- What it does: signs a body with `openssl`, posts it to the notifications service with `curl`, and prints the answer with the status code. The script is shown in full in [section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full).
- What every part means:

| Part | Meaning |
|---|---|
| `sign_and_send.sh '{"id":...}'` | the body to send; the secret and the timestamp are optional second and third arguments, with the made-up secret and the present time as defaults |
| `-X POST http://127.0.0.1:20901/events` | inside the script: a POST to the published port of the notifications service |
| `-H "X-Webhook-Timestamp: $ts"` and `-H "X-Webhook-Signature: sha256=$sig"` | the two headers the receiver reads |
| `--data-binary "$body"` | send the body exactly as given: `-d` would be fine for this one-line body, but `--data-binary` is the habit that never changes a byte (see [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer)) |
| `-w '  [%{http_code}]\n'` | print the status code after the body |

- Example and output (real run): the same event sent twice.

```
# send a correctly signed event with the helper script (the body is sent with --data-binary so that not one byte changes)
$ /tmp/d09-work/sign_and_send.sh '{"id":"d09-evt-1","transfer_id":"t1","message":"first event"}'
{"status":"stored"}  [200]

# the same event again: the receiver recognises the event id and ignores it (idempotency)
$ /tmp/d09-work/sign_and_send.sh '{"id":"d09-evt-1","transfer_id":"t1","message":"first event"}'
{"status":"duplicate_ignored"}  [200]
```

**How to read this output:** the first call answers `{"status":"stored"}` with status 200: the signature and the timestamp were good and the event is new. The second call has the same event id (`d09-evt-1`) and answers `{"status":"duplicate_ignored"}`, also 200. The signature is still valid, because the same body and the same second give the same signature, but the receiver remembers event ids and does nothing twice. That is **idempotency** ([doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)): a sender can safely retry a webhook after a timeout, because a repeat is harmless. Note that the status is 200 for the duplicate, not an error: the sender must be told "received", or it would keep retrying.

**4. What the receiver rejects, and why.**

- What it does: four ways to send a request that must not be accepted, each with its own answer.
- What every part means:

| Case | What was changed | Why it fails |
|---|---|---|
| signed with `another-made-up-secret` | the key | the receiver computes the signature with its own secret and gets a different value |
| timestamp 1000 seconds old (`$(($(date +%s) - 1000))`: the present time minus 1000), signed correctly for it | the time | the signature is right, but the age is above the 300-second window, so the replay of an old message is refused before the signature is even compared |
| signed for one body, sent with another | the body | the signature belongs to the other body |
| no signature headers at all | everything | nothing to check, so the request is refused |

- Example and output (real run):

```
# signed with another secret: rejected
$ /tmp/d09-work/sign_and_send.sh '{"id":"d09-evt-2","transfer_id":"t2","message":"wrong key"}' another-made-up-secret
{"detail":"signature does not match"}  [401]

# a timestamp from 1000 seconds ago, correctly signed for that timestamp: rejected, the window is 300 seconds
$ /tmp/d09-work/sign_and_send.sh '{"id":"d09-evt-3","transfer_id":"t3","message":"old"}' whsec-made-up-test-value $(($(date +%s) - 1000))
{"detail":"timestamp is outside the allowed window"}  [401]

# signed for one body, sent with another: rejected
$ TS=$(date +%s); SIG=$(printf '%s.%s' "$TS" '{"id":"d09-evt-4","transfer_id":"t4","message":"signed this"}' | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1); curl -sS -w '  [%{http_code}]\n' -X POST http://127.0.0.1:20901/events -H "X-Webhook-Timestamp: $TS" -H "X-Webhook-Signature: sha256=$SIG" --data-binary '{"id":"d09-evt-4","transfer_id":"t4","message":"sent this"}'
{"detail":"signature does not match"}  [401]

# no signature headers at all
$ curl -sS -w '  [%{http_code}]\n' -X POST http://127.0.0.1:20901/events -d '{"id":"d09-evt-5"}'
{"detail":"missing signature headers"}  [401]
```

**How to read this output:** every case answers `401`, and the `detail` text says which check stopped it: `signature does not match` (twice, for the wrong key and for the changed body), `timestamp is outside the allowed window`, `missing signature headers`. These are the messages of `verify()` in `common/signing.py`. The receiver logs the same reason (`event=rejected reason=...`); [section 9](#9-reading-the-logs-of-several-services) shows those log lines. Note that the receiver answers with the reason because this is a learning setup; a public service often answers only with a bare 401, so that an attacker learns nothing about which check failed.
- Remember: a 401 on a webhook is almost always one of three things: the wrong secret, a changed body, or a clock that is more than the window away from the sender's.

**5. Reading what the receiver kept.**

- What it does: asks the gateway for the stored notifications and keeps three fields of each.
- What every part means:

| Part | Meaning |
|---|---|
| `curl -sS http://127.0.0.1:20900/notifications` | the gateway forwards this read to the notifications service |
| `-H 'X-API-Key: key-made-up-test-value'` | the gateway's API key (made up) |
| `jq -c '.[] \| {event_id, transfer_id, message}'` | for each element of the list, build a small object with three fields; `-c` prints each on one line |

- Example and output (real run):

```
# what the receiver kept, read through the gateway
$ curl -sS http://127.0.0.1:20900/notifications -H 'X-API-Key: key-made-up-test-value' | jq -c '.[] | {event_id, transfer_id, message}'
{"event_id":"d09-evt-1","transfer_id":"t1","message":"first event"}
```

**How to read this output:** one event is stored: `d09-evt-1`. The duplicate was ignored, and the four rejected requests left nothing behind, so the list has exactly one entry. That is the check that matters after a rejection test: the bad requests must have no effect.

**6. `openssl rand` and a file digest.**

- What it does: `openssl rand -hex 6` prints 6 random bytes as 12 hex characters, good for a test id or a request id. `openssl dgst -sha256 -r FILE` prints the SHA-256 of a file, used to check that a file arrived unchanged.
- What every part means:

| Part | Meaning |
|---|---|
| `openssl rand -hex 6` | 6 random bytes, written in hexadecimal |
| `\| wc -c` | count the characters: 12 hex characters plus the newline is 13 |
| `openssl dgst -sha256 -r FILE` | the SHA-256 digest of the file |
| `\| cut -c1-20` | keep only the first 20 characters, to keep the line short |

- Example and output (real run):

```
# two more openssl commands that show up in service work: a random id and a file checksum
$ openssl rand -hex 6 | wc -c
13

$ openssl dgst -sha256 -r /tmp/d09-work/wait_healthy.sh | cut -c1-20
93ab495ceb60fbd95d56
```

**How to read this output:** `13` is 12 characters and a newline. The second command printed the first 20 characters of the digest of `wait_healthy.sh`; if one character of the file changed, all of the digest would change. `openssl base64` and `openssl base64 -d` (an encoding, not encryption) were shown with the login header in [section 3](09%20microservices%20commands_1.md#3-curl-make-a-call-and-read-the-answer).
- Remember: `rand` is for ids and test values. For real secrets use the tool your platform provides ([doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)), and never paste a real secret into a shell history.

### Connecting back

The simple version said the sender sends a fingerprint of the message mixed with a secret, and the receiver recomputes it. The runs showed exactly that: the hand-made `openssl` digest equals the digest of the service's code, and a new key, a new body or an old timestamp each gave a 401. The wax-seal story matches too: the seal is the secret, the letter is the body, and the date rule is the 300-second window. The next section reads the logs in which the receiver wrote down each of these decisions.

---

## 9. Reading the logs of several services

### Simple version

Each service writes one line for everything notable it does. With four services you have four streams of lines, and the useful question is "what happened, in what order, across all of them?". `docker compose logs` reads the lines of the services of a project, puts the service name in front of each, and merges them by time. Because the lines are plain text, the old text tools (`grep` to select, `sed` to cut, `sort` and `uniq -c` to count) can answer questions such as "how many requests did each service handle, and with which status?".

### Real-life example

Four shop assistants each keep a notebook of what they did, with the time written in front of every entry. To find out what happened when a customer complained, you do not read one notebook; you open all four at the right hour and read them side by side, sorted by time. `docker compose logs` is the person who stacks the four notebooks for you.

### Real-world use case

When a call through the gateway fails, the first minutes of the on-call work are log reading: what did the gateway say, did the downstream service get the call, was there a timeout, a rejection, an error? In production the logs are collected by a log system and searched there ([doc 07 section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)), but the habit, and the commands on one machine, are the same, and the same lines can be read with `kubectl logs` later in the series ([doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)).

### Technical deep dive: proven for real

The services write lines such as `18:32:50.441 service=gateway cid=d09-follow-1 event=call target=accounts ... outcome=ok ms=5`: a time, then `key=value` pairs. The `key=value` form is chosen on purpose, so that `grep 'cid=...'` and `awk` can find a field without a JSON parser ([doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)). Lines that begin with `INFO:` are written by the web server itself (one per request) and have no id.

**1. `docker compose logs`: read the services, with or without a prefix.**

- What it does: prints the stored output of the containers of the project. It reads from the engine, so it also works for containers that have stopped.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose logs` | the logs of all services of the project (the project comes from `COMPOSE_PROJECT_NAME`, see [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)) |
| `--tail 2` | only the last 2 lines of each service (the default is all of them) |
| `--no-log-prefix` | leave out the `service-1  \|` prefix at the start of each line |
| `-t` | add the timestamp that Docker itself recorded when it received the line |
| `--since 30s` | only lines newer than 30 seconds (`10m`, `1h` or a time such as `2026-12-29T18:00:00` also work) |
| `gateway transfers` | the names of the services to read; nothing means all |
| `\| wc -l` | count the lines |

- Example and output (real run):

```
# the last 2 lines of every service, the service name in front of each line, interleaved by time
$ docker compose logs --tail 2
gateway-1  | INFO:     127.0.0.1:44956 - "GET /healthz HTTP/1.1" 200 OK
gateway-1  | INFO:     127.0.0.1:44988 - "GET /healthz HTTP/1.1" 200 OK
accounts-1  | INFO:     127.0.0.1:44926 - "GET /healthz HTTP/1.1" 200 OK
accounts-1  | INFO:     127.0.0.1:44968 - "GET /healthz HTTP/1.1" 200 OK
transfers-1  | INFO:     127.0.0.1:44942 - "GET /healthz HTTP/1.1" 200 OK
transfers-1  | INFO:     127.0.0.1:44978 - "GET /healthz HTTP/1.1" 200 OK
notifications-1  | INFO:     127.0.0.1:44940 - "GET /healthz HTTP/1.1" 200 OK
notifications-1  | INFO:     127.0.0.1:44974 - "GET /healthz HTTP/1.1" 200 OK

# one or two services only, without the name prefix, with docker's own timestamps
$ docker compose logs --no-log-prefix -t --tail 2 notifications
2026-12-29T18:32:42.990165038Z INFO:     127.0.0.1:44940 - "GET /healthz HTTP/1.1" 200 OK
2026-12-29T18:32:48.328735964Z INFO:     127.0.0.1:44974 - "GET /healthz HTTP/1.1" 200 OK

$ docker compose logs --no-log-prefix --since 30s gateway transfers | wc -l
40
```

**How to read this output:** the first command shows the last two lines of every service, each starting with the service name and a bar. All eight lines are health checks (`GET /healthz`) made every five seconds by Docker itself ([section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)): a quiet service is mostly health checks. The second command asks for only `notifications`, with no prefix and with Docker's own timestamps in front (the `2026-12-29T18:32:42...Z` part; the `Z` means UTC). The third counts 40 lines written by the gateway and transfers services in the last 30 seconds.
- Remember: logs are shown per service, so a single `docker compose logs` over a long time can be huge; always add `--tail` or `--since`.

**2. `docker logs`: the same through the container name.**

- What it does: the engine's own command for one container; it does not know about services, so you give the full container name.
- What every part means:

| Part | Meaning |
|---|---|
| `docker logs` | print the logs of one container ([doc 06 section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) has the full list of flags) |
| `--tail 1` | the last line |
| `d09-accounts-gateway-1` | the container name that Compose made: project, service, instance number |

- Example and output (real run):

```
# the same through docker itself, by container name
$ docker logs --tail 1 d09-accounts-gateway-1
INFO:     127.0.0.1:44988 - "GET /healthz HTTP/1.1" 200 OK
```

**How to read this output:** the same kind of line, taken from the gateway container by its name. Use `docker logs` for one container you already know, and `docker compose logs` when you want to read the services of a project side by side.

**3. `docker compose logs -f`: follow live while you make a request.**

- What it does: keeps the command open and prints new lines as they arrive. Press Ctrl+C to stop. In a script that must finish, wrap it in `timeout`.
- What every part means:

| Part | Meaning |
|---|---|
| `-f` | follow: keep printing new lines |
| `--tail 0` | start from now, show no old lines |
| `gateway accounts` | follow two services only |
| `(timeout 5 ... > FILE 2>&1 &)` | run in the background for 5 seconds, then stop it; the output goes to a file; this stands in for pressing Ctrl+C |
| `sleep 1; curl ...` | wait until the follower is listening, then make a request with the id `d09-follow-1` |
| `-s -o /dev/null` | curl keeps quiet and throws the answer away; only the logs matter |

- Example and output (real run):

```
# follow two services live while a request is made from the same shell (timeout stands in for ctrl+c)
$ (timeout 5 docker compose logs -f --tail 0 gateway accounts > /tmp/d09-work/follow.txt 2>&1 &); sleep 1; curl -s -o /dev/null http://127.0.0.1:20900/accounts/3 -H 'X-API-Key: key-made-up-test-value' -H 'X-Correlation-ID: d09-follow-1'; sleep 5; cat /tmp/d09-work/follow.txt
accounts-1  | 18:32:50.440 service=accounts cid=d09-follow-1 event=request method=GET path=/accounts/3 status=200 ms=1.6
accounts-1  | INFO:     172.18.0.5:41056 - "GET /accounts/3 HTTP/1.1" 200 OK
gateway-1   | 18:32:50.441 service=gateway cid=d09-follow-1 event=call target=accounts method=GET path=/accounts/3 attempt=1 outcome=ok ms=5
gateway-1   | 18:32:50.442 service=gateway cid=d09-follow-1 event=request method=GET path=/accounts/3 status=200 ms=6.6
gateway-1   | INFO:     172.18.0.1:57800 - "GET /accounts/3 HTTP/1.1" 200 OK
accounts-1  | INFO:     127.0.0.1:34958 - "GET /healthz HTTP/1.1" 200 OK
gateway-1   | INFO:     127.0.0.1:34986 - "GET /healthz HTTP/1.1" 200 OK
```

**How to read this output:** seven lines arrived while the follower was open. Four belong to the request `d09-follow-1`. The accounts service wrote `event=request ... path=/accounts/3 status=200 ms=1.6`. The gateway wrote an `event=call target=accounts ... outcome=ok ms=5` line (its call to accounts took 5 ms, seen from the gateway) and an `event=request ... status=200 ms=6.6` line (the whole request, seen from the gateway). The two lines that start with `INFO:` for `GET /accounts/3` are the web servers' own access lines: they have no id and come from two different addresses, `172.18.0.5` (the gateway calling accounts, an address on the Compose network) and `172.18.0.1` (curl coming in from the host, through the network's gateway address). The last two `GET /healthz` lines are Docker's health checks arriving while the follower runs. The gateway's total, 6.6 ms, contains the 5 ms of the call, which contains the 1.6 ms the accounts service needed: times nest.
- Remember: without `--tail 0` the follower first prints the whole history. For a long-running service that is a screenful of old lines before the new ones.

**4. Counting with `grep`, `sed`, `sort` and `uniq -c`.**

- What it does: turns the logs into answers. This one counts requests per service and status.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose logs --no-log-prefix` | all lines, no prefix |
| `\| grep 'event=request'` | keep only the lines where a service reports one handled request |
| `\| sed -E 's/.* service=([a-z]+) .*status=([0-9]+).*/\1 \2/'` | replace each whole line by two words: the text captured by the first group (the service name) and the second (the status); `-E` allows the `( )` groups |
| `\| sort` (here `sort -k2,2 -k1,1nr` at the end) | sort first by the second word (the status), then by the count, largest first |
| `\| uniq -c` | collapse equal neighbouring lines and put the count in front; the input must be sorted first |

- Example and output (real run):

```
# the logs are plain text lines, so grep, sed, sort and uniq answer questions: how many requests per service and status
$ docker compose logs --no-log-prefix | grep 'event=request' | sed -E 's/.* service=([a-z]+) .*status=([0-9]+).*/\1 \2/' | sort | uniq -c | sort -k2,2 -k1,1nr
      9 accounts 200
      6 gateway 200
      1 gateway 201
      1 gateway 401
      1 gateway 504
      5 notifications 200
      4 notifications 401
      1 transfers 201
```

**How to read this output:** each row is a count, a service and a status: the gateway answered 200 six times, 201 once (a created transfer), 401 once (a wrong API key, [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services)) and 504 once (the paused accounts service, [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services)); notifications answered 200 five times and 401 four times, which are the four rejected webhooks of [section 8](#8-signing-and-checking-a-request-with-openssl). The numbers are a cross-check on the earlier sections: the logs agree with the runs.
- Remember: `uniq -c` only merges neighbours, so it must come after `sort`. Forgetting that gives a list of 1s.

**5. The slowest requests, and everything that went wrong.**

- What it does: the first command ranks requests by their time with `awk`; the second lists the lines that report a failure.
- What every part means:

| Part | Meaning |
|---|---|
| `awk '{for (i = 1; i <= NF; i++) if ($i ~ /^ms=/) {...}}'` | for each line, loop over its words (`NF` is the number of fields); when a word starts with `ms=`, take it |
| `split($i, a, "=")` | cut the word at the `=`, so that `a[2]` is the number |
| `print a[2], $2, $5, $6, $7` | print the time, then the service, the method, the path and the status (fields 2, 5, 6 and 7 of this line format) |
| `sort -rn \| head -3` | sort numerically, largest first, keep three |
| `grep -E 'outcome=(timeout\|unreachable\|error)\|event=(rejected\|upstream_failed)'` | with `-E`, `\|` inside the quotes means "or": keep the lines that report a failed call or a rejection |
| `cut -c1-150 \| head -8` | keep the first 150 characters of the first 8 lines |

- Example and output (real run):

```
# the three slowest requests seen by any service
$ docker compose logs --no-log-prefix | grep 'event=request' | awk '{for (i = 1; i <= NF; i++) if ($i ~ /^ms=/) { split($i, a, "="); print a[2], $2, $5, $6, $7 }}' | sort -rn | head -3
6894.7 service=gateway method=GET path=/accounts/1 status=504
47.3 service=gateway method=POST path=/transfers status=201
42.0 service=transfers method=POST path=/transfers status=201
```

```
# everything that went wrong: lines with an outcome other than ok, a rejected call, or a failed upstream
$ docker compose logs --no-log-prefix | grep -E 'outcome=(timeout|unreachable|error)|event=(rejected|upstream_failed)' | cut -c1-150 | head -8
18:32:08.533 service=notifications cid=adfb23be9942 event=rejected reason=signature does not match
18:32:08.556 service=notifications cid=aaa48eac219c event=rejected reason=timestamp is outside the allowed window
18:32:08.585 service=notifications cid=d1c698d43274 event=rejected reason=signature does not match
18:32:08.601 service=notifications cid=87a06a41e6e8 event=rejected reason=missing signature headers
18:32:19.678 service=gateway cid=d09-trace-0002 event=rejected reason=bad or missing api key
18:32:26.929 service=gateway cid=d09-trace-0003 event=call target=accounts method=GET path=/accounts/1 attempt=1 outcome=timeout ms=2002
18:32:29.305 service=gateway cid=d09-trace-0003 event=call target=accounts method=GET path=/accounts/1 attempt=2 outcome=timeout ms=2003
18:32:31.819 service=gateway cid=d09-trace-0003 event=call target=accounts method=GET path=/accounts/1 attempt=3 outcome=timeout ms=2004
```

**How to read this output:** the slowest request seen by any service took 6894.7 ms: a gateway read of `/accounts/1` that ended with 504 (the paused accounts service: three attempts of about 2 seconds plus the waits between them, [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services)). The next two are the transfer that moved money, 47.3 ms at the gateway and 42.0 ms in the transfers service: the gateway's time contains the transfers service's time, which is the first thing to know when reading these numbers. The failure list shows four webhook rejections with their reasons, a rejected API key at the gateway, and the first lines of the timeout ladder (attempt 1, 2, 3 each with `outcome=timeout ms=200x`).
- Remember: a time in a log line is the time **seen by that service**. The gateway's number includes everything downstream, so the difference between the gateway's and the next service's time is the cost of the call itself plus the gateway's own work.

### Connecting back

The simple version said four notebooks stacked by time, plus text tools to ask questions. The commands did that: `docker compose logs` stacked the four services, `--tail`, `--since` and the service names chose how much, `-f` followed live, and `grep | sed | sort | uniq -c` turned lines into counts that matched what the earlier sections had done on purpose. The next section looks at a different kind of line, the health check, and what it does and does not prove.
