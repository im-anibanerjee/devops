# 21 cicd and jenkins architecture: solved practice questions
# every question is small and runs on its own, with only bash, git, python3, curl and (for question 2) docker compose
# run the whole file with: bash "21 cicd and jenkins architecture.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# no jenkins is needed: the questions use small stand-ins and real tools (git hooks, curl, tar, docker compose config)
# the stand-in web server of question 6 is written by the question itself, it is not jenkins
# docker compose config only reads a file, it does not pull any image, so no base image is needed
# the multi-line blocks written as : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# each question builds its own small folder under /tmp, so this file stands alone
# the outputs were printed when each question was run for real, times and ports will differ on your machine

#1. write a three-stage pipeline in shell where the first failing stage stops the rest, and run it with a good and a bad commit.
# make the project and the pipeline script
rm -rf /tmp/p14-1 && mkdir -p /tmp/p14-1 && cd /tmp/p14-1
printf 'def add(a, b):\n    return a + b\n' > calc.py
printf 'from calc import add\n\ndef test_add():\n    assert add(2, 3) == 5\n' > test_calc.py
cat > ci.sh <<'X'
stage() { echo "=== stage: $1"; shift; "$@"; rc=$?; echo "=== exit code: $rc"; return $rc; }
stage lint python3 -m compileall -q . || { echo "RESULT: failed in lint"; exit 1; }
stage test python3 -m pytest -q -p no:cacheprovider test_calc.py || { echo "RESULT: failed in test"; exit 1; }
stage package tar -czf app-1.tar.gz calc.py || exit 1
echo "RESULT: success"
X
ls
# run it on the good commit
cd /tmp/p14-1 && bash ci.sh; echo "pipeline exit code: $?"
# make a bad commit and run it again
cd /tmp/p14-1 && rm -rf __pycache__ app-1.tar.gz && printf 'def add(a, b):\n    return a - b\n' > calc.py && bash ci.sh 2>&1 | grep -E "^(===|RESULT|FAILED)"; ls
# clean up
rm -rf /tmp/p14-1; echo cleaned
: <<'NOTES'
a pipeline is a list of commands, the first one that fails stops the rest
the exit code is the only language: 0 is success, anything else is failure
lint passes on the bad commit because a - b is valid python, only the test notices
the package stage never runs for the bad commit, so no broken artifact exists
the compiled-code folder is removed first because python could reuse an old compiled copy of a file edited within the same second

try_it_out 1: make the project and the pipeline script
    command:
        rm -rf /tmp/p14-1 && mkdir -p /tmp/p14-1 && cd /tmp/p14-1
        printf 'def add(a, b):\n    return a + b\n' > calc.py
        printf 'from calc import add\n\ndef test_add():\n    assert add(2, 3) == 5\n' > test_calc.py
        cat > ci.sh <<'X'
        stage() { echo "=== stage: $1"; shift; "$@"; rc=$?; echo "=== exit code: $rc"; return $rc; }
        stage lint python3 -m compileall -q . || { echo "RESULT: failed in lint"; exit 1; }
        stage test python3 -m pytest -q -p no:cacheprovider test_calc.py || { echo "RESULT: failed in test"; exit 1; }
        stage package tar -czf app-1.tar.gz calc.py || exit 1
        echo "RESULT: success"
        X
        ls
    output:
        calc.py
        ci.sh
        test_calc.py

try_it_out 2: run it on the good commit
    command:
        cd /tmp/p14-1 && bash ci.sh; echo "pipeline exit code: $?"
    output:
        === stage: lint
        === exit code: 0
        === stage: test
        .                                                                        [100%]
        1 passed in 0.00s
        === exit code: 0
        === stage: package
        === exit code: 0
        RESULT: success
        pipeline exit code: 0

try_it_out 3: make a bad commit and run it again
    command:
        cd /tmp/p14-1 && rm -rf __pycache__ app-1.tar.gz && printf 'def add(a, b):\n    return a - b\n' > calc.py && bash ci.sh 2>&1 | grep -E "^(===|RESULT|FAILED)"; ls
    output:
        === stage: lint
        === exit code: 0
        === stage: test
        =================================== FAILURES ===================================
        =========================== short test summary info ============================
        FAILED test_calc.py::test_add - assert -1 == 5
        === exit code: 1
        RESULT: failed in test
        __pycache__
        calc.py
        ci.sh
        test_calc.py

try_it_out 4: clean up
    command:
        rm -rf /tmp/p14-1; echo cleaned
    output:
        cleaned
NOTES

#2. check a jenkins compose file without starting jenkins.
# write the compose file
rm -rf /tmp/p14-2 && mkdir -p /tmp/p14-2 && cd /tmp/p14-2
cat > compose.yaml <<'X'
name: d14-jenkins-practice
services:
  jenkins:
    image: jenkins/jenkins:lts-jdk21
    restart: unless-stopped
    ports:
      - "8080:8080"
      - "50000:50000"
    volumes:
      - jenkins_home:/var/jenkins_home
volumes:
  jenkins_home:
X
cat compose.yaml
# validate it and list what it defines
cd /tmp/p14-2 && docker compose -f compose.yaml config --quiet && echo "valid"; docker compose -f compose.yaml config --services; docker compose -f compose.yaml config --volumes
# clean up
rm -rf /tmp/p14-2; echo cleaned
: <<'NOTES'
docker compose config reads and validates a compose file, it pulls nothing and starts nothing
--services prints the service names, --volumes prints the named volumes
the volume on /var/jenkins_home is what keeps jobs, builds and credentials when the container is replaced
the file is the learning file of the doc, jenkins itself was not started

try_it_out 1: write the compose file
    command:
        rm -rf /tmp/p14-2 && mkdir -p /tmp/p14-2 && cd /tmp/p14-2
        cat > compose.yaml <<'X'
        name: d14-jenkins-practice
        services:
          jenkins:
            image: jenkins/jenkins:lts-jdk21
            restart: unless-stopped
            ports:
              - "8080:8080"
              - "50000:50000"
            volumes:
              - jenkins_home:/var/jenkins_home
        volumes:
          jenkins_home:
        X
        cat compose.yaml
    output:
        name: d14-jenkins-practice
        services:
          jenkins:
            image: jenkins/jenkins:lts-jdk21
            restart: unless-stopped
            ports:
              - "8080:8080"
              - "50000:50000"
            volumes:
              - jenkins_home:/var/jenkins_home
        volumes:
          jenkins_home:

try_it_out 2: validate it and list what it defines
    command:
        cd /tmp/p14-2 && docker compose -f compose.yaml config --quiet && echo "valid"; docker compose -f compose.yaml config --services; docker compose -f compose.yaml config --volumes
    output:
        valid
        jenkins
        jenkins_home

try_it_out 3: clean up
    command:
        rm -rf /tmp/p14-2; echo cleaned
    output:
        cleaned
NOTES

#3. model a build queue where the controller has 0 executors and no agent exists.
# write the model
rm -rf /tmp/p14-3 && mkdir -p /tmp/p14-3 && cd /tmp/p14-3
cat > model.py <<'X'
def run(title, nodes, jobs):
    free = {n: ex for n, (labels, ex) in nodes.items()}
    waiting, t = list(jobs), 0
    print("==", title)
    while waiting and t < 10:
        for j in list(waiting):
            n = next((n for n, (labels, ex) in nodes.items() if free[n] > 0 and j[1] in labels), None)
            if n:
                free[n] -= 1; waiting.remove(j); print(f"  t={t} {j[0]} starts on {n}")
        t += 1
        free = {n: ex for n, (labels, ex) in nodes.items()}   # one minute builds: executors free again
    for j in waiting:
        print(f"  still waiting after {t} minutes: {j[0]} (needs label {j[1]})")
jobs = [("build-a", "linux"), ("build-b", "linux"), ("build-c", "linux")]
run("controller with 0 executors, no agent", {"built-in": (["built-in"], 0)}, jobs)
run("plus one agent with one executor", {"built-in": (["built-in"], 0), "agent-1": (["linux"], 1)}, jobs)
X
echo written
# run it
cd /tmp/p14-3 && python3 model.py
# clean up
rm -rf /tmp/p14-3; echo cleaned
: <<'NOTES'
a build needs a free executor on a node that carries the label it asks for
with 0 executors on the controller and no agent, no job can start
adding one agent with one executor and the right label lets the queue drain, one job at a time
this is a teaching model, not jenkins

try_it_out 1: write the model
    command:
        rm -rf /tmp/p14-3 && mkdir -p /tmp/p14-3 && cd /tmp/p14-3
        cat > model.py <<'X'
        def run(title, nodes, jobs):
            free = {n: ex for n, (labels, ex) in nodes.items()}
            waiting, t = list(jobs), 0
            print("==", title)
            while waiting and t < 10:
                for j in list(waiting):
                    n = next((n for n, (labels, ex) in nodes.items() if free[n] > 0 and j[1] in labels), None)
                    if n:
                        free[n] -= 1; waiting.remove(j); print(f"  t={t} {j[0]} starts on {n}")
                t += 1
                free = {n: ex for n, (labels, ex) in nodes.items()}   # one minute builds: executors free again
            for j in waiting:
                print(f"  still waiting after {t} minutes: {j[0]} (needs label {j[1]})")
        jobs = [("build-a", "linux"), ("build-b", "linux"), ("build-c", "linux")]
        run("controller with 0 executors, no agent", {"built-in": (["built-in"], 0)}, jobs)
        run("plus one agent with one executor", {"built-in": (["built-in"], 0), "agent-1": (["linux"], 1)}, jobs)
        X
        echo written
    output:
        written

try_it_out 2: run it
    command:
        cd /tmp/p14-3 && python3 model.py
    output:
        == controller with 0 executors, no agent
          still waiting after 10 minutes: build-a (needs label linux)
          still waiting after 10 minutes: build-b (needs label linux)
          still waiting after 10 minutes: build-c (needs label linux)
        == plus one agent with one executor
          t=0 build-a starts on agent-1
          t=1 build-b starts on agent-1
          t=2 build-c starts on agent-1

try_it_out 3: clean up
    command:
        rm -rf /tmp/p14-3; echo cleaned
    output:
        cleaned
NOTES

#4. show how the H in a cron line spreads ten jobs over a quarter hour.
# run the imitation
python3 - <<'X'
import zlib
jobs = [f"service-{c}-pipeline" for c in "abcdef"]
print("*/15 * * * *   every job at minutes 0 15 30 45")
print("H/15 * * * *   each job gets an offset:")
for j in jobs:
    off = zlib.crc32(j.encode()) % 15
    print(f"  {j:<20} minutes {off} {off + 15} {off + 30} {off + 45}")
X
: <<'NOTES'
without H every job with the same line starts at the same minutes and the controller gets all builds at once
jenkins replaces H with a number taken from the job name, this imitation uses crc32 of the name to show the idea
it is not the hash jenkins uses
so H/15 means every 15 minutes at an offset chosen per job

try_it_out 1: run the imitation
    command:
        python3 - <<'X'
        import zlib
        jobs = [f"service-{c}-pipeline" for c in "abcdef"]
        print("*/15 * * * *   every job at minutes 0 15 30 45")
        print("H/15 * * * *   each job gets an offset:")
        for j in jobs:
            off = zlib.crc32(j.encode()) % 15
            print(f"  {j:<20} minutes {off} {off + 15} {off + 30} {off + 45}")
        X
    output:
        */15 * * * *   every job at minutes 0 15 30 45
        H/15 * * * *   each job gets an offset:
          service-a-pipeline   minutes 9 24 39 54
          service-b-pipeline   minutes 2 17 32 47
          service-c-pipeline   minutes 3 18 33 48
          service-d-pipeline   minutes 0 15 30 45
          service-e-pipeline   minutes 7 22 37 52
          service-f-pipeline   minutes 11 26 41 56
NOTES

#5. make a git hook that fires when someone pushes: a webhook in its simplest form.
# make the server repository, the developer copy and the hook
rm -rf /tmp/p14-5 && mkdir -p /tmp/p14-5 && cd /tmp/p14-5
git init -q --bare host.git
git clone -q host.git dev 2>/dev/null
cat > host.git/hooks/post-receive <<'X'
#!/bin/sh
while read old new ref; do echo "hook fired: $ref moved to $new" >> /tmp/p14-5/hook.log; done
X
chmod +x host.git/hooks/post-receive
ls host.git/hooks | grep -v sample
# push one commit
cd /tmp/p14-5/dev && git config user.email t@example.com && git config user.name tester && echo 1 > f.txt && git add f.txt && git commit -q -m one && git push -q origin HEAD:main 2>/dev/null; echo "pushed"; cat /tmp/p14-5/hook.log
# what a polling loop would ask instead
cd /tmp/p14-5 && git ls-remote host.git refs/heads/main
# clean up
rm -rf /tmp/p14-5; echo cleaned
: <<'NOTES'
a bare repository is what a git server keeps: history without working files
git runs hooks/post-receive by itself on the server after every push
the hook receives one line per updated branch: old commit, new commit, branch name
a real webhook does the same moment, but sends an http request instead of writing a line
git ls-remote is what a polling loop asks, one request every interval whether or not anything changed

try_it_out 1: make the server repository, the developer copy and the hook
    command:
        rm -rf /tmp/p14-5 && mkdir -p /tmp/p14-5 && cd /tmp/p14-5
        git init -q --bare host.git
        git clone -q host.git dev 2>/dev/null
        cat > host.git/hooks/post-receive <<'X'
        #!/bin/sh
        while read old new ref; do echo "hook fired: $ref moved to $new" >> /tmp/p14-5/hook.log; done
        X
        chmod +x host.git/hooks/post-receive
        ls host.git/hooks | grep -v sample
    output:
        post-receive

try_it_out 2: push one commit
    command:
        cd /tmp/p14-5/dev && git config user.email t@example.com && git config user.name tester && echo 1 > f.txt && git add f.txt && git commit -q -m one && git push -q origin HEAD:main 2>/dev/null; echo "pushed"; cat /tmp/p14-5/hook.log
    output:
        pushed
        hook fired: refs/heads/main moved to e010f2f8755c3d15f5985732204b58b2cd77f3fd

try_it_out 3: what a polling loop would ask instead
    command:
        cd /tmp/p14-5 && git ls-remote host.git refs/heads/main
    output:
        e010f2f8755c3d15f5985732204b58b2cd77f3fd	refs/heads/main

try_it_out 4: clean up
    command:
        rm -rf /tmp/p14-5; echo cleaned
    output:
        cleaned
NOTES

#6. call a stand-in build trigger with a wrong token and with the right one.
# write and start the stand-in server
rm -rf /tmp/p14-6 && mkdir -p /tmp/p14-6 && cd /tmp/p14-6
cat > stub.py <<'X'
import base64, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
WANT = "Basic " + base64.b64encode(b"ani:api-token-not-real").decode()
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.headers.get("Authorization") != WANT:
            self.send_response(401); self.end_headers(); return
        self.send_response(201); self.send_header("Location", "http://127.0.0.1:%d/queue/item/1/" % self.server.server_port); self.end_headers()
    def do_GET(self):
        self.send_response(200); self.end_headers()
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
X
(python3 stub.py 21411 >/dev/null 2>&1 & echo $! > pid); for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null http://127.0.0.1:21411/ && break; sleep 0.3; done; echo started
# call with a wrong token
curl -s -o /dev/null -D - -X POST http://127.0.0.1:21411/job/accounts-api-pipeline/build --user ani:wrong-token | head -1
# call with the right token
curl -s -o /dev/null -D - -X POST http://127.0.0.1:21411/job/accounts-api-pipeline/build --user ani:api-token-not-real | grep -E "^(HTTP|Location)"
# stop it and clean up
kill $(cat /tmp/p14-6/pid); rm -rf /tmp/p14-6; echo cleaned
: <<'NOTES'
the real jenkins documents POST /job/NAME/build with --user USER:TOKEN
this stand-in is written here, it is not jenkins, and its 401 answer is its own rule
the right token gives 201 and a Location header that points at a queue item
the token is made up for the test
the server is stopped at the end by its process id

try_it_out 1: write and start the stand-in server
    command:
        rm -rf /tmp/p14-6 && mkdir -p /tmp/p14-6 && cd /tmp/p14-6
        cat > stub.py <<'X'
        import base64, sys
        from http.server import BaseHTTPRequestHandler, HTTPServer
        WANT = "Basic " + base64.b64encode(b"ani:api-token-not-real").decode()
        class H(BaseHTTPRequestHandler):
            def do_POST(self):
                if self.headers.get("Authorization") != WANT:
                    self.send_response(401); self.end_headers(); return
                self.send_response(201); self.send_header("Location", "http://127.0.0.1:%d/queue/item/1/" % self.server.server_port); self.end_headers()
            def do_GET(self):
                self.send_response(200); self.end_headers()
            def log_message(self, *a): pass
        HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
        X
        (python3 stub.py 21411 >/dev/null 2>&1 & echo $! > pid); for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null http://127.0.0.1:21411/ && break; sleep 0.3; done; echo started
    output:
        started

try_it_out 2: call with a wrong token
    command:
        curl -s -o /dev/null -D - -X POST http://127.0.0.1:21411/job/accounts-api-pipeline/build --user ani:wrong-token | head -1
    output:
        HTTP/1.0 401 Unauthorized

try_it_out 3: call with the right token
    command:
        curl -s -o /dev/null -D - -X POST http://127.0.0.1:21411/job/accounts-api-pipeline/build --user ani:api-token-not-real | grep -E "^(HTTP|Location)"
    output:
        HTTP/1.0 201 Created
        Location: http://127.0.0.1:21411/queue/item/1/

try_it_out 4: stop it and clean up
    command:
        kill $(cat /tmp/p14-6/pid); rm -rf /tmp/p14-6; echo cleaned
    output:
        cleaned
NOTES

#7. decode the Authorization header that basic authentication sends.
# encode the way curl does
printf "ani:api-token-not-real" | base64
# decode what an eavesdropper sees
printf "ani:api-token-not-real" | base64 | base64 -d; echo
: <<'NOTES'
curl --user name:token sends the header Authorization: Basic followed by base64 of name:token
base64 is an encoding, not encryption: anyone who sees the request can decode it
so jenkins and its trigger urls are served over https only
the token is made up for the test

try_it_out 1: encode the way curl does
    command:
        printf "ani:api-token-not-real" | base64
    output:
        YW5pOmFwaS10b2tlbi1ub3QtcmVhbA==

try_it_out 2: decode what an eavesdropper sees
    command:
        printf "ani:api-token-not-real" | base64 | base64 -d; echo
    output:
        ani:api-token-not-real
NOTES

#8. build a folder that looks like a jenkins home, back it up with tar and restore it elsewhere.
# make the stand-in home
rm -rf /tmp/p14-8 && mkdir -p /tmp/p14-8/home/jobs/accounts-api-pipeline/builds/1 /tmp/p14-8/home/plugins /tmp/p14-8/home/secrets && cd /tmp/p14-8/home
echo "<flow-definition/>" > jobs/accounts-api-pipeline/config.xml
echo 2 > jobs/accounts-api-pipeline/nextBuildNumber
echo "Finished: SUCCESS" > jobs/accounts-api-pipeline/builds/1/log
echo "made-up key" > secrets/master.key
find . -type f | sort
# back it up
cd /tmp/p14-8 && tar -czf jenkins_home_backup.tar.gz -C home . && tar -tzf jenkins_home_backup.tar.gz | sort | head -20
# restore into a new folder and compare
cd /tmp/p14-8 && mkdir restored && tar -xzf jenkins_home_backup.tar.gz -C restored && diff -r home restored && echo "restored folder is identical"
# clean up
rm -rf /tmp/p14-8; echo cleaned
: <<'NOTES'
everything jenkins keeps is in one folder, JENKINS_HOME, so the backup is a copy of that folder
jobs/NAME holds the definition, builds/N the log and results of build N, plugins holds the plugins
the encrypted credentials need the key kept in the same folder, so the whole folder travels together
this is a stand-in folder with made-up files, not a real jenkins home

try_it_out 1: make the stand-in home
    command:
        rm -rf /tmp/p14-8 && mkdir -p /tmp/p14-8/home/jobs/accounts-api-pipeline/builds/1 /tmp/p14-8/home/plugins /tmp/p14-8/home/secrets && cd /tmp/p14-8/home
        echo "<flow-definition/>" > jobs/accounts-api-pipeline/config.xml
        echo 2 > jobs/accounts-api-pipeline/nextBuildNumber
        echo "Finished: SUCCESS" > jobs/accounts-api-pipeline/builds/1/log
        echo "made-up key" > secrets/master.key
        find . -type f | sort
    output:
        ./jobs/accounts-api-pipeline/builds/1/log
        ./jobs/accounts-api-pipeline/config.xml
        ./jobs/accounts-api-pipeline/nextBuildNumber
        ./secrets/master.key

try_it_out 2: back it up
    command:
        cd /tmp/p14-8 && tar -czf jenkins_home_backup.tar.gz -C home . && tar -tzf jenkins_home_backup.tar.gz | sort | head -20
    output:
        ./
        ./jobs/
        ./jobs/accounts-api-pipeline/
        ./jobs/accounts-api-pipeline/builds/
        ./jobs/accounts-api-pipeline/builds/1/
        ./jobs/accounts-api-pipeline/builds/1/log
        ./jobs/accounts-api-pipeline/config.xml
        ./jobs/accounts-api-pipeline/nextBuildNumber
        ./plugins/
        ./secrets/
        ./secrets/master.key

try_it_out 3: restore into a new folder and compare
    command:
        cd /tmp/p14-8 && mkdir restored && tar -xzf jenkins_home_backup.tar.gz -C restored && diff -r home restored && echo "restored folder is identical"
    output:
        restored folder is identical

try_it_out 4: clean up
    command:
        rm -rf /tmp/p14-8; echo cleaned
    output:
        cleaned
NOTES
