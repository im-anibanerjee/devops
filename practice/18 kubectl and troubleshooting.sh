# 18 kubectl and troubleshooting: solved practice questions
# every question is small and runs on its own, with a shell, python 3 and docker
# run the whole file with: bash "18 kubectl and troubleshooting.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# run it from the devops folder of the repo: the variable T below points at kubernetes/troubleshooting
# python tools: python3 -m venv v && v/bin/pip install kubernetes kubernetes-validate pyyaml, then activate it (the commands below use python3 and kubernetes-validate by name)
# the base image here is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written and your own accounts-api:1.0 image, the commands are the same
# there is no kubernetes cluster on the machine used to write this doc: every command that needs one (kubectl get, describe, logs) is printed as a labelled sample, never as a result
# the samples start with: output (sample from <source>, not run here)
# manifests are checked offline with kubernetes-validate (pip install kubernetes-validate pyyaml)
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# the made-up registry, the made-up kubeconfig and every name here are examples, none is a real credential
# the outputs were printed when each question was run for real, times will differ on your machine
T=$PWD/kubernetes/troubleshooting

#1. check that a broken manifest is valid yaml for kubernetes, and see the one line that makes it broken.
# validate the broken and the fixed readiness manifests
cd $T && for f in 04-readiness/broken 04-readiness/fixed; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | sed "s/ against version 1.34//"; done
# the one line that differs
cd $T/04-readiness && diff broken.yaml fixed.yaml
# what describe prints for a healthy pod, events are the story of the pod
kubectl describe pod nginx-deployment-67d4bdd6f5-w6kd7
: <<'NOTES'
kubernetes-validate checks the shape of an object against the real api schema, strict mode rejects unknown fields
the broken files pass: a validator cannot know that a tag does not exist or that a path returns 404
diff shows that the broken and the fixed file differ by one line
on a cluster the same two checks are kubectl apply --dry-run=server and kubectl diff -f file
the last step is a labelled sample of what a cluster prints in describe, read it from the top as a story

try_it_out 1: validate the broken and the fixed readiness manifests
    command:
        cd $T && for f in 04-readiness/broken 04-readiness/fixed; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | sed "s/ against version 1.34//"; done
    output:
        INFO 04-readiness/broken.yaml passed for resource deployment/accounts-api
        INFO 04-readiness/fixed.yaml passed for resource deployment/accounts-api

try_it_out 2: the one line that differs
    command:
        cd $T/04-readiness && diff broken.yaml fixed.yaml
    output:
        26c26
        <               path: /health  # this app has no /health route
        ---
        >               path: /docs

try_it_out 3: what describe prints for a healthy pod, events are the story of the pod
    command:
        kubectl describe pod nginx-deployment-67d4bdd6f5-w6kd7
    output (sample from https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/, not run here):
        Events:
          Type    Reason     Age   From               Message
          ----    ------     ----  ----               -------
          Normal  Scheduled  34s   default-scheduler  Successfully assigned default/nginx-deployment-67d4bdd6f5-w6kd7 to kube-worker-1
          Normal  Pulling    31s   kubelet            Pulling image "nginx"
          Normal  Pulled     30s   kubelet            Successfully pulled image "nginx" in 1.146417389s
          Normal  Created    30s   kubelet            Created container nginx
          Normal  Started    30s   kubelet            Started container nginx
NOTES

#2. see the two messages docker prints for a missing tag and for a registry that needs a login, which are the two causes behind imagepullbackoff.
# make a certificate and start the stub on port 21201 (use any free port on your machine)
rm -rf /tmp/d12p-2 && mkdir -p /tmp/d12p-2 && cd /tmp/d12p-2 && openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 2 -subj /CN=localhost 2>/dev/null; (python3 $T/tools/stub_registry.py 21201 cert.pem key.pem > reg.log 2>&1 & echo $! > reg.pid); sleep 1; echo started
# a tag that does not exist
docker run --rm 127.0.0.1:21201/demo/accounts-api:1.0.1 true 2>&1 | grep -E "not found|pull access denied"
# a repository that needs credentials
docker run --rm 127.0.0.1:21201/private/accounts-api:1.0 true 2>&1 | grep -E "not found|pull access denied"
# stop the stub and clean up
kill $(cat /tmp/d12p-2/reg.pid); rm -rf /tmp/d12p-2; echo cleaned
: <<'NOTES'
a tiny stand-in registry answers 404 for one repository and 401 for another, it is not a registry and stores nothing
docker accepts a registry on 127.0.0.1 with a self-signed certificate, so the real docker client talks to it
the 404 ends in not found, the same ending as the kubelet event for a missing tag
the 401 says pull access denied and may require authorization, the same ending as a missing pull secret
the stub is started in the background and stopped by its process id at the end

try_it_out 1: make a certificate and start the stub on port 21201 (use any free port on your machine)
    command:
        rm -rf /tmp/d12p-2 && mkdir -p /tmp/d12p-2 && cd /tmp/d12p-2 && openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 2 -subj /CN=localhost 2>/dev/null; (python3 $T/tools/stub_registry.py 21201 cert.pem key.pem > reg.log 2>&1 & echo $! > reg.pid); sleep 1; echo started
    output:
        started

try_it_out 2: a tag that does not exist
    command:
        docker run --rm 127.0.0.1:21201/demo/accounts-api:1.0.1 true 2>&1 | grep -E "not found|pull access denied"
    output:
        docker: Error response from daemon: failed to resolve reference "127.0.0.1:21201/demo/accounts-api:1.0.1": 127.0.0.1:21201/demo/accounts-api:1.0.1: not found

try_it_out 3: a repository that needs credentials
    command:
        docker run --rm 127.0.0.1:21201/private/accounts-api:1.0 true 2>&1 | grep -E "not found|pull access denied"
    output:
        docker: Error response from daemon: failed to resolve reference "127.0.0.1:21201/private/accounts-api:1.0": pull access denied, repository does not exist or may require authorization: authorization failed: no basic auth credentials

try_it_out 4: stop the stub and clean up
    command:
        kill $(cat /tmp/d12p-2/reg.pid); rm -rf /tmp/d12p-2; echo cleaned
    output:
        cleaned
NOTES

#3. make a container crash, read its last words and its exit code, and measure the growing wait between restarts.
# a typo in the start command, accounts-api:1.0 is your own image of doc 02
docker run --name d12p-crash accounts-api:1.0 python3 -m uvicorn app.mian:app --host 0.0.0.0 --port 8000; echo "exit code: $?"; docker rm d12p-crash >/dev/null
# a container that always fails, restarted by docker
docker run -d --name d12p-loop --restart on-failure:6 pybase:2 sh -c "echo fatal: cannot load app.mian; exit 1" >/dev/null; sleep 14; docker inspect -f "status={{.State.Status}} restarts={{.RestartCount}} lastexit={{.State.ExitCode}}" d12p-loop
# the gaps between starts
docker events --since 2m --until 0s --filter container=d12p-loop --format "{{.TimeNano}} {{.Action}}" | awk '$2=="start"{ if (p) printf "gap %.2f s\n", ($1-p)/1e9; p=$1}'
# one line per life in the log
docker logs d12p-loop 2>&1 | sort | uniq -c
# clean up
docker rm -f d12p-loop >/dev/null; echo cleaned
: <<'NOTES'
a typo in the module name makes uvicorn print an error and exit with code 3
docker logs is what kubectl logs --previous would show for the dead container
with --restart on-failure docker restarts the container and the gaps between starts grow
the time of each start comes from the engine event log, gaps include the time the container needs to start
kubernetes waits 10 s, 20 s, 40 s and so on up to 300 s, docker waits fractions of a second, same idea

try_it_out 1: a typo in the start command, accounts-api:1.0 is your own image of doc 02
    command:
        docker run --name d12p-crash accounts-api:1.0 python3 -m uvicorn app.mian:app --host 0.0.0.0 --port 8000; echo "exit code: $?"; docker rm d12p-crash >/dev/null
    output:
        exit code: 3
        ERROR:    Error loading ASGI app. Could not import module "app.mian".

try_it_out 2: a container that always fails, restarted by docker
    command:
        docker run -d --name d12p-loop --restart on-failure:6 pybase:2 sh -c "echo fatal: cannot load app.mian; exit 1" >/dev/null; sleep 14; docker inspect -f "status={{.State.Status}} restarts={{.RestartCount}} lastexit={{.State.ExitCode}}" d12p-loop
    output:
        status=exited restarts=6 lastexit=1

try_it_out 3: the gaps between starts
    command:
        docker events --since 2m --until 0s --filter container=d12p-loop --format "{{.TimeNano}} {{.Action}}" | awk '$2=="start"{ if (p) printf "gap %.2f s\n", ($1-p)/1e9; p=$1}'
    output:
        gap 0.25 s
        gap 0.32 s
        gap 0.53 s
        gap 0.93 s
        gap 1.73 s
        gap 3.36 s

try_it_out 4: one line per life in the log
    command:
        docker logs d12p-loop 2>&1 | sort | uniq -c
    output:
              7 fatal: cannot load app.mian

try_it_out 5: clean up
    command:
        docker rm -f d12p-loop >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#4. do the scheduler arithmetic for a pod that asks for too much, and see that docker refuses the same ask at once.
# the broken and the fixed request
cd $T && python3 tools/schedule_fit.py 03-pending/broken-cpu.yaml | tail -1; python3 tools/schedule_fit.py 03-pending/fixed-cpu.yaml | tail -1
# a claim for a storage class that does not exist
cd $T && python3 tools/schedule_fit.py 03-pending/broken-pvc.yaml | tail -2
# docker and too many cpus
nproc; docker run --rm --cpus 64 pybase:2 true 2>&1 | head -1
: <<'NOTES'
the scheduler adds up requests, limits and real use do not count
schedule_fit.py is a teaching simulation, not the kubernetes scheduler, it uses a made-up cluster of three nodes
64 cores in quotes is 64000m, a typo of 64m would fit
docker refuses more cpus than the machine has, kubernetes keeps the pod pending in case a bigger node appears
on a cluster the real text is in kubectl describe pod, under events, reason FailedScheduling

try_it_out 1: the broken and the fixed request
    command:
        cd $T && python3 tools/schedule_fit.py 03-pending/broken-cpu.yaml | tail -1; python3 tools/schedule_fit.py 03-pending/fixed-cpu.yaml | tail -1
    output:
        result: Pending. 0/3 nodes are available: 3 Insufficient cpu.
        result: can be placed on worker-1, worker-2, worker-3

try_it_out 2: a claim for a storage class that does not exist
    command:
        cd $T && python3 tools/schedule_fit.py 03-pending/broken-pvc.yaml | tail -2
    output:
        result: Pending. 0/3 nodes are available: pod has unbound immediate PersistentVolumeClaims.
        PVC accounts-audit: storage class 'fast-ssd' not found (existing: standard), Pending

try_it_out 3: docker and too many cpus
    command:
        nproc; docker run --rm --cpus 64 pybase:2 true 2>&1 | head -1
    output:
        2
        docker: Error response from daemon: range of CPUs is from 0.01 to 2.00, as there are only 2 CPUs available
NOTES

#5. show that a wrong readiness path gives a 404 from a healthy app, and that docker labels the container unhealthy.
# start the app and call both paths
docker run -d --name d12p-ready -p 127.0.0.1:21202:8000 accounts-api:1.0 >/dev/null; for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:21202/docs && break; sleep 1; done; curl -s -o /dev/null -w "/docs   -> %{http_code}\n" http://127.0.0.1:21202/docs; curl -s -o /dev/null -w "/health -> %{http_code}\n" http://127.0.0.1:21202/health; docker rm -f d12p-ready >/dev/null
# two health checks, the wrong path and the right path
HC='python3 -c "import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000/PATH\", timeout=2)"'; docker run -d --name d12p-bad --health-cmd "${HC/PATH/health}" --health-interval 3s --health-retries 2 --health-timeout 5s accounts-api:1.0 >/dev/null; docker run -d --name d12p-good --health-cmd "${HC/PATH/docs}" --health-interval 3s --health-retries 2 --health-timeout 5s accounts-api:1.0 >/dev/null; for i in $(seq 1 60); do b=$(docker inspect -f "{{.State.Health.Status}}" d12p-bad); g=$(docker inspect -f "{{.State.Health.Status}}" d12p-good); [ "$b" = unhealthy ] && [ "$g" = healthy ] && break; sleep 2; done; docker ps --filter name=^d12p- --format "table {{.Names}}\t{{.Status}}"
# the unhealthy container is still running
docker inspect -f "{{.State.Status}} exit={{.State.ExitCode}}" d12p-bad
# clean up
docker rm -f d12p-bad d12p-good >/dev/null; echo cleaned
: <<'NOTES'
the app has a docs page and no health route, so the path /health answers 404
an http probe counts 200 to 399 as success, so 404 fails
two containers of the same image get a health command, one asks for /health and one for /docs
docker only labels the container, it keeps running, kubernetes would also take the pod out of the service endpoints
the loop waits until both states are final, the machine may be slow

try_it_out 1: start the app and call both paths
    command:
        docker run -d --name d12p-ready -p 127.0.0.1:21202:8000 accounts-api:1.0 >/dev/null; for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:21202/docs && break; sleep 1; done; curl -s -o /dev/null -w "/docs   -> %{http_code}\n" http://127.0.0.1:21202/docs; curl -s -o /dev/null -w "/health -> %{http_code}\n" http://127.0.0.1:21202/health; docker rm -f d12p-ready >/dev/null
    output:
        /docs   -> 200
        /health -> 404

try_it_out 2: two health checks, the wrong path and the right path
    command:
        HC='python3 -c "import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000/PATH\", timeout=2)"'; docker run -d --name d12p-bad --health-cmd "${HC/PATH/health}" --health-interval 3s --health-retries 2 --health-timeout 5s accounts-api:1.0 >/dev/null; docker run -d --name d12p-good --health-cmd "${HC/PATH/docs}" --health-interval 3s --health-retries 2 --health-timeout 5s accounts-api:1.0 >/dev/null; for i in $(seq 1 60); do b=$(docker inspect -f "{{.State.Health.Status}}" d12p-bad); g=$(docker inspect -f "{{.State.Health.Status}}" d12p-good); [ "$b" = unhealthy ] && [ "$g" = healthy ] && break; sleep 2; done; docker ps --filter name=^d12p- --format "table {{.Names}}\t{{.Status}}"
    output:
        NAMES       STATUS
        d12p-good   Up 10 seconds (healthy)
        d12p-bad    Up 10 seconds (unhealthy)

try_it_out 3: the unhealthy container is still running
    command:
        docker inspect -f "{{.State.Status}} exit={{.State.ExitCode}}" d12p-bad
    output:
        running exit=0

try_it_out 4: clean up
    command:
        docker rm -f d12p-bad d12p-good >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#6. get a container killed at its memory limit and read exit code 137 and the oomkilled flag.
# write the program
rm -rf /tmp/d12p-6 && mkdir -p /tmp/d12p-6 && cd /tmp/d12p-6 && printf "import time\nblocks = []\nfor i in range(1, 41):\n    b = bytearray(5 * 1024 * 1024)\n    for j in range(0, len(b), 4096):\n        b[j] = 1\n    blocks.append(b)\n    print(\"holding\", i * 5, \"MiB\", flush=True)\n    time.sleep(0.05)\nprint(\"finished without being killed\")\n" > alloc.py && wc -l alloc.py
# run it with a 64 mib limit
cd /tmp/d12p-6 && docker run --name d12p-oom --memory 64m --memory-swap 64m -v /tmp/d12p-6/alloc.py:/alloc.py:ro pybase:2 python3 /alloc.py | tail -3; echo "exit code: ${PIPESTATUS[0]}"
# what docker recorded
docker inspect -f "OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}" d12p-oom
# the same program with 256 mib
cd /tmp/d12p-6 && docker run --rm --memory 256m --memory-swap 256m -v /tmp/d12p-6/alloc.py:/alloc.py:ro pybase:2 python3 /alloc.py | tail -1
# clean up
docker rm -f d12p-oom >/dev/null; rm -rf /tmp/d12p-6; echo cleaned
: <<'NOTES'
a small python program adds 5 mib every step and prints how much it holds
with a 64 mib limit the log stops with no error, the kernel kills the process
137 is 128 plus 9, the signal number of sigkill
docker inspect says OOMKilled true, kubernetes says the same in the last state of the container
the same program with 256 mib finishes, the limit was the only difference

try_it_out 1: write the program
    command:
        rm -rf /tmp/d12p-6 && mkdir -p /tmp/d12p-6 && cd /tmp/d12p-6 && printf "import time\nblocks = []\nfor i in range(1, 41):\n    b = bytearray(5 * 1024 * 1024)\n    for j in range(0, len(b), 4096):\n        b[j] = 1\n    blocks.append(b)\n    print(\"holding\", i * 5, \"MiB\", flush=True)\n    time.sleep(0.05)\nprint(\"finished without being killed\")\n" > alloc.py && wc -l alloc.py
    output:
        10 alloc.py

try_it_out 2: run it with a 64 mib limit
    command:
        cd /tmp/d12p-6 && docker run --name d12p-oom --memory 64m --memory-swap 64m -v /tmp/d12p-6/alloc.py:/alloc.py:ro pybase:2 python3 /alloc.py | tail -3; echo "exit code: ${PIPESTATUS[0]}"
    output:
        holding 45 MiB
        holding 50 MiB
        holding 55 MiB
        exit code: 137

try_it_out 3: what docker recorded
    command:
        docker inspect -f "OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}" d12p-oom
    output:
        OOMKilled=true ExitCode=137

try_it_out 4: the same program with 256 mib
    command:
        cd /tmp/d12p-6 && docker run --rm --memory 256m --memory-swap 256m -v /tmp/d12p-6/alloc.py:/alloc.py:ro pybase:2 python3 /alloc.py | tail -1
    output:
        finished without being killed

try_it_out 5: clean up
    command:
        docker rm -f d12p-oom >/dev/null; rm -rf /tmp/d12p-6; echo cleaned
    output:
        cleaned
NOTES

#7. find out why a service has no endpoints by comparing its selector with the pod labels.
# the two sides of the broken case
cd $T && python3 tools/jsonpath_mini.py 06-noendpoints/broken.yaml "{.spec.selector}" Service; python3 tools/jsonpath_mini.py 06-noendpoints/broken.yaml "{.spec.template.metadata.labels}" Deployment
# the matching rule on the broken file
cd $T && python3 tools/selector_match.py 06-noendpoints/broken.yaml
# the matching rule on the fixed file
cd $T && python3 tools/selector_match.py 06-noendpoints/fixed.yaml
# the one line that differs
cd $T/06-noendpoints && diff broken.yaml fixed.yaml | grep "^[<>]"
: <<'NOTES'
the service selector and the pod labels are plain key and value pairs
a pod matches only when every key and value of the selector is present and equal
the key app is a different key from app.kubernetes.io/name
selector_match.py is a teaching simulation that reads the real manifests of the case
on a cluster the proof is kubectl get pods -l with the selector, and kubectl get endpoints

try_it_out 1: the two sides of the broken case
    command:
        cd $T && python3 tools/jsonpath_mini.py 06-noendpoints/broken.yaml "{.spec.selector}" Service; python3 tools/jsonpath_mini.py 06-noendpoints/broken.yaml "{.spec.template.metadata.labels}" Deployment
    output:
        {'app': 'accounts-api'}
        {'app.kubernetes.io/name': 'accounts-api'}

try_it_out 2: the matching rule on the broken file
    command:
        cd $T && python3 tools/selector_match.py 06-noendpoints/broken.yaml
    output:
        Pod labels      : {'app.kubernetes.io/name': 'accounts-api'}
        Service selector: {'app': 'accounts-api'}
          selector app=accounts-api: Pod label is <missing> -> NO MATCH
        endpoints of Service accounts-api: <none>

try_it_out 3: the matching rule on the fixed file
    command:
        cd $T && python3 tools/selector_match.py 06-noendpoints/fixed.yaml
    output:
        Pod labels      : {'app.kubernetes.io/name': 'accounts-api'}
        Service selector: {'app.kubernetes.io/name': 'accounts-api'}
          selector app.kubernetes.io/name=accounts-api: Pod label is accounts-api -> match
        endpoints of Service accounts-api: accounts-api-7d9f8c6b5-pod1, accounts-api-7d9f8c6b5-pod2

try_it_out 4: the one line that differs
    command:
        cd $T/06-noendpoints && diff broken.yaml fixed.yaml | grep "^[<>]"
    output:
        <     app: accounts-api  # the Pods carry app.kubernetes.io/name, not app
        >     app.kubernetes.io/name: accounts-api
NOTES

#8. read a kubeconfig, see which context is current, and see how a flag changes the target of one command.
# the contexts and the target of a command
cd $T && python3 tools/kubeconfig_check.py kubeconfig.example.yaml
# the same with another context chosen, like kubectl --context prod
cd $T && python3 tools/kubeconfig_check.py kubeconfig.example.yaml prod | tail -1
# what a cluster prints for the same questions, a labelled sample
kubectl config get-contexts
: <<'NOTES'
a kubeconfig has three lists, clusters, users and namespaces in contexts, and one current-context line
the official python client reads the file with the same rules as kubectl
the star marks the current context, the file decides the default
a flag like --context prod changes the target of one command and not the file
the example file has made-up servers and tokens, never commit a real kubeconfig

try_it_out 1: the contexts and the target of a command
    command:
        cd $T && python3 tools/kubeconfig_check.py kubeconfig.example.yaml
    output:
        * dev    cluster=dev-cluster   user=ani-dev   namespace=accounts-dev
          prod   cluster=prod-cluster  user=ani-prod  namespace=accounts-prod
        a command run with context 'dev' would call https://dev.k8s.example.com:6443

try_it_out 2: the same with another context chosen, like kubectl --context prod
    command:
        cd $T && python3 tools/kubeconfig_check.py kubeconfig.example.yaml prod | tail -1
    output:
        a command run with context 'prod' would call https://prod.k8s.example.com:6443

try_it_out 3: what a cluster prints for the same questions, a labelled sample
    command:
        kubectl config get-contexts
    output (sample from https://kubernetes.io/docs/reference/kubectl/generated/kubectl_config/kubectl_config_get-contexts/ (column layout; the page shows the command, this output is the shape of its table), not run here):
        (sample omitted: the source page shows the command but its output here would be invented, so this step only shows the command)
NOTES
