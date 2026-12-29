# 09 microservices commands: solved practice questions
# each question runs on its own and starts what it needs: the tiny test server echo_server.py, the load tool loadtest.py, a small compose project
# run one question at a time (copy its commands) or the whole file with: bash "09 microservices commands.sh"
# it needs a bash shell (linux, macos, wsl or git bash on windows), curl, jq, openssl and python 3.10 or newer; question 5 also needs docker
# before you start, set CMDS to the folder microservices/commands of your copy of the devops repo, for example:
#   export CMDS="$HOME/devops/microservices/commands"
# the test server uses port 20903 and question 5 needs no host port at all, so keep 20903 free
# question 5 uses the base image pybase:2, a stand-in built on the machine that wrote this doc, because docker hub was not reachable there
# on your own machine write python:3.13-slim wherever pybase:2 appears, the commands are the same
# every secret, key and login in this file is a made-up test value, do not use them anywhere real
# the multi-line blocks that start with : <<'NOTES' and end with NOTES are shell comments (a here-document given to the no-op command), the same job the triple-quote notes do in python files
# a here-document is used instead of : ' so that the commands inside the blocks may hold apostrophes
# the outputs were printed when each question was run for real; times, ids and the order of lines can differ a little on your machine
# question 8 works on log lines that the question writes itself with a heredoc, they are made up, only the commands are real

#1. start the test server and make a get, a post with a json body, a header and a login, reading status and timing.
# start the test server
nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
# a plain get
curl -s http://127.0.0.1:20903/hello
# status line and one header, with -i
curl -si http://127.0.0.1:20903/hello | grep -E '^HTTP|^Content-Type'
# a post with a json body and two headers
curl -s -X POST http://127.0.0.1:20903/orders -H 'Content-Type: application/json' -H 'X-Demo: yes' -d '{"item":"pen","qty":2}'
# status and timing only
curl -s -o /dev/null -w 'status %{http_code}, connect %{time_connect}s, total %{time_total}s\n' http://127.0.0.1:20903/hello
# the request lines that -v shows
curl -sv http://127.0.0.1:20903/hello 2>&1 | grep -E '^[<>] (GET|HTTP|Host)'
# a login, without and with -u
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:20903/secret; curl -s -u demo:made-up-pass http://127.0.0.1:20903/secret; echo
# stop the server
kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
: <<'NOTES'
the test server answers every method and describes the request it got
-s hides the progress meter, -i adds the status line and headers, -v shows the request that was sent
-X sets the method, -H adds a header, -d sends a body
-w prints facts after the transfer, the times will differ on your machine
-u sends a basic login, without it the server answers 401

try_it_out 1: start the test server
    command:
        nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
    output:
        test server started

try_it_out 2: a plain get
    command:
        curl -s http://127.0.0.1:20903/hello
    output:
        {"method": "GET", "path": "/hello", "body_bytes": 0, "body": "", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*"}}

try_it_out 3: status line and one header, with -i
    command:
        curl -si http://127.0.0.1:20903/hello | grep -E '^HTTP|^Content-Type'
    output:
        HTTP/1.1 200 OK
        Content-Type: application/json

try_it_out 4: a post with a json body and two headers
    command:
        curl -s -X POST http://127.0.0.1:20903/orders -H 'Content-Type: application/json' -H 'X-Demo: yes' -d '{"item":"pen","qty":2}'
    output:
        {"method": "POST", "path": "/orders", "body_bytes": 22, "body": "{\"item\":\"pen\",\"qty\":2}", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*", "content-type": "application/json", "x-demo": "yes"}}

try_it_out 5: status and timing only
    command:
        curl -s -o /dev/null -w 'status %{http_code}, connect %{time_connect}s, total %{time_total}s\n' http://127.0.0.1:20903/hello
    output:
        status 200, connect 0.000150s, total 0.001163s

try_it_out 6: the request lines that -v shows
    command:
        curl -sv http://127.0.0.1:20903/hello 2>&1 | grep -E '^[<>] (GET|HTTP|Host)'
    output:
        > GET /hello HTTP/1.1
        > Host: 127.0.0.1:20903
        < HTTP/1.1 200 OK

try_it_out 7: a login, without and with -u
    command:
        curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:20903/secret; curl -s -u demo:made-up-pass http://127.0.0.1:20903/secret; echo
    output:
        401
        {"secret": "a made-up secret"}

try_it_out 8: stop the server
    command:
        kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
    output:
        stopped
NOTES

#2. provoke the curl exit codes 7, 6, 22 and 28, and retry a call that fails twice.
# nothing is listening yet: exit code 7
curl -sS --max-time 3 http://127.0.0.1:20903/; echo "exit code $?"
# a name that does not exist: exit code 6
curl -sS --max-time 5 http://no-such-host.invalid/; echo "exit code $?"
# start the test server
nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
# a 404 with and without -f
curl -s -o /dev/null http://127.0.0.1:20903/status/404; echo "without -f: exit code $?"; curl -sS -f -o /dev/null http://127.0.0.1:20903/status/404; echo "with -f: exit code $?"
# a slow answer and a time limit: exit code 28
curl -sS --max-time 1 http://127.0.0.1:20903/slow/3; echo "exit code $?"
# a call that fails twice, then retries
curl -s http://127.0.0.1:20903/reset > /dev/null; curl -sS -o /tmp/d09p-f.out --retry 3 --retry-delay 1 http://127.0.0.1:20903/flaky; echo "exit code $?"; cat /tmp/d09p-f.out; echo
# clean up
kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped; rm -f /tmp/d09p-f.out
: <<'NOTES'
7 means nothing listens at that port, 6 means the name does not exist
22 only appears with -f, without it a 404 is exit code 0
28 means the time limit of --max-time ran out
--retry repeats timeouts and 5xx statuses, the test server answers 503 twice and then 200
-o with a real file is used here, because -o /dev/null together with --retry failed on the machine that wrote this doc

try_it_out 1: nothing is listening yet: exit code 7
    command:
        curl -sS --max-time 3 http://127.0.0.1:20903/; echo "exit code $?"
    output:
        curl: (7) Failed to connect to 127.0.0.1 port 20903 after 0 ms: Couldn't connect to server
        exit code 7

try_it_out 2: a name that does not exist: exit code 6
    command:
        curl -sS --max-time 5 http://no-such-host.invalid/; echo "exit code $?"
    output:
        curl: (6) Could not resolve host: no-such-host.invalid
        exit code 6

try_it_out 3: start the test server
    command:
        nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
    output:
        test server started

try_it_out 4: a 404 with and without -f
    command:
        curl -s -o /dev/null http://127.0.0.1:20903/status/404; echo "without -f: exit code $?"; curl -sS -f -o /dev/null http://127.0.0.1:20903/status/404; echo "with -f: exit code $?"
    output:
        without -f: exit code 0
        curl: (22) The requested URL returned error: 404
        with -f: exit code 22

try_it_out 5: a slow answer and a time limit: exit code 28
    command:
        curl -sS --max-time 1 http://127.0.0.1:20903/slow/3; echo "exit code $?"
    output:
        curl: (28) Operation timed out after 1001 milliseconds with 0 bytes received
        exit code 28

try_it_out 6: a call that fails twice, then retries
    command:
        curl -s http://127.0.0.1:20903/reset > /dev/null; curl -sS -o /tmp/d09p-f.out --retry 3 --retry-delay 1 http://127.0.0.1:20903/flaky; echo "exit code $?"; cat /tmp/d09p-f.out; echo
    output:
        exit code 0
        {"ok": true, "call": 3}

try_it_out 7: clean up
    command:
        kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped; rm -f /tmp/d09p-f.out
    output:
        stopped
NOTES

#3. read a json answer with jq and with python, test a value, and build a body without quoting mistakes.
# start the test server
nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
# pretty-print the answer to a post
curl -s -X POST http://127.0.0.1:20903/orders -d '{"item":"pen","qty":2}' | jq .
# one field as plain text
curl -s -X POST http://127.0.0.1:20903/orders -d '{"item":"pen","qty":2}' | jq -r '.method'
# a field inside the body string
curl -s -X POST http://127.0.0.1:20903/orders -d '{"item":"pen","qty":2}' | jq '.body | fromjson | .qty * 10'
# a test for a script: exit code of jq -e
curl -s -X POST http://127.0.0.1:20903/orders -d 'abc' | jq -e '.body_bytes > 100' > /dev/null; echo "exit code $?"
# without jq
curl -s http://127.0.0.1:20903/hello | python3 -m json.tool
# build a body from shell values
item='red pen'; jq -n --arg item "$item" --argjson qty 3 '{item: $item, qty: $qty}'
# clean up
kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
: <<'NOTES'
jq . pretty-prints, jq -r prints text without quotes
the test server returns the body it received as a string in the field body, fromjson turns it back into json
jq -e sets the exit code from the result: 0 for true, 1 for false or null
python3 -m json.tool is the fallback when jq is not installed
jq -n --arg builds a body from shell values and quotes them for you

try_it_out 1: start the test server
    command:
        nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
    output:
        test server started

try_it_out 2: pretty-print the answer to a post
    command:
        curl -s -X POST http://127.0.0.1:20903/orders -d '{"item":"pen","qty":2}' | jq .
    output:
        {
          "method": "POST",
          "path": "/orders",
          "body_bytes": 22,
          "body": "{\"item\":\"pen\",\"qty\":2}",
          "headers": {
            "user-agent": "curl/8.5.0",
            "accept": "*/*",
            "content-type": "application/x-www-form-urlencoded"
          }
        }

try_it_out 3: one field as plain text
    command:
        curl -s -X POST http://127.0.0.1:20903/orders -d '{"item":"pen","qty":2}' | jq -r '.method'
    output:
        POST

try_it_out 4: a field inside the body string
    command:
        curl -s -X POST http://127.0.0.1:20903/orders -d '{"item":"pen","qty":2}' | jq '.body | fromjson | .qty * 10'
    output:
        20

try_it_out 5: a test for a script: exit code of jq -e
    command:
        curl -s -X POST http://127.0.0.1:20903/orders -d 'abc' | jq -e '.body_bytes > 100' > /dev/null; echo "exit code $?"
    output:
        exit code 1

try_it_out 6: without jq
    command:
        curl -s http://127.0.0.1:20903/hello | python3 -m json.tool
    output:
        {
            "method": "GET",
            "path": "/hello",
            "body_bytes": 0,
            "body": "",
            "headers": {
                "user-agent": "curl/8.5.0",
                "accept": "*/*"
            }
        }

try_it_out 7: build a body from shell values
    command:
        item='red pen'; jq -n --arg item "$item" --argjson qty 3 '{item: $item, qty: $qty}'
    output:
        {
          "item": "red pen",
          "qty": 3
        }

try_it_out 8: clean up
    command:
        kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
    output:
        stopped
NOTES

#4. sign a body with openssl, compare with python, and show that one changed character changes the signature.
# sign with openssl
TS=1700000000; BODY='{"id":"e1"}'; printf '%s.%s' "$TS" "$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
# the same with python
python3 -c "import hmac, hashlib; print(hmac.new(b'whsec-made-up-test-value', b'1700000000.{\"id\":\"e1\"}', hashlib.sha256).hexdigest())"
# one changed character
TS=1700000000; BODY='{"id":"e2"}'; printf '%s.%s' "$TS" "$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
# echo adds a newline and changes the signature
TS=1700000000; BODY='{"id":"e1"}'; echo "$TS.$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
# base64 is an encoding, not a secret
printf 'demo:made-up-pass' | openssl base64; echo ZGVtbzptYWRlLXVwLXBhc3M= | openssl base64 -d; echo
# a random id
openssl rand -hex 6 | wc -c
: <<'NOTES'
an hmac is a fingerprint of a message made with a shared secret
the webhook rule of the series is timestamp, a dot, the body
printf adds no newline, echo does, and the extra byte gives another signature
python hmac must give the same digest as openssl
the secret is made up, never type a real secret into a command line

try_it_out 1: sign with openssl
    command:
        TS=1700000000; BODY='{"id":"e1"}'; printf '%s.%s' "$TS" "$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
    output:
        34ad51517ff14eb8072d0a5aa2d5b93b4576032db8871823795d246a60adcbc9

try_it_out 2: the same with python
    command:
        python3 -c "import hmac, hashlib; print(hmac.new(b'whsec-made-up-test-value', b'1700000000.{\"id\":\"e1\"}', hashlib.sha256).hexdigest())"
    output:
        34ad51517ff14eb8072d0a5aa2d5b93b4576032db8871823795d246a60adcbc9

try_it_out 3: one changed character
    command:
        TS=1700000000; BODY='{"id":"e2"}'; printf '%s.%s' "$TS" "$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
    output:
        f929473446c96933614b11b4e0a71ad83dd365da00d91cc2ba58502a471de2b2

try_it_out 4: echo adds a newline and changes the signature
    command:
        TS=1700000000; BODY='{"id":"e1"}'; echo "$TS.$BODY" | openssl dgst -sha256 -hmac 'whsec-made-up-test-value' -r | cut -d' ' -f1
    output:
        36476dec8710efd684434c857e0a886ca4189ceacb8840366a80340623b80ff8

try_it_out 5: base64 is an encoding, not a secret
    command:
        printf 'demo:made-up-pass' | openssl base64; echo ZGVtbzptYWRlLXVwLXBhc3M= | openssl base64 -d; echo
    output:
        ZGVtbzptYWRlLXVwLXBhc3M=
        demo:made-up-pass

try_it_out 6: a random id
    command:
        openssl rand -hex 6 | wc -c
    output:
        13
NOTES

#5. start two compose services, check the name lookup between them, wait for health and clean up.
# write the compose file
rm -rf /tmp/d09p5 && mkdir -p /tmp/d09p5 && cd /tmp/d09p5 && cat > compose.yaml <<'EOF'
name: d09p-demo
services:
  web:
    image: pybase:2
    command: ["python3", "-m", "http.server", "8000"]
    healthcheck:
      test: ["CMD", "python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/', timeout=2)"]
      interval: 2s
      timeout: 3s
      retries: 3
  client:
    image: pybase:2
    command: ["sleep", "300"]
EOF
cat compose.yaml
# the services of the project
cd /tmp/d09p5 && docker compose config --services
# start and wait for health
cd /tmp/d09p5 && docker compose up -d --wait > /dev/null 2>&1; echo "exit code $?"
# status of each service
cd /tmp/d09p5 && docker compose ps --format 'table {{.Service}}\t{{.Status}}'
# does the name resolve from inside
cd /tmp/d09p5 && docker compose exec -T client python3 -c "import socket; print('web resolves:', len(socket.gethostbyname_ex('web')[2]) > 0)"
# call web by name from the other container
cd /tmp/d09p5 && docker compose exec -T client python3 -c "import urllib.request; print(urllib.request.urlopen('http://web:8000/', timeout=2).status)"
# the health state docker knows
docker inspect --format '{{.Name}} {{.State.Health.Status}}' d09p-demo-web-1
# stop everything and check
cd /tmp/d09p5 && docker compose down -v > /dev/null 2>&1; docker ps -a --filter name=d09p- --format '{{.Names}}' | wc -l; rm -rf /tmp/d09p5
: <<'NOTES'
the file has two services: web serves files on port 8000 and has a health check, client only sleeps and is used to call web
docker compose config --services lists the services without starting anything
up -d --wait returns only when the web service is healthy, exit code 0 means yes
inside the network the name web resolves to the address of the other container, from the host it does not
docker inspect reads the health state that docker keeps
down -v removes the containers, the network and the volumes of the project

try_it_out 1: write the compose file
    command:
        rm -rf /tmp/d09p5 && mkdir -p /tmp/d09p5 && cd /tmp/d09p5 && cat > compose.yaml <<'EOF'
        name: d09p-demo
        services:
          web:
            image: pybase:2
            command: ["python3", "-m", "http.server", "8000"]
            healthcheck:
              test: ["CMD", "python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/', timeout=2)"]
              interval: 2s
              timeout: 3s
              retries: 3
          client:
            image: pybase:2
            command: ["sleep", "300"]
        EOF
        cat compose.yaml
    output:
        name: d09p-demo
        services:
          web:
            image: pybase:2
            command: ["python3", "-m", "http.server", "8000"]
            healthcheck:
              test: ["CMD", "python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/', timeout=2)"]
              interval: 2s
              timeout: 3s
              retries: 3
          client:
            image: pybase:2
            command: ["sleep", "300"]

try_it_out 2: the services of the project
    command:
        cd /tmp/d09p5 && docker compose config --services
    output:
        client
        web

try_it_out 3: start and wait for health
    command:
        cd /tmp/d09p5 && docker compose up -d --wait > /dev/null 2>&1; echo "exit code $?"
    output:
        exit code 0

try_it_out 4: status of each service
    command:
        cd /tmp/d09p5 && docker compose ps --format 'table {{.Service}}\t{{.Status}}'
    output:
        SERVICE   STATUS
        client    Up 2 seconds
        web       Up 2 seconds (healthy)

try_it_out 5: does the name resolve from inside
    command:
        cd /tmp/d09p5 && docker compose exec -T client python3 -c "import socket; print('web resolves:', len(socket.gethostbyname_ex('web')[2]) > 0)"
    output:
        web resolves: True

try_it_out 6: call web by name from the other container
    command:
        cd /tmp/d09p5 && docker compose exec -T client python3 -c "import urllib.request; print(urllib.request.urlopen('http://web:8000/', timeout=2).status)"
    output:
        200

try_it_out 7: the health state docker knows
    command:
        docker inspect --format '{{.Name}} {{.State.Health.Status}}' d09p-demo-web-1
    output:
        /d09p-demo-web-1 healthy

try_it_out 8: stop everything and check
    command:
        cd /tmp/d09p5 && docker compose down -v > /dev/null 2>&1; docker ps -a --filter name=d09p- --format '{{.Names}}' | wc -l; rm -rf /tmp/d09p5
    output:
        0
NOTES

#6. measure a slow route with loadtest.py: one caller, then five callers.
# start the test server
nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
# ten requests, one at a time
python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/slow/0.2 -n 10 -c 1
# ten requests, five at a time
python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/slow/0.2 -n 10 -c 5
# a cheap route, many requests
python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/hello -n 200 -c 10
# a route that fails: the statuses are counted
python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/status/503 -n 20 -c 2
# clean up
kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
: <<'NOTES'
the route /slow/0.2 sleeps 0.2 seconds, so ten requests one at a time take about 2 seconds
with five callers at once the same ten requests take about 0.4 seconds
wall time is the whole run, latency is the time of each request
p50 is the middle request, p95 and p99 are the slow end, with 10 requests they are both the slowest one
the numbers differ on every machine, the pattern does not
in the run printed here the 200 request test showed a p99 of about 1 second while p50 was 4 ms
a likely cause is that ten connections arrive at the same moment, the small listen queue of the test server overflows and the client retries after one second, this is a guess that was not checked

try_it_out 1: start the test server
    command:
        nohup python3 "$CMDS/echo_server.py" 20903 > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; sleep 1; echo "test server started"
    output:
        test server started

try_it_out 2: ten requests, one at a time
    command:
        python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/slow/0.2 -n 10 -c 1
    output:
        url          http://127.0.0.1:20903/slow/0.2
        requests     10   concurrency 1
        wall time    2.04 s   throughput 4.9 requests/s
        statuses     200:10
        latency ms   min 201.8  avg 204.0  p50 202.0  p95 220.0  p99 220.0  max 220.0

try_it_out 3: ten requests, five at a time
    command:
        python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/slow/0.2 -n 10 -c 5
    output:
        url          http://127.0.0.1:20903/slow/0.2
        requests     10   concurrency 5
        wall time    0.42 s   throughput 23.7 requests/s
        statuses     200:10
        latency ms   min 201.5  avg 204.8  p50 202.5  p95 219.9  p99 219.9  max 219.9

try_it_out 4: a cheap route, many requests
    command:
        python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/hello -n 200 -c 10
    output:
        url          http://127.0.0.1:20903/hello
        requests     200   concurrency 10
        wall time    1.15 s   throughput 174.5 requests/s
        statuses     200:200
        latency ms   min 1.4  avg 20.6  p50 3.8  p95 9.5  p99 1008.0  max 1026.2

try_it_out 5: a route that fails: the statuses are counted
    command:
        python3 "$CMDS/loadtest.py" http://127.0.0.1:20903/status/503 -n 20 -c 2
    output:
        url          http://127.0.0.1:20903/status/503
        requests     20   concurrency 2
        wall time    0.04 s   throughput 448.5 requests/s
        statuses     503:20
        latency ms   min 0.5  avg 3.4  p50 0.6  p95 24.2  p99 25.0  max 25.0

try_it_out 6: clean up
    command:
        kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
    output:
        stopped
NOTES

#7. use wait_healthy.sh on a server that starts late, and on one that never starts.
# start the server after 3 seconds
( sleep 3; exec python3 "$CMDS/echo_server.py" 20903 ) > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; echo "server will start in 3 seconds"
# wait for it
sh "$CMDS/wait_healthy.sh" http://127.0.0.1:20903/hello 10; echo "exit code $?"
# wait for a port where nothing listens
sh "$CMDS/wait_healthy.sh" http://127.0.0.1:20998/ 2; echo "exit code $?"
# clean up
kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
: <<'NOTES'
the server is started after a delay of three seconds in the background, so the wait prints 3 or 4 seconds
wait_healthy.sh asks once per second and stops at the first 2xx answer
the second call asks a port where nothing listens and gives up with exit code 1
curl -f inside the script is what turns a bad status into a failure

try_it_out 1: start the server after 3 seconds
    command:
        ( sleep 3; exec python3 "$CMDS/echo_server.py" 20903 ) > /dev/null 2>&1 < /dev/null & echo $! > /tmp/d09p.pid; echo "server will start in 3 seconds"
    output:
        server will start in 3 seconds

try_it_out 2: wait for it
    command:
        sh "$CMDS/wait_healthy.sh" http://127.0.0.1:20903/hello 10; echo "exit code $?"
    output:
        healthy after 4 s: http://127.0.0.1:20903/hello
        exit code 0

try_it_out 3: wait for a port where nothing listens
    command:
        sh "$CMDS/wait_healthy.sh" http://127.0.0.1:20998/ 2; echo "exit code $?"
    output:
        not healthy after 2 s: http://127.0.0.1:20998/
        exit code 1

try_it_out 4: clean up
    command:
        kill $(cat /tmp/d09p.pid) 2>/dev/null; rm -f /tmp/d09p.pid; echo stopped
    output:
        stopped
NOTES

#8. count, rank and trace log lines with grep, sed, sort, uniq and awk.
# write the sample log
rm -rf /tmp/d09p8 && mkdir -p /tmp/d09p8 && cd /tmp/d09p8 && cat > all.log <<'EOF'
18:00:01.100 service=gateway cid=aaa111 event=request method=GET path=/accounts/1 status=200 ms=12.5
18:00:01.095 service=accounts cid=aaa111 event=request method=GET path=/accounts/1 status=200 ms=3.1
18:00:02.300 service=transfers cid=bbb222 event=transfer_state transfer_id=t1 state=PENDING reason=-
18:00:02.310 service=accounts cid=bbb222 event=request method=POST path=/accounts/1/debit status=200 ms=4.0
18:00:02.330 service=notifications cid=bbb222 event=request method=POST path=/events status=200 ms=5.7
18:00:02.350 service=transfers cid=bbb222 event=request method=POST path=/transfers status=201 ms=48.2
18:00:02.360 service=gateway cid=bbb222 event=request method=POST path=/transfers status=201 ms=52.9
18:00:03.000 service=gateway cid=ccc333 event=rejected reason=bad or missing api key
18:00:03.001 service=gateway cid=ccc333 event=request method=GET path=/accounts/2 status=401 ms=0.7
18:00:09.500 service=gateway cid=ddd444 event=request method=GET path=/accounts/1 status=504 ms=6894.7
EOF
wc -l all.log
# requests per service and status
cd /tmp/d09p8 && grep 'event=request' all.log | sed -E 's/.* service=([a-z]+) .*status=([0-9]+).*/\1 \2/' | sort | uniq -c | sort -k2,2 -k1,1nr
# the two slowest requests
cd /tmp/d09p8 && grep 'event=request' all.log | awk '{for (i = 1; i <= NF; i++) if ($i ~ /^ms=/) { split($i, a, "="); print a[2], $2, $5, $6, $7 }}' | sort -rn | head -2
# everything that was rejected or failed
cd /tmp/d09p8 && grep -E 'event=rejected|status=(4|5)[0-9][0-9]' all.log | cut -c1-110
# the journey of one request id, in time order
cd /tmp/d09p8 && grep 'cid=bbb222' all.log | sort
# lines per service for that id
cd /tmp/d09p8 && grep 'cid=bbb222' all.log | sed -E 's/.* service=([a-z]+) .*/\1/' | sort | uniq -c | sort -rn
# clean up
rm -rf /tmp/d09p8; echo cleaned
: <<'NOTES'
the question writes ten made-up log lines in the format of the services, only the commands are real
grep keeps the lines of one kind, sed cuts each line down to two words
uniq -c only merges neighbouring lines, so sort comes first
awk walks the words of each line and picks the one that starts with ms=
grep cid=ID then sort gives the journey of one request in time order, the same steps as trace.sh
the line of the first service in the sample has a later time than the line of the service it called, because a request line is written at the end

try_it_out 1: write the sample log
    command:
        rm -rf /tmp/d09p8 && mkdir -p /tmp/d09p8 && cd /tmp/d09p8 && cat > all.log <<'EOF'
        18:00:01.100 service=gateway cid=aaa111 event=request method=GET path=/accounts/1 status=200 ms=12.5
        18:00:01.095 service=accounts cid=aaa111 event=request method=GET path=/accounts/1 status=200 ms=3.1
        18:00:02.300 service=transfers cid=bbb222 event=transfer_state transfer_id=t1 state=PENDING reason=-
        18:00:02.310 service=accounts cid=bbb222 event=request method=POST path=/accounts/1/debit status=200 ms=4.0
        18:00:02.330 service=notifications cid=bbb222 event=request method=POST path=/events status=200 ms=5.7
        18:00:02.350 service=transfers cid=bbb222 event=request method=POST path=/transfers status=201 ms=48.2
        18:00:02.360 service=gateway cid=bbb222 event=request method=POST path=/transfers status=201 ms=52.9
        18:00:03.000 service=gateway cid=ccc333 event=rejected reason=bad or missing api key
        18:00:03.001 service=gateway cid=ccc333 event=request method=GET path=/accounts/2 status=401 ms=0.7
        18:00:09.500 service=gateway cid=ddd444 event=request method=GET path=/accounts/1 status=504 ms=6894.7
        EOF
        wc -l all.log
    output:
        10 all.log

try_it_out 2: requests per service and status
    command:
        cd /tmp/d09p8 && grep 'event=request' all.log | sed -E 's/.* service=([a-z]+) .*status=([0-9]+).*/\1 \2/' | sort | uniq -c | sort -k2,2 -k1,1nr
    output:
              2 accounts 200
              1 gateway 200
              1 gateway 201
              1 gateway 401
              1 gateway 504
              1 notifications 200
              1 transfers 201

try_it_out 3: the two slowest requests
    command:
        cd /tmp/d09p8 && grep 'event=request' all.log | awk '{for (i = 1; i <= NF; i++) if ($i ~ /^ms=/) { split($i, a, "="); print a[2], $2, $5, $6, $7 }}' | sort -rn | head -2
    output:
        6894.7 service=gateway method=GET path=/accounts/1 status=504
        52.9 service=gateway method=POST path=/transfers status=201

try_it_out 4: everything that was rejected or failed
    command:
        cd /tmp/d09p8 && grep -E 'event=rejected|status=(4|5)[0-9][0-9]' all.log | cut -c1-110
    output:
        18:00:03.000 service=gateway cid=ccc333 event=rejected reason=bad or missing api key
        18:00:03.001 service=gateway cid=ccc333 event=request method=GET path=/accounts/2 status=401 ms=0.7
        18:00:09.500 service=gateway cid=ddd444 event=request method=GET path=/accounts/1 status=504 ms=6894.7

try_it_out 5: the journey of one request id, in time order
    command:
        cd /tmp/d09p8 && grep 'cid=bbb222' all.log | sort
    output:
        18:00:02.300 service=transfers cid=bbb222 event=transfer_state transfer_id=t1 state=PENDING reason=-
        18:00:02.310 service=accounts cid=bbb222 event=request method=POST path=/accounts/1/debit status=200 ms=4.0
        18:00:02.330 service=notifications cid=bbb222 event=request method=POST path=/events status=200 ms=5.7
        18:00:02.350 service=transfers cid=bbb222 event=request method=POST path=/transfers status=201 ms=48.2
        18:00:02.360 service=gateway cid=bbb222 event=request method=POST path=/transfers status=201 ms=52.9

try_it_out 6: lines per service for that id
    command:
        cd /tmp/d09p8 && grep 'cid=bbb222' all.log | sed -E 's/.* service=([a-z]+) .*/\1/' | sort | uniq -c | sort -rn
    output:
              2 transfers
              1 notifications
              1 gateway
              1 accounts

try_it_out 7: clean up
    command:
        rm -rf /tmp/d09p8; echo cleaned
    output:
        cleaned
NOTES
