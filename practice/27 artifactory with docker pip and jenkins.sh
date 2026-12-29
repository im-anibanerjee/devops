# 27 artifactory with docker, pip and jenkins: solved practice questions
# every question is small and runs on its own, with bash, python3, pip and curl (question 4 also needs docker)
# no artifactory, no jenkins and no jfrog cli are needed: each question rebuilds one idea of the doc with real shell and python
# the ideas: reading an image name, what docker login stores, the token login of a registry, tagging, pip with and without a login, a build-info record, hiding secrets from build info, and the order of the pipeline stages
# question 4 uses an image that is on the machine that wrote this file, pybase:2, a stand-in for python:3.13-slim (docker hub was not reachable there)
# on your own machine run the file like this: PYIMG=python:3.13-slim bash "27 artifactory with docker pip and jenkins.sh"
# questions 3 and 5 start small servers on the local ports 21810 and 21811, change them if they are taken
# the wheel in question 5 is written by a ten-line python helper, so no build tool is needed
# the multi-line blocks written as : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# each question builds its own small folder under /tmp, so this file stands alone
# the passwords in this file are made up for the test
# the outputs were printed when each question was run for real, ids and times will differ on your machine
PYIMG="${PYIMG:-pybase:2}"

#1. cut an image name into host, repository, image and tag, and handle a name with a port and a name without a tag.
# cut one name in bash
rm -rf /tmp/p18-1 && mkdir -p /tmp/p18-1 && cd /tmp/p18-1
cat > split.sh <<'X'
#!/usr/bin/env bash
# prints host, repository, image and tag of an image name
name="$1"
host="${name%%/*}"; rest="${name#*/}"
repo="${rest%%/*}"; image_tag="${rest#*/}"
image="${image_tag%%:*}"
tag="latest"; [[ "$image_tag" == *:* ]] && tag="${image_tag##*:}"
echo "host=$host repo=$repo image=$image tag=$tag"
X
chmod +x split.sh
./split.sh artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
# a host with a port, and a name without a tag
cd /tmp/p18-1 && ./split.sh artifactory.example.com:5001/docker-local/accounts-api:1.0 && ./split.sh artifactory.example.com/docker-virtual/accounts-api
# the same in python
cd /tmp/p18-1 && python3 - <<'X'
def split(name):
    host, rest = name.split("/", 1)
    repo, image_tag = rest.split("/", 1)
    image, _, tag = image_tag.partition(":")
    return host, repo, image, tag or "latest"
print(split("artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6"))
print(split("artifactory.example.com:5001/docker-local/accounts-api"))
X
# clean up
rm -rf /tmp/p18-1; echo cleaned
: <<'NOTES'
an image name is host/repository/image:tag, and for artifactory the repository key is the first path part after the host
the shell can cut it with parameter expansion: ## removes the longest match from the front, % removes the shortest match from the back
a host may carry a port (host:5001), so the first colon is not always the tag separator: the tag is after the last colon that comes after the last slash
a name with no tag means latest, the series never uses it for releases because it can move
the same logic in python is shorter and easier to test, the two give the same answer

try_it_out 1: cut one name in bash
    command:
        rm -rf /tmp/p18-1 && mkdir -p /tmp/p18-1 && cd /tmp/p18-1
        cat > split.sh <<'X'
        #!/usr/bin/env bash
        # prints host, repository, image and tag of an image name
        name="$1"
        host="${name%%/*}"; rest="${name#*/}"
        repo="${rest%%/*}"; image_tag="${rest#*/}"
        image="${image_tag%%:*}"
        tag="latest"; [[ "$image_tag" == *:* ]] && tag="${image_tag##*:}"
        echo "host=$host repo=$repo image=$image tag=$tag"
        X
        chmod +x split.sh
        ./split.sh artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
    output:
        host=artifactory.example.com repo=docker-virtual image=accounts-api tag=44-1dcebe6

try_it_out 2: a host with a port, and a name without a tag
    command:
        cd /tmp/p18-1 && ./split.sh artifactory.example.com:5001/docker-local/accounts-api:1.0 && ./split.sh artifactory.example.com/docker-virtual/accounts-api
    output:
        host=artifactory.example.com:5001 repo=docker-local image=accounts-api tag=1.0
        host=artifactory.example.com repo=docker-virtual image=accounts-api tag=latest

try_it_out 3: the same in python
    command:
        cd /tmp/p18-1 && python3 - <<'X'
        def split(name):
            host, rest = name.split("/", 1)
            repo, image_tag = rest.split("/", 1)
            image, _, tag = image_tag.partition(":")
            return host, repo, image, tag or "latest"
        print(split("artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6"))
        print(split("artifactory.example.com:5001/docker-local/accounts-api"))
        X
    output:
        ('artifactory.example.com', 'docker-virtual', 'accounts-api', '44-1dcebe6')
        ('artifactory.example.com:5001', 'docker-local', 'accounts-api', 'latest')

try_it_out 4: clean up
    command:
        rm -rf /tmp/p18-1; echo cleaned
    output:
        cleaned
NOTES

#2. build the auth string that docker login stores, decode it, and build the json of the kubernetes pull secret.
# encode and decode
printf '%s' 'deployer:made-up-pw-5' | base64; printf '%s' 'ZGVwbG95ZXI6bWFkZS11cC1wdy01' | base64 -d; echo
# build the config file
rm -rf /tmp/p18-2 && mkdir -p /tmp/p18-2 && cd /tmp/p18-2
python3 - <<'X'
import base64, json
user, pw, host = "ci-user", "made-up-token", "artifactory.example.com"
auth = base64.b64encode(f"{user}:{pw}".encode()).decode()
cfg = {"auths": {host: {"auth": auth}}}
json.dump(cfg, open("config.json", "w"), indent=1)
X
cat config.json
# read it back like a client would
cd /tmp/p18-2 && python3 -c "
import json, base64
a = json.load(open('config.json'))['auths']['artifactory.example.com']['auth']
print(base64.b64decode(a).decode())"
# the same json as one secret value
cd /tmp/p18-2 && base64 -w0 config.json; echo
# clean up
rm -rf /tmp/p18-2; echo cleaned
: <<'NOTES'
docker login stores base64 of user:password in config.json under the registry host
base64 is an encoding that anyone can reverse, it is not encryption
printf is used instead of echo so that no newline is added to the text that is encoded
the pull secret of kubernetes holds the same kind of json as one value, with the host as the key
the user and the password are made up, a real pipeline uses a read-only token

try_it_out 1: encode and decode
    command:
        printf '%s' 'deployer:made-up-pw-5' | base64; printf '%s' 'ZGVwbG95ZXI6bWFkZS11cC1wdy01' | base64 -d; echo
    output:
        ZGVwbG95ZXI6bWFkZS11cC1wdy01
        deployer:made-up-pw-5

try_it_out 2: build the config file
    command:
        rm -rf /tmp/p18-2 && mkdir -p /tmp/p18-2 && cd /tmp/p18-2
        python3 - <<'X'
        import base64, json
        user, pw, host = "ci-user", "made-up-token", "artifactory.example.com"
        auth = base64.b64encode(f"{user}:{pw}".encode()).decode()
        cfg = {"auths": {host: {"auth": auth}}}
        json.dump(cfg, open("config.json", "w"), indent=1)
        X
        cat config.json
    output:
        {
         "auths": {
          "artifactory.example.com": {
           "auth": "Y2ktdXNlcjptYWRlLXVwLXRva2Vu"
          }
         }
        }

try_it_out 3: read it back like a client would
    command:
        cd /tmp/p18-2 && python3 -c "
        import json, base64
        a = json.load(open('config.json'))['auths']['artifactory.example.com']['auth']
        print(base64.b64decode(a).decode())"
    output:
        ci-user:made-up-token

try_it_out 4: the same json as one secret value
    command:
        cd /tmp/p18-2 && base64 -w0 config.json; echo
    output:
        ewogImF1dGhzIjogewogICJhcnRpZmFjdG9yeS5leGFtcGxlLmNvbSI6IHsKICAgImF1dGgiOiAiWTJrdGRYTmxjanB0WVdSbExYVndMWFJ2YTJWdSIKICB9CiB9Cn0=

try_it_out 5: clean up
    command:
        rm -rf /tmp/p18-2; echo cleaned
    output:
        cleaned
NOTES

#3. write a 21-line registry login in python and walk the 401, token and 200 steps with curl.
# write the server
rm -rf /tmp/p18-3 && mkdir -p /tmp/p18-3 && cd /tmp/p18-3
cat > reg.py <<'X'
import base64, json, secrets
from http.server import BaseHTTPRequestHandler, HTTPServer
TOKENS = set()
GOOD = "Basic " + base64.b64encode(b"deployer:made-up-pw-5").decode()
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def reply(self, code, body=b"", headers=None):
        self.send_response(code)
        for k, v in (headers or {}).items(): self.send_header(k, v)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        auth = self.headers.get("Authorization", "")
        if self.path == "/v2/token":
            if auth != GOOD: return self.reply(401)
            t = secrets.token_hex(8); TOKENS.add(t)
            return self.reply(200, json.dumps({"token": t}).encode())
        if self.path == "/v2/":
            if auth.startswith("Bearer ") and auth[7:] in TOKENS: return self.reply(200, b"{}")
            return self.reply(401, headers={"WWW-Authenticate": 'Bearer realm="http://127.0.0.1:21810/v2/token",service="toy"'})
        self.reply(404)
HTTPServer(("127.0.0.1", 21810), H).serve_forever()
X
wc -l reg.py
# start it
cd /tmp/p18-3; setsid nohup python3 reg.py > server.log 2>&1 < /dev/null & echo $! > /tmp/p18-3.pid; sleep 1; echo started
# step 1: ask without a login
curl -s -i http://127.0.0.1:21810/v2/ | tr -d '\r' | grep -E "HTTP|WWW-Authenticate"
# step 2: ask for a token, first with a wrong password
curl -s -o /dev/null -w "wrong password: %{http_code}\n" -u deployer:wrong http://127.0.0.1:21810/v2/token
curl -s -u deployer:made-up-pw-5 http://127.0.0.1:21810/v2/token | python3 -c "import json,sys; t=json.load(sys.stdin)['token']; print('token length:', len(t))"
# step 3: repeat the first request with the token
T=$(curl -s -u deployer:made-up-pw-5 http://127.0.0.1:21810/v2/token | python3 -c "import json,sys; print(json.load(sys.stdin)['token'])")
curl -s -o /dev/null -w "with the token: %{http_code}\n" -H "Authorization: Bearer $T" http://127.0.0.1:21810/v2/
curl -s -o /dev/null -w "with a made-up token: %{http_code}\n" -H "Authorization: Bearer 0123456789abcdef" http://127.0.0.1:21810/v2/
# stop the server and clean up
kill $(cat /tmp/p18-3.pid); sleep 1; cd /tmp; rm -rf /tmp/p18-3 /tmp/p18-3.pid; echo cleaned
: <<'NOTES'
a registry answers an unauthenticated request with 401 and a header that says where to get a token
the client sends the user and the password to that token address and gets a token
the client repeats the first request with Authorization: Bearer <token> and gets 200
a wrong password gets 401 at the token address, a made-up token gets 401 at the first address again
this is the first part of the conversation of docker login and docker push
the server runs on port 21810 and is stopped by its process id at the end

try_it_out 1: write the server
    command:
        rm -rf /tmp/p18-3 && mkdir -p /tmp/p18-3 && cd /tmp/p18-3
        cat > reg.py <<'X'
        import base64, json, secrets
        from http.server import BaseHTTPRequestHandler, HTTPServer
        TOKENS = set()
        GOOD = "Basic " + base64.b64encode(b"deployer:made-up-pw-5").decode()
        class H(BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def reply(self, code, body=b"", headers=None):
                self.send_response(code)
                for k, v in (headers or {}).items(): self.send_header(k, v)
                self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
            def do_GET(self):
                auth = self.headers.get("Authorization", "")
                if self.path == "/v2/token":
                    if auth != GOOD: return self.reply(401)
                    t = secrets.token_hex(8); TOKENS.add(t)
                    return self.reply(200, json.dumps({"token": t}).encode())
                if self.path == "/v2/":
                    if auth.startswith("Bearer ") and auth[7:] in TOKENS: return self.reply(200, b"{}")
                    return self.reply(401, headers={"WWW-Authenticate": 'Bearer realm="http://127.0.0.1:21810/v2/token",service="toy"'})
                self.reply(404)
        HTTPServer(("127.0.0.1", 21810), H).serve_forever()
        X
        wc -l reg.py
    output:
        21 reg.py

try_it_out 2: start it
    command:
        cd /tmp/p18-3; setsid nohup python3 reg.py > server.log 2>&1 < /dev/null & echo $! > /tmp/p18-3.pid; sleep 1; echo started
    output:
        started

try_it_out 3: step 1: ask without a login
    command:
        curl -s -i http://127.0.0.1:21810/v2/ | tr -d '\r' | grep -E "HTTP|WWW-Authenticate"
    output:
        HTTP/1.0 401 Unauthorized
        Server: BaseHTTP/0.6 Python/3.13.18
        WWW-Authenticate: Bearer realm="http://127.0.0.1:21810/v2/token",service="toy"

try_it_out 4: step 2: ask for a token, first with a wrong password
    command:
        curl -s -o /dev/null -w "wrong password: %{http_code}\n" -u deployer:wrong http://127.0.0.1:21810/v2/token
        curl -s -u deployer:made-up-pw-5 http://127.0.0.1:21810/v2/token | python3 -c "import json,sys; t=json.load(sys.stdin)['token']; print('token length:', len(t))"
    output:
        wrong password: 401
        token length: 16

try_it_out 5: step 3: repeat the first request with the token
    command:
        T=$(curl -s -u deployer:made-up-pw-5 http://127.0.0.1:21810/v2/token | python3 -c "import json,sys; print(json.load(sys.stdin)['token'])")
        curl -s -o /dev/null -w "with the token: %{http_code}\n" -H "Authorization: Bearer $T" http://127.0.0.1:21810/v2/
        curl -s -o /dev/null -w "with a made-up token: %{http_code}\n" -H "Authorization: Bearer 0123456789abcdef" http://127.0.0.1:21810/v2/
    output:
        with the token: 200
        with a made-up token: 401

try_it_out 6: stop the server and clean up
    command:
        kill $(cat /tmp/p18-3.pid); sleep 1; cd /tmp; rm -rf /tmp/p18-3 /tmp/p18-3.pid; echo cleaned
    output:
        cleaned
NOTES

#4. tag a local image with an artifactory style name and show that the tag is a second name for the same image.
# show the starting image
docker images --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}' "$PYIMG"
# tag it
docker tag "$PYIMG" artifactory.example.com/docker-virtual/p18-demo:44-1dcebe6 && echo tagged
# both names, same id
docker images --format '{{.Repository}}:{{.Tag}}  {{.ID}}' | grep -E "p18-demo|^${PYIMG}" | sort
# remove only the new name
docker rmi artifactory.example.com/docker-virtual/p18-demo:44-1dcebe6 && docker images --format '{{.Repository}}:{{.Tag}}' | grep -c p18-demo; docker image inspect "$PYIMG" --format 'still here: {{.Id}}' | cut -c1-30
: <<'NOTES'
docker tag adds a name to an image, it copies no data
the new name starts with the host and the repository, because docker decides the destination of a push from the name
docker images shows both names with the same image id
removing the new name with docker rmi removes only that name, the original name and the image stay
nothing is pushed here: the host is made up and no artifactory is needed
PYIMG is the image used as the example, pybase:2 on the machine that wrote this file

try_it_out 1: show the starting image
    command:
        docker images --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}' "$PYIMG"
    output:
        REPOSITORY:TAG   IMAGE ID
        pybase:2         a72c4e499215

try_it_out 2: tag it
    command:
        docker tag "$PYIMG" artifactory.example.com/docker-virtual/p18-demo:44-1dcebe6 && echo tagged
    output:
        tagged

try_it_out 3: both names, same id
    command:
        docker images --format '{{.Repository}}:{{.Tag}}  {{.ID}}' | grep -E "p18-demo|^${PYIMG}" | sort
    output:
        artifactory.example.com/docker-virtual/p18-demo:44-1dcebe6  a72c4e499215
        pybase:2  a72c4e499215

try_it_out 4: remove only the new name
    command:
        docker rmi artifactory.example.com/docker-virtual/p18-demo:44-1dcebe6 && docker images --format '{{.Repository}}:{{.Tag}}' | grep -c p18-demo; docker image inspect "$PYIMG" --format 'still here: {{.Id}}' | cut -c1-30
    output:
        Untagged: artifactory.example.com/docker-virtual/p18-demo:44-1dcebe6
        0
        still here: sha256:a72c4e49921
NOTES

#5. run pip against an index that needs a login: see the message without a login, then use a .netrc file.
# build a wheel and the index folder
rm -rf /tmp/p18-5 && mkdir -p /tmp/p18-5/www/simple/accounts-utils /tmp/p18-5/home && cd /tmp/p18-5
cat > mkwheel.py <<'X'
import sys, zipfile, hashlib, base64
name, ver, out = sys.argv[1:4]
d = f"{name}-{ver}.dist-info"
files = {f"{name}/__init__.py": 'SOURCE = "internal index"\n',
         f"{d}/METADATA": f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n",
         f"{d}/WHEEL": "Wheel-Version: 1.0\nGenerator: hand\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
rec = "".join(f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(t.encode()).digest()).rstrip(b'=').decode()},{len(t)}\n" for p, t in files.items())
files[f"{d}/RECORD"] = rec + f"{d}/RECORD,,\n"
with zipfile.ZipFile(f"{out}/{name}-{ver}-py3-none-any.whl", "w") as z:
    for p, t in files.items(): z.writestr(zipfile.ZipInfo(p, (2023, 11, 14, 22, 13, 20)), t)
X
python3 mkwheel.py accounts_utils 1.1.0 www
echo '<html><body><a href="../../accounts_utils-1.1.0-py3-none-any.whl">accounts_utils-1.1.0-py3-none-any.whl</a></body></html>' > www/simple/accounts-utils/index.html
find www -type f | sort
# write the index server with a login
cd /tmp/p18-5
cat > index.py <<'X'
import base64
from http.server import SimpleHTTPRequestHandler, HTTPServer
GOOD = "Basic " + base64.b64encode(b"jenkins-bot:made-up-token-abc123").decode()
class H(SimpleHTTPRequestHandler):
    def __init__(self, *a, **k): super().__init__(*a, directory="www", **k)
    def log_message(self, *a): pass
    def do_GET(self):
        if self.headers.get("Authorization") != GOOD:
            self.send_response(401); self.send_header("WWW-Authenticate", 'Basic realm="pypi"'); self.send_header("Content-Length", "0"); self.end_headers(); return
        super().do_GET()
HTTPServer(("127.0.0.1", 21811), H).serve_forever()
X
setsid nohup python3 index.py > server.log 2>&1 < /dev/null & echo $! > /tmp/p18-5.pid; sleep 1; echo started
# write pip.conf
cd /tmp/p18-5; printf '[global]\nindex-url = http://127.0.0.1:21811/simple/\ntrusted-host = 127.0.0.1\ndisable-pip-version-check = true\n' > pip.conf && cat pip.conf && PIP_CONFIG_FILE=/tmp/p18-5/pip.conf pip config list | grep -E "index-url|trusted-host|config-file"
# install without a login
cd /tmp/p18-5; HOME=/tmp/p18-5/home PIP_CONFIG_FILE=/tmp/p18-5/pip.conf pip install --no-input --no-cache-dir --no-deps --target site accounts-utils 2>&1 | tail -2
# write .netrc and install again
cd /tmp/p18-5; printf 'machine 127.0.0.1\n  login jenkins-bot\n  password made-up-token-abc123\n' > home/.netrc && chmod 600 home/.netrc
HOME=/tmp/p18-5/home PIP_CONFIG_FILE=/tmp/p18-5/pip.conf pip install --no-input --no-cache-dir --no-deps --target site accounts-utils 2>&1 | grep -E "Looking|Downloading|Successfully"
PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
# stop the server and clean up
kill $(cat /tmp/p18-5.pid); sleep 1; cd /tmp; rm -rf /tmp/p18-5 /tmp/p18-5.pid; echo cleaned
: <<'NOTES'
the index is a short python server (12 lines) that answers 401 unless the request has the right basic login
pip does not say unauthorized: without a login it prints from versions: none, the same words as for a package that does not exist
pip reads a .netrc file in the home folder, so the login stays out of the command and out of pip.conf
pip.conf names the index, PIP_CONFIG_FILE points pip to it so your own pip settings are not touched
the wheel is built by a small python helper, so no build tool is needed
the server runs on port 21811 and is stopped by its process id at the end

try_it_out 1: build a wheel and the index folder
    command:
        rm -rf /tmp/p18-5 && mkdir -p /tmp/p18-5/www/simple/accounts-utils /tmp/p18-5/home && cd /tmp/p18-5
        cat > mkwheel.py <<'X'
        import sys, zipfile, hashlib, base64
        name, ver, out = sys.argv[1:4]
        d = f"{name}-{ver}.dist-info"
        files = {f"{name}/__init__.py": 'SOURCE = "internal index"\n',
                 f"{d}/METADATA": f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n",
                 f"{d}/WHEEL": "Wheel-Version: 1.0\nGenerator: hand\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
        rec = "".join(f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(t.encode()).digest()).rstrip(b'=').decode()},{len(t)}\n" for p, t in files.items())
        files[f"{d}/RECORD"] = rec + f"{d}/RECORD,,\n"
        with zipfile.ZipFile(f"{out}/{name}-{ver}-py3-none-any.whl", "w") as z:
            for p, t in files.items(): z.writestr(zipfile.ZipInfo(p, (2023, 11, 14, 22, 13, 20)), t)
        X
        python3 mkwheel.py accounts_utils 1.1.0 www
        echo '<html><body><a href="../../accounts_utils-1.1.0-py3-none-any.whl">accounts_utils-1.1.0-py3-none-any.whl</a></body></html>' > www/simple/accounts-utils/index.html
        find www -type f | sort
    output:
        www/accounts_utils-1.1.0-py3-none-any.whl
        www/simple/accounts-utils/index.html

try_it_out 2: write the index server with a login
    command:
        cd /tmp/p18-5
        cat > index.py <<'X'
        import base64
        from http.server import SimpleHTTPRequestHandler, HTTPServer
        GOOD = "Basic " + base64.b64encode(b"jenkins-bot:made-up-token-abc123").decode()
        class H(SimpleHTTPRequestHandler):
            def __init__(self, *a, **k): super().__init__(*a, directory="www", **k)
            def log_message(self, *a): pass
            def do_GET(self):
                if self.headers.get("Authorization") != GOOD:
                    self.send_response(401); self.send_header("WWW-Authenticate", 'Basic realm="pypi"'); self.send_header("Content-Length", "0"); self.end_headers(); return
                super().do_GET()
        HTTPServer(("127.0.0.1", 21811), H).serve_forever()
        X
        setsid nohup python3 index.py > server.log 2>&1 < /dev/null & echo $! > /tmp/p18-5.pid; sleep 1; echo started
    output:
        started

try_it_out 3: write pip.conf
    command:
        cd /tmp/p18-5; printf '[global]\nindex-url = http://127.0.0.1:21811/simple/\ntrusted-host = 127.0.0.1\ndisable-pip-version-check = true\n' > pip.conf && cat pip.conf && PIP_CONFIG_FILE=/tmp/p18-5/pip.conf pip config list | grep -E "index-url|trusted-host|config-file"
    output:
        [global]
        index-url = http://127.0.0.1:21811/simple/
        trusted-host = 127.0.0.1
        disable-pip-version-check = true
        global.index-url='http://127.0.0.1:21811/simple/'
        global.trusted-host='127.0.0.1'
        :env:.config-file='/tmp/p18-5/pip.conf'

try_it_out 4: install without a login
    command:
        cd /tmp/p18-5; HOME=/tmp/p18-5/home PIP_CONFIG_FILE=/tmp/p18-5/pip.conf pip install --no-input --no-cache-dir --no-deps --target site accounts-utils 2>&1 | tail -2
    output:
        ERROR: Could not find a version that satisfies the requirement accounts-utils (from versions: none)
        ERROR: No matching distribution found for accounts-utils

try_it_out 5: write .netrc and install again
    command:
        cd /tmp/p18-5; printf 'machine 127.0.0.1\n  login jenkins-bot\n  password made-up-token-abc123\n' > home/.netrc && chmod 600 home/.netrc
        HOME=/tmp/p18-5/home PIP_CONFIG_FILE=/tmp/p18-5/pip.conf pip install --no-input --no-cache-dir --no-deps --target site accounts-utils 2>&1 | grep -E "Looking|Downloading|Successfully"
        PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
    output:
        Looking in indexes: http://127.0.0.1:21811/simple/
          Downloading accounts_utils-1.1.0-py3-none-any.whl (1.1 kB)
        Successfully installed accounts-utils-1.1.0
        internal index

try_it_out 6: stop the server and clean up
    command:
        kill $(cat /tmp/p18-5.pid); sleep 1; cd /tmp; rm -rf /tmp/p18-5 /tmp/p18-5.pid; echo cleaned
    output:
        cleaned
NOTES

#6. write a build-info record for two files with their checksums, and check one entry against the tool.
# make two files and the script
rm -rf /tmp/p18-6 && mkdir -p /tmp/p18-6 && cd /tmp/p18-6
printf 'layer one\n' > layer1.bin; printf 'layer two\n' > layer2.bin
cat > mkinfo.py <<'X'
import hashlib, json, sys
def sums(path):
    data = open(path, "rb").read()
    return {"sha1": hashlib.sha1(data).hexdigest(), "sha256": hashlib.sha256(data).hexdigest(), "md5": hashlib.md5(data).hexdigest()}
doc = {"version": "1.0.1", "name": "accounts-api-pipeline", "number": "44",
       "vcs": [{"revision": "1dcebe6", "url": "https://github.com/example/accounts-api.git", "branch": "main"}],
       "modules": [{"id": "accounts-api:44-1dcebe6", "type": "docker",
                    "artifacts": [{"name": n, **sums(n)} for n in sys.argv[1:]]}]}
print(json.dumps(doc, indent=2))
X
python3 mkinfo.py layer1.bin layer2.bin > build-info.json; wc -l build-info.json
# read it
cd /tmp/p18-6 && python3 -c "
import json
d = json.load(open('build-info.json'))
print(d['name'], d['number'], d['vcs'][0]['revision'])
for a in d['modules'][0]['artifacts']: print(a['name'], a['sha1'][:12])"
# check one entry against sha1sum
cd /tmp/p18-6 && sha1sum layer1.bin | cut -c1-12
# change a file and see the mismatch
cd /tmp/p18-6 && printf 'layer one changed\n' > layer1.bin && sha1sum layer1.bin | cut -c1-12
# clean up
rm -rf /tmp/p18-6; echo cleaned
: <<'NOTES'
build info names a build (name and number), the commit, and the files it produced with their sha1, sha256 and md5
the script reads the real files, so the checksums are real, and the json shape follows the documented one
the check at the end compares the sha1 in the json with sha1sum of the file: they must be the same
artifactory refuses a build whose artifacts are missing or have other checksums, so the record is published after the push
the commit id and the urls are made up

try_it_out 1: make two files and the script
    command:
        rm -rf /tmp/p18-6 && mkdir -p /tmp/p18-6 && cd /tmp/p18-6
        printf 'layer one\n' > layer1.bin; printf 'layer two\n' > layer2.bin
        cat > mkinfo.py <<'X'
        import hashlib, json, sys
        def sums(path):
            data = open(path, "rb").read()
            return {"sha1": hashlib.sha1(data).hexdigest(), "sha256": hashlib.sha256(data).hexdigest(), "md5": hashlib.md5(data).hexdigest()}
        doc = {"version": "1.0.1", "name": "accounts-api-pipeline", "number": "44",
               "vcs": [{"revision": "1dcebe6", "url": "https://github.com/example/accounts-api.git", "branch": "main"}],
               "modules": [{"id": "accounts-api:44-1dcebe6", "type": "docker",
                            "artifacts": [{"name": n, **sums(n)} for n in sys.argv[1:]]}]}
        print(json.dumps(doc, indent=2))
        X
        python3 mkinfo.py layer1.bin layer2.bin > build-info.json; wc -l build-info.json
    output:
        32 build-info.json

try_it_out 2: read it
    command:
        cd /tmp/p18-6 && python3 -c "
        import json
        d = json.load(open('build-info.json'))
        print(d['name'], d['number'], d['vcs'][0]['revision'])
        for a in d['modules'][0]['artifacts']: print(a['name'], a['sha1'][:12])"
    output:
        accounts-api-pipeline 44 1dcebe6
        layer1.bin b31ba96848a4
        layer2.bin 5226fced7d14

try_it_out 3: check one entry against sha1sum
    command:
        cd /tmp/p18-6 && sha1sum layer1.bin | cut -c1-12
    output:
        b31ba96848a4

try_it_out 4: change a file and see the mismatch
    command:
        cd /tmp/p18-6 && printf 'layer one changed\n' > layer1.bin && sha1sum layer1.bin | cut -c1-12
    output:
        606307d2d425

try_it_out 5: clean up
    command:
        rm -rf /tmp/p18-6; echo cleaned
    output:
        cleaned
NOTES

#7. test which environment variable names a build-info exclude list removes, and see what a shorter list leaves in.
# write the check
rm -rf /tmp/p18-7 && mkdir -p /tmp/p18-7 && cd /tmp/p18-7
cat > excl.py <<'X'
from fnmatch import fnmatch
NAMES = ["BUILD_NUMBER", "JOB_NAME", "GIT_BRANCH", "ART_PASS", "DB_PASSWORD", "SERVICE_PSW", "API_KEY", "GITHUB_TOKEN", "OAUTH_HEADER", "AUTHORIZATION", "PATH"]
DEFAULT = "*password*;*psw*;*secret*;*key*;*token*;*auth*"
SHORT = "*password*;*secret*;*key*;*token*"
def kept(patterns):
    pats = patterns.split(";")
    return [n for n in NAMES if not any(fnmatch(n.lower(), p) for p in pats)]
print("default list keeps:", kept(DEFAULT))
print("short list keeps  :", kept(SHORT))
print("lost by the short list:", sorted(set(kept(SHORT)) - set(kept(DEFAULT))))
X
python3 excl.py
# clean up
rm -rf /tmp/p18-7; echo cleaned
: <<'NOTES'
jf rt build-publish with --collect-env adds the environment, --env-exclude removes the names that match its patterns
the patterns use a star and are matched without regard to upper or lower case in this model
the default list from the jfrog page is *password*;*psw*;*secret*;*key*;*token*;*auth*
writing your own list replaces the default, so a list of four patterns loses *psw* and *auth*
the variable names are made up, no value is printed

try_it_out 1: write the check
    command:
        rm -rf /tmp/p18-7 && mkdir -p /tmp/p18-7 && cd /tmp/p18-7
        cat > excl.py <<'X'
        from fnmatch import fnmatch
        NAMES = ["BUILD_NUMBER", "JOB_NAME", "GIT_BRANCH", "ART_PASS", "DB_PASSWORD", "SERVICE_PSW", "API_KEY", "GITHUB_TOKEN", "OAUTH_HEADER", "AUTHORIZATION", "PATH"]
        DEFAULT = "*password*;*psw*;*secret*;*key*;*token*;*auth*"
        SHORT = "*password*;*secret*;*key*;*token*"
        def kept(patterns):
            pats = patterns.split(";")
            return [n for n in NAMES if not any(fnmatch(n.lower(), p) for p in pats)]
        print("default list keeps:", kept(DEFAULT))
        print("short list keeps  :", kept(SHORT))
        print("lost by the short list:", sorted(set(kept(SHORT)) - set(kept(DEFAULT))))
        X
        python3 excl.py
    output:
        default list keeps: ['BUILD_NUMBER', 'JOB_NAME', 'GIT_BRANCH', 'ART_PASS', 'PATH']
        short list keeps  : ['BUILD_NUMBER', 'JOB_NAME', 'GIT_BRANCH', 'ART_PASS', 'SERVICE_PSW', 'OAUTH_HEADER', 'AUTHORIZATION', 'PATH']
        lost by the short list: ['AUTHORIZATION', 'OAUTH_HEADER', 'SERVICE_PSW']

try_it_out 2: clean up
    command:
        rm -rf /tmp/p18-7; echo cleaned
    output:
        cleaned
NOTES

#8. check the order of the stages of a Jenkinsfile: push before deploy to dev, and promote after the approval and before deploy to prod.
# write a Jenkinsfile with the stage names
rm -rf /tmp/p18-8 && mkdir -p /tmp/p18-8 && cd /tmp/p18-8
cat > Jenkinsfile <<'X'
pipeline {
    agent any
    stages {
        stage('Build image') { steps { echo 'build' } }
        stage('Smoke test') { steps { echo 'test' } }
        stage('Push to Artifactory') { steps { echo 'push' } }
        stage('Deploy to dev') { steps { echo 'dev' } }
        stage('Approve prod') { steps { echo 'approve' } }
        stage('Promote in Artifactory') { steps { echo 'promote' } }
        stage('Deploy to prod') { steps { echo 'prod' } }
    }
}
X
grep -n "stage('" Jenkinsfile | sed -E "s/^([0-9]+):.*stage\('([^']+)'.*/\1 \2/"
# write the checker
cd /tmp/p18-8
cat > order.py <<'X'
import re, sys
text = open(sys.argv[1]).read()
names = re.findall(r"stage\('([^']+)'", text)
pos = {n: i for i, n in enumerate(names)}
rules = [("Push to Artifactory", "Deploy to dev"), ("Approve prod", "Promote in Artifactory"), ("Promote in Artifactory", "Deploy to prod")]
bad = 0
for a, b in rules:
    ok = a in pos and b in pos and pos[a] < pos[b]
    print("ok " if ok else "BAD", a, "before", b); bad += not ok
if re.search(r"(?i)(pass\w*|token\w*|secret\w*)\s*[:=]\s*['\"][^'\"$]+['\"]", text):
    print("BAD a literal secret is in the file"); bad += 1
else:
    print("ok  no literal secret in the file")
sys.exit(1 if bad else 0)
X
python3 order.py Jenkinsfile; echo "exit code: $?"
# swap two stages and a secret in, and run it again
cd /tmp/p18-8 && sed -e "s/Promote in Artifactory/TMP/; s/Approve prod/Promote in Artifactory/; s/TMP/Approve prod/" Jenkinsfile > bad.groovy && echo "environment { ART_PASS = 'secret123' }" >> bad.groovy && python3 order.py bad.groovy; echo "exit code: $?"
# clean up
rm -rf /tmp/p18-8; echo cleaned
: <<'NOTES'
a promotion that comes before the approval marks an image as released that nobody approved
a promotion after the production deploy marks it too late, the cluster could already run an image that is not in the release repository
the check lists the stage names with their line numbers, then compares positions with python
the Jenkinsfile in the heredoc has the seven stages of the diagram of the doc, with no commands, only the names
the second check looks for a literal password in the text: credentials must come from withCredentials, never be typed in the file
the last run swaps two stages on purpose to see the check fail

try_it_out 1: write a Jenkinsfile with the stage names
    command:
        rm -rf /tmp/p18-8 && mkdir -p /tmp/p18-8 && cd /tmp/p18-8
        cat > Jenkinsfile <<'X'
        pipeline {
            agent any
            stages {
                stage('Build image') { steps { echo 'build' } }
                stage('Smoke test') { steps { echo 'test' } }
                stage('Push to Artifactory') { steps { echo 'push' } }
                stage('Deploy to dev') { steps { echo 'dev' } }
                stage('Approve prod') { steps { echo 'approve' } }
                stage('Promote in Artifactory') { steps { echo 'promote' } }
                stage('Deploy to prod') { steps { echo 'prod' } }
            }
        }
        X
        grep -n "stage('" Jenkinsfile | sed -E "s/^([0-9]+):.*stage\('([^']+)'.*/\1 \2/"
    output:
        4 Build image
        5 Smoke test
        6 Push to Artifactory
        7 Deploy to dev
        8 Approve prod
        9 Promote in Artifactory
        10 Deploy to prod

try_it_out 2: write the checker
    command:
        cd /tmp/p18-8
        cat > order.py <<'X'
        import re, sys
        text = open(sys.argv[1]).read()
        names = re.findall(r"stage\('([^']+)'", text)
        pos = {n: i for i, n in enumerate(names)}
        rules = [("Push to Artifactory", "Deploy to dev"), ("Approve prod", "Promote in Artifactory"), ("Promote in Artifactory", "Deploy to prod")]
        bad = 0
        for a, b in rules:
            ok = a in pos and b in pos and pos[a] < pos[b]
            print("ok " if ok else "BAD", a, "before", b); bad += not ok
        if re.search(r"(?i)(pass\w*|token\w*|secret\w*)\s*[:=]\s*['\"][^'\"$]+['\"]", text):
            print("BAD a literal secret is in the file"); bad += 1
        else:
            print("ok  no literal secret in the file")
        sys.exit(1 if bad else 0)
        X
        python3 order.py Jenkinsfile; echo "exit code: $?"
    output:
        ok  Push to Artifactory before Deploy to dev
        ok  Approve prod before Promote in Artifactory
        ok  Promote in Artifactory before Deploy to prod
        ok  no literal secret in the file
        exit code: 0

try_it_out 3: swap two stages and a secret in, and run it again
    command:
        cd /tmp/p18-8 && sed -e "s/Promote in Artifactory/TMP/; s/Approve prod/Promote in Artifactory/; s/TMP/Approve prod/" Jenkinsfile > bad.groovy && echo "environment { ART_PASS = 'secret123' }" >> bad.groovy && python3 order.py bad.groovy; echo "exit code: $?"
    output:
        ok  Push to Artifactory before Deploy to dev
        BAD Approve prod before Promote in Artifactory
        ok  Promote in Artifactory before Deploy to prod
        BAD a literal secret is in the file
        exit code: 1

try_it_out 4: clean up
    command:
        rm -rf /tmp/p18-8; echo cleaned
    output:
        cleaned
NOTES
