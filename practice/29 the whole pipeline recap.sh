# 29 the whole pipeline recapped: solved practice questions
# every question is small and runs on its own, with only bash, git, openssl, python3 and sha256sum
# no docker, no jenkins, no kubernetes and no artifactory are needed, and no stand-in base image is used:
# each question rebuilds one idea that crosses the five tools with real shell and python
# the ideas: the image tag of a build, the check of a webhook signature, the walk from a pod image back to a commit,
# the same name in a jenkinsfile and in kubernetes files, exit codes, a retry with and without an idempotency key,
# a deploy history with an undo, and a tag against a digest
# questions 7 and 8 are teaching simulations written for this file, they are not kubectl and not a registry
# run the whole file with: bash "29 the whole pipeline recap.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# the multi-line blocks written as : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# each question builds its own small folder under /tmp, so this file stands alone
# the secrets in this file are made up for the test
# on macos use shasum -a 256 where the file says sha256sum
# the outputs were printed when each question was run for real, commit ids and times will differ on your machine

#1. make the image tag of a build from a real git commit, and show that one commit built twice gives two tags.
# make a repository with two commits
rm -rf /tmp/p19-1 && mkdir -p /tmp/p19-1 && cd /tmp/p19-1 && git init -q . && git config user.email demo@example.com && git config user.name demo && echo "print(1)" > app.py && git add app.py && git commit -q -m "first" && echo "print(2)" > app.py && git commit -q -am "second" && git log --oneline
# write the tag script
cd /tmp/p19-1; cat > make_tag.sh <<'X'
#!/usr/bin/env bash
# usage: make_tag.sh BUILD_NUMBER
echo "$1-$(git rev-parse --short=7 HEAD)"
X
cat make_tag.sh
# the full id and the tag of build 44 and build 45
cd /tmp/p19-1; git rev-parse HEAD; git rev-parse HEAD | tr -d "\n" | wc -c; bash make_tag.sh 44; bash make_tag.sh 45
# clean up
rm -rf /tmp/p19-1; echo cleaned
: <<'NOTES'
the tag is the build number, a dash, and the first seven letters of the commit id
git rev-parse --short=7 HEAD prints the seven letters, the full id has forty
the build number comes from jenkins, here it is passed to the script as an argument
building the same commit as build 44 and as build 45 gives 44-xxxxxxx and 45-xxxxxxx, two different names
commit ids are different on your machine because they depend on the time, the shape of the tag is the same

try_it_out 1: make a repository with two commits
    command:
        rm -rf /tmp/p19-1 && mkdir -p /tmp/p19-1 && cd /tmp/p19-1 && git init -q . && git config user.email demo@example.com && git config user.name demo && echo "print(1)" > app.py && git add app.py && git commit -q -m "first" && echo "print(2)" > app.py && git commit -q -am "second" && git log --oneline
    output:
        cd9c118 second
        bd7c493 first

try_it_out 2: write the tag script
    command:
        cd /tmp/p19-1; cat > make_tag.sh <<'X'
        #!/usr/bin/env bash
        # usage: make_tag.sh BUILD_NUMBER
        echo "$1-$(git rev-parse --short=7 HEAD)"
        X
        cat make_tag.sh
    output:
        #!/usr/bin/env bash
        # usage: make_tag.sh BUILD_NUMBER
        echo "$1-$(git rev-parse --short=7 HEAD)"

try_it_out 3: the full id and the tag of build 44 and build 45
    command:
        cd /tmp/p19-1; git rev-parse HEAD; git rev-parse HEAD | tr -d "\n" | wc -c; bash make_tag.sh 44; bash make_tag.sh 45
    output:
        cd9c118f42785172283f3a310e2b49656903ae30
        40
        44-cd9c118
        45-cd9c118

try_it_out 4: clean up
    command:
        rm -rf /tmp/p19-1; echo cleaned
    output:
        cleaned
NOTES

#2. check the signature of a webhook, and show that a changed body or a wrong secret is refused.
# make a body and sign it with openssl
rm -rf /tmp/p19-2 && mkdir -p /tmp/p19-2 && cd /tmp/p19-2 && printf '{"ref":"refs/heads/main","after":"1dcebe6"}' > body.json && printf "sha256=%s\n" "$(openssl dgst -sha256 -hmac secret123 body.json | sed "s/.* //")" | tee sig.txt
# write the receiver check
cd /tmp/p19-2; cat > verify.py <<'X'
import hmac, hashlib, sys
body = open(sys.argv[1], "rb").read()
secret = sys.argv[2].encode()
sent = open(sys.argv[3]).read().strip()
mine = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
ok = hmac.compare_digest(mine, sent)
print("accepted" if ok else "refused (401)")
sys.exit(0 if ok else 1)
X
python3 verify.py body.json secret123 sig.txt
# change one character of the body, then try a wrong secret
cd /tmp/p19-2; sed "s/1dcebe6/1dcebe7/" body.json > body2.json; python3 verify.py body2.json secret123 sig.txt; python3 verify.py body.json another-test-value sig.txt
# clean up
rm -rf /tmp/p19-2; echo cleaned
: <<'NOTES'
github sends x-hub-signature-256: sha256= followed by the hmac-sha256 of the raw body with the shared secret
openssl makes the same value from the same body and secret, so the receiver can compare
hmac.compare_digest compares in constant time, a plain == could leak how many characters matched
one changed character in the body gives a completely different signature
a wrong secret gives a different signature too, so both cases are answered 401 by the real receiver
the secret here is made up

try_it_out 1: make a body and sign it with openssl
    command:
        rm -rf /tmp/p19-2 && mkdir -p /tmp/p19-2 && cd /tmp/p19-2 && printf '{"ref":"refs/heads/main","after":"1dcebe6"}' > body.json && printf "sha256=%s\n" "$(openssl dgst -sha256 -hmac secret123 body.json | sed "s/.* //")" | tee sig.txt
    output:
        sha256=acdef0e2deeabcfd75fd7376a8e3de250b113881d763f5687f5e5698a82e2e18

try_it_out 2: write the receiver check
    command:
        cd /tmp/p19-2; cat > verify.py <<'X'
        import hmac, hashlib, sys
        body = open(sys.argv[1], "rb").read()
        secret = sys.argv[2].encode()
        sent = open(sys.argv[3]).read().strip()
        mine = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
        ok = hmac.compare_digest(mine, sent)
        print("accepted" if ok else "refused (401)")
        sys.exit(0 if ok else 1)
        X
        python3 verify.py body.json secret123 sig.txt
    output:
        accepted

try_it_out 3: change one character of the body, then try a wrong secret
    command:
        cd /tmp/p19-2; sed "s/1dcebe6/1dcebe7/" body.json > body2.json; python3 verify.py body2.json secret123 sig.txt; python3 verify.py body.json another-test-value sig.txt
    output:
        refused (401)
        refused (401)

try_it_out 4: clean up
    command:
        rm -rf /tmp/p19-2; echo cleaned
    output:
        cleaned
NOTES

#3. walk backwards from the image of a deployment to the commit that made it.
# make a repository and a deployment file whose tag matches its last commit
rm -rf /tmp/p19-3 && mkdir -p /tmp/p19-3 && cd /tmp/p19-3 && git init -q . && git config user.email demo@example.com && git config user.name demo && echo "print(1)" > app.py && git add app.py && git commit -q -m "first" && echo "print(2)  # fix rounding" > app.py && git commit -q -am "fix rounding of the balance" && printf "spec:\n  containers:\n    - name: accounts-api\n      image: artifactory.example.com/docker-virtual/accounts-api:44-$(git rev-parse --short=7 HEAD)\n" > deployment.yaml && cat deployment.yaml
# cut the tag out of the image line
cd /tmp/p19-3; tag=$(sed -n "s/.*accounts-api:\(.*\)$/\1/p" deployment.yaml); echo "tag: $tag"; echo "build number: ${tag%%-*}"; echo "commit: ${tag#*-}"
# ask git what the seven letters are, and what the commit changed
cd /tmp/p19-3; tag=$(sed -n "s/.*accounts-api:\(.*\)$/\1/p" deployment.yaml); sha=${tag#*-}; git cat-file -t "$sha"; git show --stat --format="%h %s" "$sha" | head -4
# clean up
rm -rf /tmp/p19-3; echo cleaned
: <<'NOTES'
the deployment names the image, and the tag is build number, dash, seven letters of the commit
sed cuts the tag out of the image line, the shell cuts the two halves
git cat-file -t asks git what kind of object the seven letters name, a commit means the walk reached the code
git show --stat prints what the commit changed, which is the question asked in an incident
the same walk works in the doc series: pod image, tag, build number, commit

try_it_out 1: make a repository and a deployment file whose tag matches its last commit
    command:
        rm -rf /tmp/p19-3 && mkdir -p /tmp/p19-3 && cd /tmp/p19-3 && git init -q . && git config user.email demo@example.com && git config user.name demo && echo "print(1)" > app.py && git add app.py && git commit -q -m "first" && echo "print(2)  # fix rounding" > app.py && git commit -q -am "fix rounding of the balance" && printf "spec:\n  containers:\n    - name: accounts-api\n      image: artifactory.example.com/docker-virtual/accounts-api:44-$(git rev-parse --short=7 HEAD)\n" > deployment.yaml && cat deployment.yaml
    output:
        spec:
          containers:
            - name: accounts-api
              image: artifactory.example.com/docker-virtual/accounts-api:44-c5845d2

try_it_out 2: cut the tag out of the image line
    command:
        cd /tmp/p19-3; tag=$(sed -n "s/.*accounts-api:\(.*\)$/\1/p" deployment.yaml); echo "tag: $tag"; echo "build number: ${tag%%-*}"; echo "commit: ${tag#*-}"
    output:
        tag: 44-c5845d2
        build number: 44
        commit: c5845d2

try_it_out 3: ask git what the seven letters are, and what the commit changed
    command:
        cd /tmp/p19-3; tag=$(sed -n "s/.*accounts-api:\(.*\)$/\1/p" deployment.yaml); sha=${tag#*-}; git cat-file -t "$sha"; git show --stat --format="%h %s" "$sha" | head -4
    output:
        commit
        c5845d2 fix rounding of the balance

         app.py | 2 +-
         1 file changed, 1 insertion(+), 1 deletion(-)

try_it_out 4: clean up
    command:
        rm -rf /tmp/p19-3; echo cleaned
    output:
        cleaned
NOTES

#4. check that the same names appear in a jenkinsfile line and in the kubernetes files, then break one.
# write three small files
rm -rf /tmp/p19-4 && mkdir -p /tmp/p19-4 && cd /tmp/p19-4 && printf "stage('Deploy to dev') {\n  steps { sh 'kubectl -n accounts-dev set image deployment/accounts-api accounts-api=\$IMAGE' }\n}\n" > Jenkinsfile && printf "apiVersion: apps/v1\nkind: Deployment\nmetadata:\n  name: accounts-api\n  namespace: accounts-dev\nspec:\n  selector:\n    matchLabels:\n      app.kubernetes.io/name: accounts-api\n  template:\n    metadata:\n      labels:\n        app.kubernetes.io/name: accounts-api\n    spec:\n      containers:\n        - name: accounts-api\n          image: example/accounts-api:1.0\n" > deployment.yaml && printf "apiVersion: v1\nkind: Service\nmetadata:\n  name: accounts-api\nspec:\n  selector:\n    app.kubernetes.io/name: accounts-api\n  ports:\n    - port: 80\n      targetPort: 8000\n" > service.yaml && ls && cat Jenkinsfile
# write the checker
cd /tmp/p19-4; cat > names.py <<'X'
import re, sys
j = open("Jenkinsfile").read(); d = open("deployment.yaml").read(); s = open("service.yaml").read()
m = re.search(r"-n (\S+) set image deployment/(\S+) (\S+)=", j)
ns, dep, con = m.groups()
checks = [
  ("namespace in the file", ns, re.search(r"namespace: (\S+)", d).group(1)),
  ("deployment name", dep, re.search(r"kind: Deployment\nmetadata:\n  name: (\S+)", d).group(1)),
  ("container name", con, re.search(r"- name: (\S+)\n\s+image:", d).group(1)),
  ("service selector", re.search(r"selector:\n\s+(\S+: \S+)", s).group(1), re.search(r"labels:\n\s+(\S+: \S+)", d).group(1)),
]
bad = 0
for what, a, b in checks:
    ok = a == b
    bad += not ok
    print(("ok  " if ok else "BAD ") + what + ": " + a + (" == " if ok else " != ") + b)
sys.exit(1 if bad else 0)
X
python3 names.py; echo "exit code: $?"
# rename the container in the jenkinsfile and run it again
cd /tmp/p19-4; sed "s/accounts-api=\$IMAGE/api=\$IMAGE/" Jenkinsfile > Jenkinsfile.new && mv Jenkinsfile.new Jenkinsfile && python3 names.py; echo "exit code: $?"
# clean up
rm -rf /tmp/p19-4; echo cleaned
: <<'NOTES'
the pipeline runs kubectl set image deployment/NAME CONTAINER=IMAGE in a namespace
the deployment file must have the same deployment name, the same container name and the same namespace
the service selector must match the labels of the pod template
a name that drifts between the tools does not fail in the pipeline until the deploy stage runs
the checker uses plain regular expressions, it is a teaching check and not a replacement for kubernetes-validate

try_it_out 1: write three small files
    command:
        rm -rf /tmp/p19-4 && mkdir -p /tmp/p19-4 && cd /tmp/p19-4 && printf "stage('Deploy to dev') {\n  steps { sh 'kubectl -n accounts-dev set image deployment/accounts-api accounts-api=\$IMAGE' }\n}\n" > Jenkinsfile && printf "apiVersion: apps/v1\nkind: Deployment\nmetadata:\n  name: accounts-api\n  namespace: accounts-dev\nspec:\n  selector:\n    matchLabels:\n      app.kubernetes.io/name: accounts-api\n  template:\n    metadata:\n      labels:\n        app.kubernetes.io/name: accounts-api\n    spec:\n      containers:\n        - name: accounts-api\n          image: example/accounts-api:1.0\n" > deployment.yaml && printf "apiVersion: v1\nkind: Service\nmetadata:\n  name: accounts-api\nspec:\n  selector:\n    app.kubernetes.io/name: accounts-api\n  ports:\n    - port: 80\n      targetPort: 8000\n" > service.yaml && ls && cat Jenkinsfile
    output:
        Jenkinsfile
        deployment.yaml
        service.yaml
        stage('Deploy to dev') {
          steps { sh 'kubectl -n accounts-dev set image deployment/accounts-api accounts-api=$IMAGE' }
        }

try_it_out 2: write the checker
    command:
        cd /tmp/p19-4; cat > names.py <<'X'
        import re, sys
        j = open("Jenkinsfile").read(); d = open("deployment.yaml").read(); s = open("service.yaml").read()
        m = re.search(r"-n (\S+) set image deployment/(\S+) (\S+)=", j)
        ns, dep, con = m.groups()
        checks = [
          ("namespace in the file", ns, re.search(r"namespace: (\S+)", d).group(1)),
          ("deployment name", dep, re.search(r"kind: Deployment\nmetadata:\n  name: (\S+)", d).group(1)),
          ("container name", con, re.search(r"- name: (\S+)\n\s+image:", d).group(1)),
          ("service selector", re.search(r"selector:\n\s+(\S+: \S+)", s).group(1), re.search(r"labels:\n\s+(\S+: \S+)", d).group(1)),
        ]
        bad = 0
        for what, a, b in checks:
            ok = a == b
            bad += not ok
            print(("ok  " if ok else "BAD ") + what + ": " + a + (" == " if ok else " != ") + b)
        sys.exit(1 if bad else 0)
        X
        python3 names.py; echo "exit code: $?"
    output:
        ok  namespace in the file: accounts-dev == accounts-dev
        ok  deployment name: accounts-api == accounts-api
        ok  container name: accounts-api == accounts-api
        ok  service selector: app.kubernetes.io/name: accounts-api == app.kubernetes.io/name: accounts-api
        exit code: 0

try_it_out 3: rename the container in the jenkinsfile and run it again
    command:
        cd /tmp/p19-4; sed "s/accounts-api=\$IMAGE/api=\$IMAGE/" Jenkinsfile > Jenkinsfile.new && mv Jenkinsfile.new Jenkinsfile && python3 names.py; echo "exit code: $?"
    output:
        ok  namespace in the file: accounts-dev == accounts-dev
        ok  deployment name: accounts-api == accounts-api
        BAD container name: api != accounts-api
        ok  service selector: app.kubernetes.io/name: accounts-api == app.kubernetes.io/name: accounts-api
        exit code: 1

try_it_out 4: clean up
    command:
        rm -rf /tmp/p19-4; echo cleaned
    output:
        cleaned
NOTES

#5. produce the exit codes 0, 1, 127 and 137 and say what each means in jenkins, docker and kubernetes.
# run four small shells and print each code
for c in "exit 0" "exit 1" "no-such-command-xyz" "kill -9 \$\$"; do sh -c "$c" 2>/dev/null; echo "$c  ->  exit code $?"; done
# do the sum for 137 and 127
echo "128 + 9 = $((128 + 9))  (sigkill is signal 9)"; echo "127 means the shell could not find the command"
# a stage that stops at the first failure
sh -c 'set -e; echo "lint ok"; false; echo "test never runs"'; echo "stage failed with code $?"
: <<'NOTES'
0 is success, anything else is failure, and a jenkins sh step fails the stage on a non-zero code
1 is the general error of a program or a test run
127 is command not found, in jenkins the tool is missing on the agent, in a container the command is wrong
137 is 128 plus 9, the process was killed with sigkill, in docker and kubernetes that is the memory limit or a stop that waited too long
the shell shows the code in $? and a process killed by a signal shows 128 plus the signal number
kill -9 on itself stands in for the kernel killing a process that went over its memory limit
the Killed line with a process number is printed by the outer shell, it is not the program speaking, and the number differs on every run

try_it_out 1: run four small shells and print each code
    command:
        for c in "exit 0" "exit 1" "no-such-command-xyz" "kill -9 \$\$"; do sh -c "$c" 2>/dev/null; echo "$c  ->  exit code $?"; done
    output:
        exit 0  ->  exit code 0
        exit 1  ->  exit code 1
        no-such-command-xyz  ->  exit code 127
        bash: line 1: 32555 Killed                  sh -c "$c" 2> /dev/null
        kill -9 $$  ->  exit code 137

try_it_out 2: do the sum for 137 and 127
    command:
        echo "128 + 9 = $((128 + 9))  (sigkill is signal 9)"; echo "127 means the shell could not find the command"
    output:
        128 + 9 = 137  (sigkill is signal 9)
        127 means the shell could not find the command

try_it_out 3: a stage that stops at the first failure
    command:
        sh -c 'set -e; echo "lint ok"; false; echo "test never runs"'; echo "stage failed with code $?"
    output:
        lint ok
        stage failed with code 1
NOTES

#6. charge a customer through a call that loses its answer, with a retry, with and without an idempotency key.
# write the simulation
rm -rf /tmp/p19-6 && mkdir -p /tmp/p19-6 && cd /tmp/p19-6 && cat > charge.py <<'X'
# teaching simulation, not the doc 08 services
class Timeout(Exception): pass
ledger, seen = [], {}
def charge(amount, key=None):
    if key is not None and key in seen:
        return seen[key]
    ledger.append(amount)
    result = {"charged": amount, "count": len(ledger)}
    if key is not None:
        seen[key] = result
    raise Timeout("answer lost on the way back")
def client(amount, key=None, attempts=3):
    for i in range(attempts):
        try:
            return charge(amount, key)
        except Timeout:
            pass
    return None
client(2500)
print("no key  : total charges =", len(ledger), ledger)
ledger.clear()
client(2500, key="order-1001")
print("with key: total charges =", len(ledger), ledger)
X
python3 charge.py
# clean up
rm -rf /tmp/p19-6; echo cleaned
: <<'NOTES'
the call does the work and then the answer is lost, so the caller sees a timeout and retries
without a key every retry charges again, three attempts give three charges
with a key the receiver stores the first result and returns it on a repeat, so there is one charge
this is a tiny simulation, the real services of the microservices docs do the same with a stored key
a timeout does not tell the caller whether the work was done, which is why the key is needed

try_it_out 1: write the simulation
    command:
        rm -rf /tmp/p19-6 && mkdir -p /tmp/p19-6 && cd /tmp/p19-6 && cat > charge.py <<'X'
        # teaching simulation, not the doc 08 services
        class Timeout(Exception): pass
        ledger, seen = [], {}
        def charge(amount, key=None):
            if key is not None and key in seen:
                return seen[key]
            ledger.append(amount)
            result = {"charged": amount, "count": len(ledger)}
            if key is not None:
                seen[key] = result
            raise Timeout("answer lost on the way back")
        def client(amount, key=None, attempts=3):
            for i in range(attempts):
                try:
                    return charge(amount, key)
                except Timeout:
                    pass
            return None
        client(2500)
        print("no key  : total charges =", len(ledger), ledger)
        ledger.clear()
        client(2500, key="order-1001")
        print("with key: total charges =", len(ledger), ledger)
        X
        python3 charge.py
    output:
        no key  : total charges = 3 [2500, 2500, 2500]
        with key: total charges = 1 [2500]

try_it_out 2: clean up
    command:
        rm -rf /tmp/p19-6; echo cleaned
    output:
        cleaned
NOTES

#7. keep a deploy history and undo the last deploy when the rollout fails (a simulation of the idea, not kubectl).
# write the simulation
rm -rf /tmp/p19-7 && mkdir -p /tmp/p19-7 && cd /tmp/p19-7 && cat > deploy.sh <<'X'
#!/usr/bin/env bash
# teaching simulation of set image, rollout status and rollout undo, not kubectl
H=history.txt
now() { tail -1 "$H"; }
set_image() { echo "$1" >> "$H"; echo "image updated to $1"; }
rollout_status() { [ "$HEALTHY" = yes ]; }
undo() { sed '$d' "$H" > "$H.tmp" && mv "$H.tmp" "$H"; echo "rolled back, now running $(now)"; }
echo "artifactory.example.com/docker-virtual/accounts-api:43-aaaaaaa" > "$H"
set_image "artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6"
if rollout_status; then echo "rollout done"; else echo "rollout failed"; undo; exit 1; fi
X
HEALTHY=yes bash deploy.sh; echo "exit code: $?"; echo "--- history:"; cat history.txt
# the same, with pods that never become ready
cd /tmp/p19-7; HEALTHY=no bash deploy.sh; echo "exit code: $?"; echo "--- history:"; cat history.txt
# clean up
rm -rf /tmp/p19-7; echo cleaned
: <<'NOTES'
each deploy appends the image to a history file, the last line is what runs now
undo removes the last line, so the line before it runs again
a rollout that fails the status check triggers the undo and the stage still fails so people are told
this is a teaching simulation of set image, rollout status and rollout undo, it is not kubectl
the real commands are in the deploy script of the pipeline doc, shown there with a stub kubectl

try_it_out 1: write the simulation
    command:
        rm -rf /tmp/p19-7 && mkdir -p /tmp/p19-7 && cd /tmp/p19-7 && cat > deploy.sh <<'X'
        #!/usr/bin/env bash
        # teaching simulation of set image, rollout status and rollout undo, not kubectl
        H=history.txt
        now() { tail -1 "$H"; }
        set_image() { echo "$1" >> "$H"; echo "image updated to $1"; }
        rollout_status() { [ "$HEALTHY" = yes ]; }
        undo() { sed '$d' "$H" > "$H.tmp" && mv "$H.tmp" "$H"; echo "rolled back, now running $(now)"; }
        echo "artifactory.example.com/docker-virtual/accounts-api:43-aaaaaaa" > "$H"
        set_image "artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6"
        if rollout_status; then echo "rollout done"; else echo "rollout failed"; undo; exit 1; fi
        X
        HEALTHY=yes bash deploy.sh; echo "exit code: $?"; echo "--- history:"; cat history.txt
    output:
        image updated to artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
        rollout done
        exit code: 0
        --- history:
        artifactory.example.com/docker-virtual/accounts-api:43-aaaaaaa
        artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6

try_it_out 2: the same, with pods that never become ready
    command:
        cd /tmp/p19-7; HEALTHY=no bash deploy.sh; echo "exit code: $?"; echo "--- history:"; cat history.txt
    output:
        image updated to artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
        rollout failed
        rolled back, now running artifactory.example.com/docker-virtual/accounts-api:43-aaaaaaa
        exit code: 1
        --- history:
        artifactory.example.com/docker-virtual/accounts-api:43-aaaaaaa

try_it_out 3: clean up
    command:
        rm -rf /tmp/p19-7; echo cleaned
    output:
        cleaned
NOTES

#8. show that a tag is a movable label and a digest is the fingerprint of the content.
# make two releases and a tag that points at the first
rm -rf /tmp/p19-8 && mkdir -p /tmp/p19-8 && cd /tmp/p19-8 && echo "release one" > image-44.txt && echo "release two" > image-45.txt && ln -s image-44.txt latest && sha256sum image-44.txt image-45.txt && echo "latest -> $(readlink latest), content: $(cat latest)"
# move the tag
cd /tmp/p19-8; ln -sfn image-45.txt latest && echo "latest -> $(readlink latest), content: $(cat latest)" && sha256sum image-44.txt
# promote by copying, then rebuild
cd /tmp/p19-8; mkdir -p release && cp image-44.txt release/ && sha256sum image-44.txt release/image-44.txt && echo "release one, rebuilt" > rebuilt-44.txt && sha256sum rebuilt-44.txt
# clean up
rm -rf /tmp/p19-8; echo cleaned
: <<'NOTES'
a symlink stands in for a tag, it points at one file and can be moved to another
sha256sum stands in for the digest, it depends only on the bytes
after the move the name latest shows other bytes, the fingerprint of the first file did not change
a promotion keeps the same bytes, so the fingerprint before and after is the same
a rebuild gives new bytes, so the fingerprint changes even if the name is the same

try_it_out 1: make two releases and a tag that points at the first
    command:
        rm -rf /tmp/p19-8 && mkdir -p /tmp/p19-8 && cd /tmp/p19-8 && echo "release one" > image-44.txt && echo "release two" > image-45.txt && ln -s image-44.txt latest && sha256sum image-44.txt image-45.txt && echo "latest -> $(readlink latest), content: $(cat latest)"
    output:
        341210484fa4e3015d3123407ad94a84c1eb778102160cf76d2cf0c70e135571  image-44.txt
        3ef6b3f27f6fab4188bd75144639cc4783985359e32a8b9101dbb23ba8acd49f  image-45.txt
        latest -> image-44.txt, content: release one

try_it_out 2: move the tag
    command:
        cd /tmp/p19-8; ln -sfn image-45.txt latest && echo "latest -> $(readlink latest), content: $(cat latest)" && sha256sum image-44.txt
    output:
        latest -> image-45.txt, content: release two
        341210484fa4e3015d3123407ad94a84c1eb778102160cf76d2cf0c70e135571  image-44.txt

try_it_out 3: promote by copying, then rebuild
    command:
        cd /tmp/p19-8; mkdir -p release && cp image-44.txt release/ && sha256sum image-44.txt release/image-44.txt && echo "release one, rebuilt" > rebuilt-44.txt && sha256sum rebuilt-44.txt
    output:
        341210484fa4e3015d3123407ad94a84c1eb778102160cf76d2cf0c70e135571  image-44.txt
        341210484fa4e3015d3123407ad94a84c1eb778102160cf76d2cf0c70e135571  release/image-44.txt
        b32d180c69da3de7226a7dd913eec363111b0df1fee3a504bc992f70316fd0b8  rebuilt-44.txt

try_it_out 4: clean up
    command:
        rm -rf /tmp/p19-8; echo cleaned
    output:
        cleaned
NOTES
