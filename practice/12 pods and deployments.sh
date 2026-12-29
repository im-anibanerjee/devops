# 12 pods and deployments: solved practice questions
# every question is small and runs on its own, with a shell, python 3 and (questions 1, 5, 6) docker
# run the whole file with: bash "12 pods and deployments.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# run it from the devops folder of the repo: the variable T below points at kubernetes/basics
# python tools: python3 -m venv v && v/bin/pip install kubernetes kubernetes-validate pyyaml, then activate it (the commands below use python3 and kubernetes-validate by name)
# the base image in the docker questions is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same
# there is no kubernetes cluster and no kubectl on the machine used to write this doc: every command that needs a cluster is printed as a labelled sample, never as a result
# the samples start with: output (sample from <source>, not run here)
# several scripts are teaching simulations (rollout_sim.py, probe_timeline.py, rs_sim.py, template_change_sim.py): their output says so on the first line, it is not kubernetes output
# the docker questions imitate an idea with plain docker: they are not pods
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# the outputs were printed when each question was run for real, times and numbers will differ a little on your machine
T=kubernetes/basics

#1. imitate a pod with docker: two containers that share localhost, and show it.
# start the holder and the web server that joins it
docker run -d --name d09-flat pybase:2 python3 -c "import time; time.sleep(600)" >/dev/null; docker run -d --name d09-app --network container:d09-flat pybase:2 python3 -m http.server 8000 >/dev/null; sleep 2; docker ps --filter name=^d09- --format "table {{.Names}}\t{{.Ports}}"
# call it from a third container on localhost
docker run --rm --network container:d09-flat pybase:2 python3 -c "import urllib.request; print('sidecar got HTTP', urllib.request.urlopen('http://127.0.0.1:8000/', timeout=3).status, 'from 127.0.0.1:8000')"
# the same host name in both
docker exec d09-flat hostname; docker exec d09-app hostname
# clean up
docker rm -f d09-app d09-flat >/dev/null; docker ps -a --filter name=^d09- --format "{{.Names}}" | wc -l
: <<'NOTES'
a pod is one network address shared by its containers, docker can imitate it with --network container:NAME
the first container only holds the network, like the helper a real pod has
the second container runs a web server on port 8000 and publishes nothing
a third container with no port of its own reaches it on 127.0.0.1, which is what a sidecar does
all three print the same host name because they share one network namespace
this is an imitation: a real pod is managed as one unit, here the joined container survives the holder

try_it_out 1: start the holder and the web server that joins it
    command:
        docker run -d --name d09-flat pybase:2 python3 -c "import time; time.sleep(600)" >/dev/null; docker run -d --name d09-app --network container:d09-flat pybase:2 python3 -m http.server 8000 >/dev/null; sleep 2; docker ps --filter name=^d09- --format "table {{.Names}}\t{{.Ports}}"
    output:
        NAMES      PORTS
        d09-app    
        d09-flat   

try_it_out 2: call it from a third container on localhost
    command:
        docker run --rm --network container:d09-flat pybase:2 python3 -c "import urllib.request; print('sidecar got HTTP', urllib.request.urlopen('http://127.0.0.1:8000/', timeout=3).status, 'from 127.0.0.1:8000')"
    output:
        sidecar got HTTP 200 from 127.0.0.1:8000

try_it_out 3: the same host name in both
    command:
        docker exec d09-flat hostname; docker exec d09-app hostname
    output:
        d5b0726b0cb5
        d5b0726b0cb5

try_it_out 4: clean up
    command:
        docker rm -f d09-app d09-flat >/dev/null; docker ps -a --filter name=^d09- --format "{{.Names}}" | wc -l
    output:
        0
NOTES

#2. work out a rolling update by hand and by program: replicas 10 with the default 25 percent, and replicas 2 with 1 and 0.
# the hand arithmetic
python3 -c "import math; r=10; print('surge', math.ceil(r*0.25), 'unavailable', math.floor(r*0.25), 'max total', r+math.ceil(r*0.25), 'min ready', r-math.floor(r*0.25))"
# play the rounds for two cases
cd $T && python3 rollout_sim.py | sed -n "1,9p;/replicas=10/,/lowest/p"
# the case that cannot move
cd $T && python3 check_deployment.py bad-both-zero.yaml
: <<'NOTES'
maxSurge rounds up, maxUnavailable rounds down: 25 percent of 10 is 2.5, so 3 extra and 2 missing
total pods are never more than replicas plus maxSurge, ready pods never fewer than replicas minus maxUnavailable
the python line does the hand arithmetic, the program plays the rounds
the program is a teaching simulation, the real controller works on events and not in rounds
both zero is refused, a rollout could never take a first step

try_it_out 1: the hand arithmetic
    command:
        python3 -c "import math; r=10; print('surge', math.ceil(r*0.25), 'unavailable', math.floor(r*0.25), 'max total', r+math.ceil(r*0.25), 'min ready', r-math.floor(r*0.25))"
    output:
        surge 3 unavailable 2 max total 13 min ready 8

try_it_out 2: play the rounds for two cases
    command:
        cd $T && python3 rollout_sim.py | sed -n "1,9p;/replicas=10/,/lowest/p"
    output:
        TEACHING SIMULATION (python, not a cluster, not kubernetes output)

        replicas=2 maxSurge=1 -> 1 extra pod(s) allowed; maxUnavailable=0 -> 0 pod(s) may be missing
          so: at most 3 pods in total, at least 2 ready at every moment
          round  old  new  (of which ready)  total  ready   what happened
          1        2    1                 0      3      2   create 1 new, remove 0 old
          2        1    1                 1      2      2   create 0 new, remove 1 old
          3        1    2                 1      3      2   create 1 new, remove 0 old
          4        0    2                 2      2      2   create 0 new, remove 1 old
        replicas=10 maxSurge=25% -> 3 extra pod(s) allowed; maxUnavailable=25% -> 2 pod(s) may be missing
          so: at most 13 pods in total, at least 8 ready at every moment
          round  old  new  (of which ready)  total  ready   what happened
          1        8    3                 0     11      8   create 3 new, remove 2 old
          2        5    5                 3     10      8   create 2 new, remove 3 old
          3        3    8                 5     11      8   create 3 new, remove 2 old
          4        0   10                 8     10      8   create 2 new, remove 3 old
          5        0   10                10     10     10   all new and ready, done
          lowest number of ready pods during the rollout: 8; highest total: 11

try_it_out 3: the case that cannot move
    command:
        cd $T && python3 check_deployment.py bad-both-zero.yaml
    output:
        bad-both-zero.yaml: PROBLEM
            - maxSurge and maxUnavailable are both 0: the rollout could never move
NOTES

#3. see what a replicaset counts, and which edits to a deployment start a rollout.
# the counting rule
cd $T && python3 rs_sim.py | grep -E "^[A-D]\.|->  (create|delete|do nothing)"
# which edits roll out
cd $T && python3 template_change_sim.py
: <<'NOTES'
a replicaset counts the pods that match its selector and have no other owner, then creates or deletes the difference
a bare pod with the same label is counted, a pod with a label typo is invisible
only a change in spec.template creates a new replicaset: image, limits, probes and pod labels do, replicas and strategy do not
both programs are teaching simulations, labelled on their first line

try_it_out 1: the counting rule
    command:
        cd $T && python3 rs_sim.py | grep -E "^[A-D]\.|->  (create|delete|do nothing)"
    output:
        A. one of three Pods was deleted
          matching and not owned by someone else: 2  ->  create 1 Pod(s)
        B. all three are there
          matching and not owned by someone else: 3  ->  do nothing
        C. somebody starts a bare Pod with the same label (nobody owns it): the ReplicaSet counts it
          matching and not owned by someone else: 4  ->  delete 1 Pod(s)
        D. a Pod with a similar but different label value is not counted
          matching and not owned by someone else: 2  ->  create 1 Pod(s)

try_it_out 2: which edits roll out
    command:
        cd $T && python3 template_change_sim.py
    output:
        TEACHING SIMULATION (python, not a cluster, not kubernetes output)

        kubectl scale: spec.replicas 2 -> 5                            -> same ReplicaSet, no rollout
        spec.strategy: maxSurge 1 -> 2                                 -> same ReplicaSet, no rollout
        spec.revisionHistoryLimit 5 -> 10                              -> same ReplicaSet, no rollout
        a label on the Deployment itself (metadata.labels)             -> same ReplicaSet, no rollout
        new image: accounts-api:1.0 -> accounts-api:1.1                -> NEW ReplicaSet (rollout)
        memory limit 256Mi -> 512Mi                                    -> NEW ReplicaSet (rollout)
        readiness probe period 5 -> 10                                 -> NEW ReplicaSet (rollout)
        a label in the Pod template (spec.template.metadata.labels)    -> NEW ReplicaSet (rollout)
NOTES

#4. probe a web server the way a probe does: success, a wrong path, a refused connection and a timeout, then read the probe timeline.
# start a normal server and probe it
cd /tmp && (python3 -m http.server 20905 --bind 127.0.0.1 >/dev/null 2>&1 & echo $! > /tmp/d09-srv.pid); sleep 1; cd - >/dev/null; python3 $T/probe_http.py http://127.0.0.1:20905/; python3 $T/probe_http.py http://127.0.0.1:20905/health; python3 $T/probe_http.py http://127.0.0.1:20999/; kill $(cat /tmp/d09-srv.pid); rm /tmp/d09-srv.pid
# a slow server: the same app, two timeouts
python3 $T/slow_server.py & sp=$!; sleep 1; python3 $T/probe_http.py http://127.0.0.1:20902/ 1; python3 $T/probe_http.py http://127.0.0.1:20902/ 5; kill $sp
# the timeline of scenarios d and g
cd $T && python3 probe_timeline.py | awk "/^--- D/{p=1} /^--- E/{p=0} /^--- G/{p=1} p"
: <<'NOTES'
a probe is one request with a timeout: 200 to 399 is success, anything else is failure
a wrong path is a failure forever on a healthy app, a short timeout fails a slow but healthy app
the probe timeline program plays the failure counting: three failures in a row trigger the action
scenario d is a liveness probe that kills an app during its own start, scenario g is the accounts api with all three probes
the timeline is a teaching simulation, not kubernetes output

try_it_out 1: start a normal server and probe it
    command:
        cd /tmp && (python3 -m http.server 20905 --bind 127.0.0.1 >/dev/null 2>&1 & echo $! > /tmp/d09-srv.pid); sleep 1; cd - >/dev/null; python3 $T/probe_http.py http://127.0.0.1:20905/; python3 $T/probe_http.py http://127.0.0.1:20905/health; python3 $T/probe_http.py http://127.0.0.1:20999/; kill $(cat /tmp/d09-srv.pid); rm /tmp/d09-srv.pid
    output:
        probe http://127.0.0.1:20905/: SUCCESS (HTTP 200) after 0.0s
        probe http://127.0.0.1:20905/health: FAILURE (HTTP 404) after 0.0s
        probe http://127.0.0.1:20999/: FAILURE (connection error: [Errno 111] Connection refused) after 0.0s

try_it_out 2: a slow server: the same app, two timeouts
    command:
        python3 $T/slow_server.py & sp=$!; sleep 1; python3 $T/probe_http.py http://127.0.0.1:20902/ 1; python3 $T/probe_http.py http://127.0.0.1:20902/ 5; kill $sp
    output:
        probe http://127.0.0.1:20902/: FAILURE (timeout: timed out) after 1.0s
        probe http://127.0.0.1:20902/: SUCCESS (HTTP 200) after 3.0s

try_it_out 3: the timeline of scenarios d and g
    command:
        cd $T && python3 probe_timeline.py | awk "/^--- D/{p=1} /^--- E/{p=0} /^--- G/{p=1} p"
    output:
        --- D. a too eager liveness probe (period 2, threshold 3, no startup probe), the app needs 6 seconds to start
            app answers from t=6s
            t=   0s  liveness probe fails (1 of 3)
            t=   2s  liveness probe fails (2 of 3)
            t=   4s  liveness probe fails (3 of 3)
            t=   4s  liveness threshold reached -> container is KILLED and restarted

        --- G. the three probes of accounts-api-deployment.yaml (startup 2 s x 30, readiness 5 s x 3, liveness 10 s x 3), the app needs 6 s and hangs at t=105
            app answers from t=6s, hangs at t=105s
            t=   0s  startup probe fails (1 of 30)
            t=   2s  startup probe fails (2 of 30)
            t=   4s  startup probe fails (3 of 30)
            t=   6s  startup probe succeeds -> startup done, liveness and readiness may begin
            t=   6s  readiness probe succeeds -> Pod is READY, added to the Service endpoints
            t=   6s  liveness probe succeeds -> (nothing to do)
            t= 106s  readiness probe fails (1 of 3)
            t= 106s  liveness probe fails (1 of 3)
            t= 111s  readiness probe fails (2 of 3)
            t= 116s  readiness probe fails (3 of 3)
            t= 116s  readiness threshold reached -> Pod is NOT READY, removed from the Service endpoints (container keeps running)
            t= 116s  liveness probe fails (2 of 3)
            t= 126s  liveness probe fails (3 of 3)
            t= 126s  liveness threshold reached -> container is KILLED and restarted
NOTES

#5. show that a docker health check only marks a container unhealthy and does not restart it.
# a container whose check always fails
docker run -d --name d09-hc --health-cmd "python3 -c 'import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000/missing\", timeout=2)'" --health-interval 2s --health-retries 3 --health-timeout 3s --health-start-period 0s pybase:2 python3 -m http.server 8000 >/dev/null; sleep 14; docker inspect -f "health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc
# clean up
docker rm -f d09-hc >/dev/null; docker ps -a --filter name=^d09- --format "{{.Names}}" | wc -l
: <<'NOTES'
the check asks a path that does not exist, so every check fails with exit code 1
health becomes unhealthy after the retries, the failing streak keeps counting
running stays true and the restart count stays 0: docker does not act on it
a kubernetes liveness probe would kill and restart the container, a readiness probe would remove it from the service

try_it_out 1: a container whose check always fails
    command:
        docker run -d --name d09-hc --health-cmd "python3 -c 'import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000/missing\", timeout=2)'" --health-interval 2s --health-retries 3 --health-timeout 3s --health-start-period 0s pybase:2 python3 -m http.server 8000 >/dev/null; sleep 14; docker inspect -f "health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc
    output:
        health=unhealthy failingStreak=6 running=true restarts=0

try_it_out 2: clean up
    command:
        docker rm -f d09-hc >/dev/null; docker ps -a --filter name=^d09- --format "{{.Names}}" | wc -l
    output:
        0
NOTES

#6. kill a container with a memory limit and slow one down with a cpu limit, and read the numbers.
# ask for 200 mb under a 50 mb limit
docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print('allocated')"; echo "shell exit code: $?"; docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom; docker rm d09-oom >/dev/null
# the same busy loop with and without a quarter core
W="import time, functools, os; t=time.time(); c=time.process_time(); functools.reduce(lambda a,b: a+b, range(12000000)); print('wall', round(time.time()-t,2), 's, cpu', round(time.process_time()-c,2), 's')"; S="p='/sys/fs/cgroup/cpu/cpu.stat' if os.path.exists('/sys/fs/cgroup/cpu/cpu.stat') else '/sys/fs/cgroup/cpu.stat'; print(open(p).read().strip())"; docker run --rm pybase:2 python3 -c "$W"; docker run --rm --cpus 0.25 pybase:2 python3 -c "$W; $S" | grep -E "wall|nr_periods|nr_throttled|throttled_time"
: <<'NOTES'
a memory limit is a ceiling the kernel enforces by killing: exit code 137 is 128 plus signal 9, OOMKilled is true
a cpu limit is enforced by pausing: the same work takes about four times as long at a quarter of a core
nr_throttled and throttled_time are the kernel counters of that pausing
in kubernetes the same two ceilings are resources.limits.memory and resources.limits.cpu
the cpu counters live in a different file on cgroup v2, the command tries both

try_it_out 1: ask for 200 mb under a 50 mb limit
    command:
        docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print('allocated')"; echo "shell exit code: $?"; docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom; docker rm d09-oom >/dev/null
    output:
        shell exit code: 137
        OOMKilled=true exit=137

try_it_out 2: the same busy loop with and without a quarter core
    command:
        W="import time, functools, os; t=time.time(); c=time.process_time(); functools.reduce(lambda a,b: a+b, range(12000000)); print('wall', round(time.time()-t,2), 's, cpu', round(time.process_time()-c,2), 's')"; S="p='/sys/fs/cgroup/cpu/cpu.stat' if os.path.exists('/sys/fs/cgroup/cpu/cpu.stat') else '/sys/fs/cgroup/cpu.stat'; print(open(p).read().strip())"; docker run --rm pybase:2 python3 -c "$W"; docker run --rm --cpus 0.25 pybase:2 python3 -c "$W; $S" | grep -E "wall|nr_periods|nr_throttled|throttled_time"
    output:
        wall 0.55 s, cpu 0.55 s
        wall 2.49 s, cpu 0.61 s
        nr_periods 28
        nr_throttled 28
        throttled_time 2053520970
NOTES

#7. validate the deployment and the broken files offline, and see which mistakes a schema cannot catch.
# the good deployment against two versions
cd $T && for v in 1.34 1.37; do kubernetes-validate --strict -k $v accounts-api-deployment.yaml 2>&1; done
# three broken files
cd $T && for f in bad-probe-typo bad-both-zero bad-selector-mismatch; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | cut -c1-210; done; kubernetes-validate -k 1.34 bad-probe-typo.yaml 2>&1 | cut -c1-120
# the two rules a schema cannot express
cd $T && python3 check_deployment.py accounts-api-deployment.yaml bad-both-zero.yaml bad-selector-mismatch.yaml
# the file as the official client sees it
cd $T && python3 client_models.py
: <<'NOTES'
kubernetes-validate checks the shape against the real api schema of one version, strict mode rejects unknown fields
a typo in a field name is caught in strict mode and passes without it
a selector that does not match the template and both rollout numbers at zero pass the validator, the api server would refuse them
check_deployment.py is a small reimplementation of those two rules, not kubernetes code
on a cluster the complete check is kubectl apply --dry-run=server

try_it_out 1: the good deployment against two versions
    command:
        cd $T && for v in 1.34 1.37; do kubernetes-validate --strict -k $v accounts-api-deployment.yaml 2>&1; done
    output:
        INFO accounts-api-deployment.yaml passed for resource deployment/accounts-api against version 1.34
        INFO accounts-api-deployment.yaml passed for resource deployment/accounts-api against version 1.37

try_it_out 2: three broken files
    command:
        cd $T && for f in bad-probe-typo bad-both-zero bad-selector-mismatch; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | cut -c1-210; done; kubernetes-validate -k 1.34 bad-probe-typo.yaml 2>&1 | cut -c1-120
    output:
        ERROR bad-probe-typo.yaml did not validate for resource deployment/accounts-api-bad against version 1.34: spec.template.spec.containers.0.readinessProbe: Additional properties are not allowed ('periodSecond' wa
        INFO bad-both-zero.yaml passed for resource deployment/accounts-api-bad against version 1.34
        INFO bad-selector-mismatch.yaml passed for resource deployment/accounts-api-bad against version 1.34
        INFO bad-probe-typo.yaml passed for resource deployment/accounts-api-bad against version 1.34

try_it_out 3: the two rules a schema cannot express
    command:
        cd $T && python3 check_deployment.py accounts-api-deployment.yaml bad-both-zero.yaml bad-selector-mismatch.yaml
    output:
        accounts-api-deployment.yaml: ok
        bad-both-zero.yaml: PROBLEM
            - maxSurge and maxUnavailable are both 0: the rollout could never move
        bad-selector-mismatch.yaml: PROBLEM
            - selector {'app.kubernetes.io/name': 'accounts-api'} does not match the template labels {'app.kubernetes.io/name': 'account-api'}

try_it_out 4: the file as the official client sees it
    command:
        cd $T && python3 client_models.py
    output:
        type of the object: V1Deployment
        name / namespace  : accounts-api / accounts-dev
        replicas          : 2
        strategy          : RollingUpdate maxSurge = 1 maxUnavailable = 0
        selector          : {'app.kubernetes.io/name': 'accounts-api'}
        container         : accounts-api accounts-api:1.0 port 8000 named http
        requests / limits : {'cpu': '100m', 'memory': '128Mi'} / {'cpu': '500m', 'memory': '256Mi'}
        startup_probe     : GET /docs port http every 2s, timeout 2s, failureThreshold 30
        readiness_probe   : GET /docs port http every 5s, timeout 2s, failureThreshold 3
        liveness_probe    : GET /docs port http every 10s, timeout 2s, failureThreshold 3
        pod securityContext      : 10001 True RuntimeDefault
        container securityContext: True False ['ALL']
        round trip back to json keeps the camelCase names: ['maxSurge', 'maxUnavailable']
        selector matches the template labels: True
        a probe built without timeoutSeconds, read back by the client: timeout_seconds = None (the API server fills in its default, 1)
NOTES

#8. roll out a new image, read the history and go back, on a cluster, and check the qos class offline.
# change the image and watch
kubectl set image deployment/accounts-api accounts-api=accounts-api:1.1 -n accounts-dev; kubectl rollout status deployment/accounts-api -n accounts-dev
# the history and the way back
kubectl rollout history deployment/accounts-api -n accounts-dev; kubectl rollout undo deployment/accounts-api -n accounts-dev
# the qos class of the file, offline
cd $T && python3 qos_class.py
: <<'NOTES'
this question needs a cluster, so the kubectl outputs are labelled samples: run the commands on your own machine and compare
kubectl set image changes the pod template, so it creates a new replicaset and a rolling update
rollout status waits and exits 0 only when every new pod is ready, a pipeline uses that exit code
rollout undo goes back one revision, the old replicaset is scaled up again and renumbered as the newest
the last step is real: the qos class that the requests and limits of the file give

try_it_out 1: change the image and watch
    command:
        kubectl set image deployment/accounts-api accounts-api=accounts-api:1.1 -n accounts-dev; kubectl rollout status deployment/accounts-api -n accounts-dev
    output (sample from the Kubernetes task page Update a Deployment Without Downtime, https://kubernetes.io/docs/tasks/run-application/update-deployment-rolling/, not run here):
        deployment.apps/accounts-api image updated
        Waiting for deployment "accounts-api" rollout to finish: 1 out of 2 new replicas have been updated...
        Waiting for deployment "accounts-api" rollout to finish: 1 out of 2 new replicas have been updated...
        Waiting for deployment "accounts-api" rollout to finish: 1 old replicas are pending termination...
        deployment "accounts-api" successfully rolled out

try_it_out 2: the history and the way back
    command:
        kubectl rollout history deployment/accounts-api -n accounts-dev; kubectl rollout undo deployment/accounts-api -n accounts-dev
    output (sample from the Kubernetes Deployments page, https://kubernetes.io/docs/concepts/workloads/controllers/deployment/, not run here):
        deployment.apps/accounts-api
        REVISION  CHANGE-CAUSE
        1         <none>
        2         <none>

        deployment.apps/accounts-api rolled back

try_it_out 3: the qos class of the file, offline
    command:
        cd $T && python3 qos_class.py
    output:
        accounts-api-deployment.yaml: Burstable
        no resources at all                                -> BestEffort
        limits only (requests default to the limits)       -> Guaranteed
        requests equal limits                              -> Guaranteed
        requests only                                      -> Burstable
        memory limit only, no cpu settings                 -> Burstable
NOTES
