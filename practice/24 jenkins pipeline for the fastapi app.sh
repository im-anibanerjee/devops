# 24 a jenkins pipeline for the fastapi app: solved practice questions
# every question is small and runs on its own, with bash, python3, git and openssl (questions 5, 6 and 8 also need docker)
# jenkins, github, artifactory and kubernetes are not needed: the questions rebuild the small ideas of the pipeline with real shell and python
# the images used on the machine that wrote this file are stand-ins, because docker hub was not reachable there:
#   pybase:2 stands in for python:3.13-slim, and pgbase:1 stands in for postgres:16
# on your own machine run the file like this (the three variables are read by questions 5, 6 and 8):
#   PYIMG=python:3.13-slim PG_IMAGE=postgres:16 PG_ISREADY=pg_isready bash "24 jenkins pipeline for the fastapi app.sh"
# the defaults below are the values used for the outputs in this file
# question 4 uses the local port 21699, change PORT if it is taken
# the multi-line blocks written as : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# each question builds its own small folder under /tmp, so this file stands alone
# the passwords and secrets in this file are made up for the test
# the outputs were printed when each question was run for real, times, ids and addresses will differ on your machine
PYIMG="${PYIMG:-pybase:2}"
PG_IMAGE="${PG_IMAGE:-pgbase:1}"
PG_ISREADY="${PG_ISREADY:-/usr/lib/postgresql/16/bin/pg_isready}"
PORT="${PORT:-21699}"

#1. make the image tag of a pipeline, <build number>-<7 character git sha>, and see why the build number is in it.
# make a repository and the script
rm -rf /tmp/p16-1 && mkdir -p /tmp/p16-1 && cd /tmp/p16-1
git init -q . && git config user.email ani@example.com && git config user.name "Ani Example"
echo one > f.txt && git add f.txt && git commit -q -m first
cat > make_tag.sh <<'X'
#!/usr/bin/env bash
# prints the image tag: <build number>-<7 character git sha>
set -euo pipefail
: "${BUILD_NUMBER:?BUILD_NUMBER is not set}"
echo "${BUILD_NUMBER}-$(git rev-parse --short=7 HEAD)"
X
chmod +x make_tag.sh && cat make_tag.sh
# two builds of the same commit
cd /tmp/p16-1 && BUILD_NUMBER=44 ./make_tag.sh && BUILD_NUMBER=45 ./make_tag.sh
# a new commit changes the second half
cd /tmp/p16-1 && echo two >> f.txt && git commit -q -am second && BUILD_NUMBER=46 ./make_tag.sh
# no build number
cd /tmp/p16-1 && ./make_tag.sh; echo "exit code: $?"
# clean up
rm -rf /tmp/p16-1; echo cleaned
: <<'NOTES'
the tag joins a number that jenkins knows with a commit id that git knows
the same commit built twice gives two different tags, so an old image is never overwritten
a new commit changes the second half of the tag
the line with the colon and the question mark stops the script with a message when the build number is missing
the commit ids in your repository will differ from the ones printed here

try_it_out 1: make a repository and the script
    command:
        rm -rf /tmp/p16-1 && mkdir -p /tmp/p16-1 && cd /tmp/p16-1
        git init -q . && git config user.email ani@example.com && git config user.name "Ani Example"
        echo one > f.txt && git add f.txt && git commit -q -m first
        cat > make_tag.sh <<'X'
        #!/usr/bin/env bash
        # prints the image tag: <build number>-<7 character git sha>
        set -euo pipefail
        : "${BUILD_NUMBER:?BUILD_NUMBER is not set}"
        echo "${BUILD_NUMBER}-$(git rev-parse --short=7 HEAD)"
        X
        chmod +x make_tag.sh && cat make_tag.sh
    output:
        #!/usr/bin/env bash
        # prints the image tag: <build number>-<7 character git sha>
        set -euo pipefail
        : "${BUILD_NUMBER:?BUILD_NUMBER is not set}"
        echo "${BUILD_NUMBER}-$(git rev-parse --short=7 HEAD)"

try_it_out 2: two builds of the same commit
    command:
        cd /tmp/p16-1 && BUILD_NUMBER=44 ./make_tag.sh && BUILD_NUMBER=45 ./make_tag.sh
    output:
        44-15415fc
        45-15415fc

try_it_out 3: a new commit changes the second half
    command:
        cd /tmp/p16-1 && echo two >> f.txt && git commit -q -am second && BUILD_NUMBER=46 ./make_tag.sh
    output:
        46-82b872a

try_it_out 4: no build number
    command:
        cd /tmp/p16-1 && ./make_tag.sh; echo "exit code: $?"
    output:
        ./make_tag.sh: line 4: BUILD_NUMBER: BUILD_NUMBER is not set
        exit code: 1

try_it_out 5: clean up
    command:
        rm -rf /tmp/p16-1; echo cleaned
    output:
        cleaned
NOTES

#2. see how a shell block fails, the way a pipeline stage does: with and without set -e, and with a fallback.
# write a three-line block
rm -rf /tmp/p16-2 && mkdir -p /tmp/p16-2 && cd /tmp/p16-2
printf 'echo line 1\nfalse\necho line 3\n' > stage.sh && cat stage.sh
# run it without -e
cd /tmp/p16-2 && sh stage.sh; echo "exit code: $?"
# run it with -e, as jenkins does
cd /tmp/p16-2 && sh -e stage.sh; echo "exit code: $?"
# run it with -xe to see the trace lines
cd /tmp/p16-2 && sh -xe stage.sh; echo "exit code: $?"
# accept the failure of one line
cd /tmp/p16-2 && printf 'echo line 1\nfalse || true\necho line 3\n' > ok.sh && sh -e ok.sh; echo "exit code: $?"
# clean up
rm -rf /tmp/p16-2; echo cleaned
: <<'NOTES'
jenkins runs an sh step with the shell flag -e, so the first line that fails stops the block and the stage fails
without -e the block goes on and only the exit code of the last line counts
a trailing || true turns a failure you accept into a success, used for clean-up lines
sh -x prints each command before it runs, which is where the plus lines in a jenkins log come from
the stage is red when the exit code of the block is not 0

try_it_out 1: write a three-line block
    command:
        rm -rf /tmp/p16-2 && mkdir -p /tmp/p16-2 && cd /tmp/p16-2
        printf 'echo line 1\nfalse\necho line 3\n' > stage.sh && cat stage.sh
    output:
        echo line 1
        false
        echo line 3

try_it_out 2: run it without -e
    command:
        cd /tmp/p16-2 && sh stage.sh; echo "exit code: $?"
    output:
        line 1
        line 3
        exit code: 0

try_it_out 3: run it with -e, as jenkins does
    command:
        cd /tmp/p16-2 && sh -e stage.sh; echo "exit code: $?"
    output:
        line 1
        exit code: 1

try_it_out 4: run it with -xe to see the trace lines
    command:
        cd /tmp/p16-2 && sh -xe stage.sh; echo "exit code: $?"
    output:
        + echo line 1
        line 1
        + false
        exit code: 1

try_it_out 5: accept the failure of one line
    command:
        cd /tmp/p16-2 && printf 'echo line 1\nfalse || true\necho line 3\n' > ok.sh && sh -e ok.sh; echo "exit code: $?"
    output:
        line 1
        line 3
        exit code: 0

try_it_out 6: clean up
    command:
        rm -rf /tmp/p16-2; echo cleaned
    output:
        cleaned
NOTES

#3. sign a webhook body with HMAC-SHA256 in python and with openssl, and see that one changed byte breaks the signature.
# sign with python
python3 - <<'X'
import hashlib, hmac
secret = b"whsec-not-real-test-only"
body = b'{"ref":"refs/heads/main","after":"1dcebe6"}'
print("sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest())
X
# sign the same body with openssl
printf '%s' '{"ref":"refs/heads/main","after":"1dcebe6"}' | openssl dgst -sha256 -hmac whsec-not-real-test-only
# change the body by one space
printf '%s' '{"ref":"refs/heads/main","after":"1dcebe6"} ' | openssl dgst -sha256 -hmac whsec-not-real-test-only
# verify the way a receiver does
python3 - <<'X'
import hashlib, hmac
secret = b"whsec-not-real-test-only"
def ok(body, header):
    expected = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, header or "")
good = b'{"ref":"refs/heads/main"}'
header = "sha256=" + hmac.new(secret, good, hashlib.sha256).hexdigest()
print("good body     :", ok(good, header))
print("changed body  :", ok(good + b" ", header))
print("missing header:", ok(good, None))
X
: <<'NOTES'
github sends sha256= followed by the hex of an hmac of the raw body, made with the shared secret
python and openssl are two independent tools, if they print the same value the recipe is right
a body with one extra space gives a completely different value
hmac.compare_digest compares in constant time, so response times do not leak where the first difference is
the secret here is made up

try_it_out 1: sign with python
    command:
        python3 - <<'X'
        import hashlib, hmac
        secret = b"whsec-not-real-test-only"
        body = b'{"ref":"refs/heads/main","after":"1dcebe6"}'
        print("sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest())
        X
    output:
        sha256=61fc997b1751ad963ebffae605aea5acf81945b8d86b2e10e8c92cb42b7e13de

try_it_out 2: sign the same body with openssl
    command:
        printf '%s' '{"ref":"refs/heads/main","after":"1dcebe6"}' | openssl dgst -sha256 -hmac whsec-not-real-test-only
    output:
        SHA2-256(stdin)= 61fc997b1751ad963ebffae605aea5acf81945b8d86b2e10e8c92cb42b7e13de

try_it_out 3: change the body by one space
    command:
        printf '%s' '{"ref":"refs/heads/main","after":"1dcebe6"} ' | openssl dgst -sha256 -hmac whsec-not-real-test-only
    output:
        SHA2-256(stdin)= b11988582dea795ac84bfd0628bacea5bc23f3f22a2a54c6e55f81c90c148da0

try_it_out 4: verify the way a receiver does
    command:
        python3 - <<'X'
        import hashlib, hmac
        secret = b"whsec-not-real-test-only"
        def ok(body, header):
            expected = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
            return hmac.compare_digest(expected, header or "")
        good = b'{"ref":"refs/heads/main"}'
        header = "sha256=" + hmac.new(secret, good, hashlib.sha256).hexdigest()
        print("good body     :", ok(good, header))
        print("changed body  :", ok(good + b" ", header))
        print("missing header:", ok(good, None))
        X
    output:
        good body     : True
        changed body  : False
        missing header: False
NOTES

#4. write a receiver of about 25 lines with only the standard library, and send it a good, a tampered, an unsigned and a repeated request.
# write the receiver
rm -rf /tmp/p16-4 && mkdir -p /tmp/p16-4 && cd /tmp/p16-4
cat > r.py <<'X'
import hashlib, hmac, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
SECRET = b"whsec-not-real-test-only"
seen = set()
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", "0")))
        expected = "sha256=" + hmac.new(SECRET, body, hashlib.sha256).hexdigest()
        if not hmac.compare_digest(expected, self.headers.get("X-Hub-Signature-256", "")):
            return self.reply(401, "invalid signature")
        delivery = self.headers.get("X-GitHub-Delivery", "")
        if delivery in seen:
            return self.reply(200, "duplicate")
        seen.add(delivery)
        self.reply(202, "build would be triggered")
    def reply(self, code, text):
        self.send_response(code); self.end_headers(); self.wfile.write(text.encode())
    def log_message(self, *a):
        pass
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
X
wc -l r.py
# start it in the background
cd /tmp/p16-4; nohup python3 r.py "$PORT" > r.log 2>&1 < /dev/null &
echo $! > /tmp/p16-4/pid; sleep 1; echo started
# send four requests
cd /tmp/p16-4 && BODY='{"ref":"refs/heads/main","after":"1dcebe6"}'
SIG="sha256=$(printf '%s' "$BODY" | openssl dgst -sha256 -hmac whsec-not-real-test-only | awk '{print $NF}')"
echo "good:        $(curl -s -w ' -> %{http_code}' -H "X-Hub-Signature-256: $SIG" -H 'X-GitHub-Delivery: d1' -d "$BODY" http://127.0.0.1:$PORT/)"
echo "same id:     $(curl -s -w ' -> %{http_code}' -H "X-Hub-Signature-256: $SIG" -H 'X-GitHub-Delivery: d1' -d "$BODY" http://127.0.0.1:$PORT/)"
echo "tampered:    $(curl -s -w ' -> %{http_code}' -H "X-Hub-Signature-256: $SIG" -H 'X-GitHub-Delivery: d2' -d "${BODY/main/evil}" http://127.0.0.1:$PORT/)"
echo "no signature:$(curl -s -w ' -> %{http_code}' -H 'X-GitHub-Delivery: d3' -d "$BODY" http://127.0.0.1:$PORT/)"
# stop it and clean up
kill $(cat /tmp/p16-4/pid) && sleep 0.5; rm -rf /tmp/p16-4; echo cleaned
: <<'NOTES'
the receiver reads the raw body first and checks the signature before anything else
a bad or missing signature gets 401, a good one gets 202, a delivery id seen before gets 200 duplicate
the server is started in the background, its process id is saved so it can be stopped at the end
curl sends the same bytes that were signed, if the bytes change the signature no longer fits
the port is 21699 here, set PORT if it is taken on your machine

try_it_out 1: write the receiver
    command:
        rm -rf /tmp/p16-4 && mkdir -p /tmp/p16-4 && cd /tmp/p16-4
        cat > r.py <<'X'
        import hashlib, hmac, sys
        from http.server import BaseHTTPRequestHandler, HTTPServer
        SECRET = b"whsec-not-real-test-only"
        seen = set()
        class H(BaseHTTPRequestHandler):
            def do_POST(self):
                body = self.rfile.read(int(self.headers.get("Content-Length", "0")))
                expected = "sha256=" + hmac.new(SECRET, body, hashlib.sha256).hexdigest()
                if not hmac.compare_digest(expected, self.headers.get("X-Hub-Signature-256", "")):
                    return self.reply(401, "invalid signature")
                delivery = self.headers.get("X-GitHub-Delivery", "")
                if delivery in seen:
                    return self.reply(200, "duplicate")
                seen.add(delivery)
                self.reply(202, "build would be triggered")
            def reply(self, code, text):
                self.send_response(code); self.end_headers(); self.wfile.write(text.encode())
            def log_message(self, *a):
                pass
        HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
        X
        wc -l r.py
    output:
        20 r.py

try_it_out 2: start it in the background
    command:
        cd /tmp/p16-4; nohup python3 r.py "$PORT" > r.log 2>&1 < /dev/null &
        echo $! > /tmp/p16-4/pid; sleep 1; echo started
    output:
        started

try_it_out 3: send four requests
    command:
        cd /tmp/p16-4 && BODY='{"ref":"refs/heads/main","after":"1dcebe6"}'
        SIG="sha256=$(printf '%s' "$BODY" | openssl dgst -sha256 -hmac whsec-not-real-test-only | awk '{print $NF}')"
        echo "good:        $(curl -s -w ' -> %{http_code}' -H "X-Hub-Signature-256: $SIG" -H 'X-GitHub-Delivery: d1' -d "$BODY" http://127.0.0.1:$PORT/)"
        echo "same id:     $(curl -s -w ' -> %{http_code}' -H "X-Hub-Signature-256: $SIG" -H 'X-GitHub-Delivery: d1' -d "$BODY" http://127.0.0.1:$PORT/)"
        echo "tampered:    $(curl -s -w ' -> %{http_code}' -H "X-Hub-Signature-256: $SIG" -H 'X-GitHub-Delivery: d2' -d "${BODY/main/evil}" http://127.0.0.1:$PORT/)"
        echo "no signature:$(curl -s -w ' -> %{http_code}' -H 'X-GitHub-Delivery: d3' -d "$BODY" http://127.0.0.1:$PORT/)"
    output:
        good:        build would be triggered -> 202
        same id:     duplicate -> 200
        tampered:    invalid signature -> 401
        no signature:invalid signature -> 401

try_it_out 4: stop it and clean up
    command:
        kill $(cat /tmp/p16-4/pid) && sleep 0.5; rm -rf /tmp/p16-4; echo cleaned
    output:
        cleaned
NOTES

#5. start a PostgreSQL service container, wait until it is really ready, run one query in it, and remove it.
# start it
docker rm -f p16-pg >/dev/null 2>&1; docker run -d --name p16-pg -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=app_test "$PG_IMAGE" | cut -c1-12
# wait for it
for i in $(seq 1 60); do if docker exec p16-pg "$PG_ISREADY" -h 127.0.0.1 -q; then echo "ready after $i attempt(s)"; break; fi; sleep 1; done
# run one query inside it
docker exec p16-pg sh -c 'PATH=$PATH:/usr/lib/postgresql/16/bin psql -U postgres -d app_test -c "select 1 as ok, current_database() as db"' 
# read its ip address
docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' p16-pg | sed 's/[0-9]*$/x/' 
# remove it
docker rm -f p16-pg
: <<'NOTES'
a service container is a helper that lives for one build, here the database of the tests
the container is running a moment after docker run, but the server needs several seconds to be ready
pg_isready asked over tcp is the check that matters, the loop tries once a second for at most 60 seconds
the container gets a build-specific name so two builds never share one
docker inspect with a go template prints the ip address, the tests use it in the database url
set PG_IMAGE=postgres:16 and PG_ISREADY=pg_isready on your machine, and use psql instead of the full path

try_it_out 1: start it
    command:
        docker rm -f p16-pg >/dev/null 2>&1; docker run -d --name p16-pg -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=app_test "$PG_IMAGE" | cut -c1-12
    output:
        a8fbf531b2a1

try_it_out 2: wait for it
    command:
        for i in $(seq 1 60); do if docker exec p16-pg "$PG_ISREADY" -h 127.0.0.1 -q; then echo "ready after $i attempt(s)"; break; fi; sleep 1; done
    output:
        ready after 2 attempt(s)

try_it_out 3: run one query inside it
    command:
        docker exec p16-pg sh -c 'PATH=$PATH:/usr/lib/postgresql/16/bin psql -U postgres -d app_test -c "select 1 as ok, current_database() as db"' 
    output:
         ok |    db    
        ----+----------
          1 | app_test
        (1 row)

try_it_out 4: read its ip address
    command:
        docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' p16-pg | sed 's/[0-9]*$/x/' 
    output:
        172.17.0.x

try_it_out 5: remove it
    command:
        docker rm -f p16-pg
    output:
        p16-pg
NOTES

#6. start a container with a health check and wait in a loop until it is healthy, the way the smoke test does.
# start the container
docker rm -f p16-h >/dev/null 2>&1; docker run -d --name p16-h --health-cmd "python3 -c 'print(1)'" --health-interval 2s --health-start-period 0s "$PYIMG" sleep 60 | cut -c1-12
# wait for healthy
for i in $(seq 1 30); do s=$(docker inspect -f '{{.State.Health.Status}}' p16-h); echo "attempt $i: health is $s"; [ "$s" = healthy ] && break; [ "$s" = unhealthy ] && exit 1; sleep 2; done
# remove it
docker rm -f p16-h
: <<'NOTES'
a health check runs a command inside the container at an interval and sets the state starting, healthy or unhealthy
the loop asks docker inspect for the state every two seconds and stops on healthy or on unhealthy
a loop that never gives up would hang a pipeline, so it tries at most 30 times
healthy only says the check command worked, it does not say the application is correct
the number of attempts will differ on your machine

try_it_out 1: start the container
    command:
        docker rm -f p16-h >/dev/null 2>&1; docker run -d --name p16-h --health-cmd "python3 -c 'print(1)'" --health-interval 2s --health-start-period 0s "$PYIMG" sleep 60 | cut -c1-12
    output:
        53f3f04884bd

try_it_out 2: wait for healthy
    command:
        for i in $(seq 1 30); do s=$(docker inspect -f '{{.State.Health.Status}}' p16-h); echo "attempt $i: health is $s"; [ "$s" = healthy ] && break; [ "$s" = unhealthy ] && exit 1; sleep 2; done
    output:
        attempt 1: health is starting
        attempt 2: health is starting
        attempt 3: health is healthy

try_it_out 3: remove it
    command:
        docker rm -f p16-h
    output:
        p16-h
NOTES

#7. write a deploy script with a fake kubectl and run the success path and the failure path with the undo.
# write the script and the fake
rm -rf /tmp/p16-7 && mkdir -p /tmp/p16-7 && cd /tmp/p16-7
cat > deploy.sh <<'X'
#!/usr/bin/env bash
set -euo pipefail
ns="$1"
ref="${IMAGE}:${IMAGE_TAG}"
kubectl -n "$ns" set image deployment/accounts-api accounts-api="$ref"
if kubectl -n "$ns" rollout status deployment/accounts-api --timeout=180s; then
  echo "deployed $ref to $ns"
else
  echo "rollout of $ref failed in $ns, going back to the previous revision" >&2
  kubectl -n "$ns" rollout undo deployment/accounts-api
  kubectl -n "$ns" rollout status deployment/accounts-api --timeout=180s
  exit 1
fi
X
cat > fake.sh <<'X'
kubectl() {
  echo "fake kubectl: $*" >&2
  case "$*" in
    *"rollout status"*) [ "${CURRENT:-}" = "$BAD_TAG" ] && { echo "error: timed out waiting for the condition"; return 1; }; echo "rollout finished";;
    *"set image"*) PREV="${CURRENT:-none}"; all="$*"; CURRENT="${all##*:}"; export CURRENT PREV;;
    *"rollout undo"*) CURRENT="$PREV"; export CURRENT; echo "deployment.apps/accounts-api rolled back";;
  esac
}
export -f kubectl
X
echo written
# success path
cd /tmp/p16-7 && . ./fake.sh && IMAGE=artifactory.example.com/docker-virtual/accounts-api IMAGE_TAG=44-1dcebe6 BAD_TAG=none bash deploy.sh accounts-dev; echo "exit code: $?"
# failure path
cd /tmp/p16-7 && . ./fake.sh && IMAGE=artifactory.example.com/docker-virtual/accounts-api IMAGE_TAG=45-1dcebe6 BAD_TAG=45-1dcebe6 bash deploy.sh accounts-dev; echo "exit code: $?"
# clean up
rm -rf /tmp/p16-7; echo cleaned
: <<'NOTES'
the script changes the image, waits for the rollout, and goes back when the rollout does not finish
kubectl here is a bash function exported to the script, it prints what the real command would be asked to do and nothing else
the fake fails the rollout status of one tag on purpose through the variable BAD_TAG, and remembers the previous tag so undo can go back to it
the script ends with exit code 1 after a successful undo, the stage must still fail so people are told
this is a model of the logic only, a real cluster is needed to see a real rollout

try_it_out 1: write the script and the fake
    command:
        rm -rf /tmp/p16-7 && mkdir -p /tmp/p16-7 && cd /tmp/p16-7
        cat > deploy.sh <<'X'
        #!/usr/bin/env bash
        set -euo pipefail
        ns="$1"
        ref="${IMAGE}:${IMAGE_TAG}"
        kubectl -n "$ns" set image deployment/accounts-api accounts-api="$ref"
        if kubectl -n "$ns" rollout status deployment/accounts-api --timeout=180s; then
          echo "deployed $ref to $ns"
        else
          echo "rollout of $ref failed in $ns, going back to the previous revision" >&2
          kubectl -n "$ns" rollout undo deployment/accounts-api
          kubectl -n "$ns" rollout status deployment/accounts-api --timeout=180s
          exit 1
        fi
        X
        cat > fake.sh <<'X'
        kubectl() {
          echo "fake kubectl: $*" >&2
          case "$*" in
            *"rollout status"*) [ "${CURRENT:-}" = "$BAD_TAG" ] && { echo "error: timed out waiting for the condition"; return 1; }; echo "rollout finished";;
            *"set image"*) PREV="${CURRENT:-none}"; all="$*"; CURRENT="${all##*:}"; export CURRENT PREV;;
            *"rollout undo"*) CURRENT="$PREV"; export CURRENT; echo "deployment.apps/accounts-api rolled back";;
          esac
        }
        export -f kubectl
        X
        echo written
    output:
        written

try_it_out 2: success path
    command:
        cd /tmp/p16-7 && . ./fake.sh && IMAGE=artifactory.example.com/docker-virtual/accounts-api IMAGE_TAG=44-1dcebe6 BAD_TAG=none bash deploy.sh accounts-dev; echo "exit code: $?"
    output:
        fake kubectl: -n accounts-dev set image deployment/accounts-api accounts-api=artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
        fake kubectl: -n accounts-dev rollout status deployment/accounts-api --timeout=180s
        rollout finished
        deployed artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6 to accounts-dev
        exit code: 0

try_it_out 3: failure path
    command:
        cd /tmp/p16-7 && . ./fake.sh && IMAGE=artifactory.example.com/docker-virtual/accounts-api IMAGE_TAG=45-1dcebe6 BAD_TAG=45-1dcebe6 bash deploy.sh accounts-dev; echo "exit code: $?"
    output:
        fake kubectl: -n accounts-dev set image deployment/accounts-api accounts-api=artifactory.example.com/docker-virtual/accounts-api:45-1dcebe6
        fake kubectl: -n accounts-dev rollout status deployment/accounts-api --timeout=180s
        error: timed out waiting for the condition
        rollout of artifactory.example.com/docker-virtual/accounts-api:45-1dcebe6 failed in accounts-dev, going back to the previous revision
        fake kubectl: -n accounts-dev rollout undo deployment/accounts-api
        deployment.apps/accounts-api rolled back
        fake kubectl: -n accounts-dev rollout status deployment/accounts-api --timeout=180s
        rollout finished
        exit code: 1

try_it_out 4: clean up
    command:
        rm -rf /tmp/p16-7; echo cleaned
    output:
        cleaned
NOTES

#8. reproduce the post order mistake with a real container: clean up before reading the log, then in the right order.
# the wrong order
docker rm -f p16-8 >/dev/null 2>&1; docker run -d --name p16-8 "$PYIMG" python3 -u -c "print('database log: the line you needed'); import time; time.sleep(30)" >/dev/null; sleep 2
echo "--- always: remove the container"; docker rm -f p16-8
echo "--- failure: read its log"; docker logs --tail 30 p16-8 || true
# the right order
docker run -d --name p16-8 "$PYIMG" python3 -u -c "print('database log: the line you needed'); import time; time.sleep(30)" >/dev/null; sleep 2
echo "--- failure: read its log"; docker logs --tail 30 p16-8 || true
echo "--- cleanup: remove the container"; docker rm -f p16-8
: <<'NOTES'
a pipeline post section runs always first and cleanup last, so a failure step runs between them
removing the container in always before a failure step reads its log loses the log
python3 -u prints without buffering, so the log line exists after two seconds
the first run removes the container and then asks for its log, which is gone
the second run reads the log first and removes the container last, the order that cleanup gives
docker logs on a removed container prints an error, the trailing true keeps the script going as the pipeline does

try_it_out 1: the wrong order
    command:
        docker rm -f p16-8 >/dev/null 2>&1; docker run -d --name p16-8 "$PYIMG" python3 -u -c "print('database log: the line you needed'); import time; time.sleep(30)" >/dev/null; sleep 2
        echo "--- always: remove the container"; docker rm -f p16-8
        echo "--- failure: read its log"; docker logs --tail 30 p16-8 || true
    output:
        --- always: remove the container
        p16-8
        --- failure: read its log
        Error response from daemon: No such container: p16-8

try_it_out 2: the right order
    command:
        docker run -d --name p16-8 "$PYIMG" python3 -u -c "print('database log: the line you needed'); import time; time.sleep(30)" >/dev/null; sleep 2
        echo "--- failure: read its log"; docker logs --tail 30 p16-8 || true
        echo "--- cleanup: remove the container"; docker rm -f p16-8
    output:
        --- failure: read its log
        database log: the line you needed
        --- cleanup: remove the container
        p16-8
NOTES
