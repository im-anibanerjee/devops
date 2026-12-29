# 19 kubernetes for the fastapi app: solved practice questions
# every question is small and runs on its own, with a shell and python 3; question 6 also needs docker
# run the whole file with: bash "19 kubernetes for the fastapi app.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# run it from the devops folder of the repo: the variable T below points at kubernetes/accounts-api
# python tools: python3 -m venv v && v/bin/pip install kubernetes kubernetes-validate pyyaml pydantic-settings, then activate it (the commands below use python3 and kubernetes-validate by name)
# APP is the folder of your own Accounts API project from doc 02: it holds app/, init_db.py and requirements.txt (set it with: export APP=/path/to/it)
# DF is the Dockerfile to build the image with: the default is the one of this doc, the author used image/Dockerfile.offline because docker hub was not reachable there
# in the docker question the base images are python:3.13-slim and postgres:16; on the machine used to write this doc they were stand-ins called pybase:2 and pgbase:1, the commands are the same
# there is no kubernetes cluster, no kubectl and no helm on the machine used to write this doc: every command that needs one is printed as a labelled sample, never as a result
# the samples start with: output (sample from <source>, not run here)
# hpa_calc.py, rbac_sim.py, envfrom.py and helm_render.py are teaching simulations or hand-made stand-ins: their output says so, it is not kubernetes or helm output
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# every password and key here is made up (testpw-not-real), none is a real credential
# the outputs were printed when each question was run for real, times and counts of retries will differ a little on your machine
T=kubernetes/accounts-api
APP=${APP:-$HOME/accounts-api}
DF=${DF:-$T/image/Dockerfile}
IMG=${IMG:-accounts-api:1.1}
DB=${DB:-postgres:16}

#1. check every manifest of the doc against the real kubernetes schema, then break one on purpose and see which mistakes the validator finds.
# all 13 files and both rendered environments, two versions
cd $T && bash tools/validate_all.sh | tail -8
# a typo in a field name
cd $T && sed "s/averageUtilization/averageUtilisation/" 23-api-hpa.yaml > /tmp/d13p-typo.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13p-typo.yaml 2>&1 | tail -2 | cut -c1-230; rm /tmp/d13p-typo.yaml
# a wrong value with the right shape
cd $T && sed "s/restartPolicy: OnFailure/restartPolicy: Always/" 30-job-init-db.yaml > /tmp/d13p-always.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13p-always.yaml 2>&1 | sed "s/ against version 1.34//"; rm /tmp/d13p-always.yaml
: <<'NOTES'
kubernetes-validate checks the shape of each object against the api schema of one kubernetes version, strict mode rejects unknown fields
validate_all.sh also renders the helm chart (with the hand-made renderer) for dev and prod and checks the result, on two versions
a misspelled field name is found: averageUtilisation is not a field of the autoscaler
a wrong value that has the right shape is not found: restartPolicy Always on a job is valid yaml for the schema, the cluster refuses it
on a cluster the second mistake is caught by the api server when you apply, or earlier by kubectl apply --dry-run=server

try_it_out 1: all 13 files and both rendered environments, two versions
    command:
        cd $T && bash tools/validate_all.sh | tail -8
    output:
        k8s 1.37  21-api-service.yaml           1 passed  0 not passed
        k8s 1.37  22-api-ingress.yaml           1 passed  0 not passed
        k8s 1.37  23-api-hpa.yaml               1 passed  0 not passed
        k8s 1.37  30-job-init-db.yaml           1 passed  0 not passed
        k8s 1.37  40-rbac.yaml                  5 passed  0 not passed
        k8s 1.37  rendered/accounts-dev.yaml   16 passed  0 not passed
        k8s 1.37  rendered/accounts-prod.yaml  15 passed  0 not passed
        k8s 1.37  TOTAL: 50 objects passed, 0 not passed

try_it_out 2: a typo in a field name
    command:
        cd $T && sed "s/averageUtilization/averageUtilisation/" 23-api-hpa.yaml > /tmp/d13p-typo.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13p-typo.yaml 2>&1 | tail -2 | cut -c1-230; rm /tmp/d13p-typo.yaml
    output:
        ERROR /tmp/d13p-typo.yaml did not validate for resource horizontalpodautoscaler/accounts-api against version 1.34: spec.metrics.0.resource.target: Additional properties are not allowed ('averageUtilisation' was unexpected)

try_it_out 3: a wrong value with the right shape
    command:
        cd $T && sed "s/restartPolicy: OnFailure/restartPolicy: Always/" 30-job-init-db.yaml > /tmp/d13p-always.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13p-always.yaml 2>&1 | sed "s/ against version 1.34//"; rm /tmp/d13p-always.yaml
    output:
        INFO /tmp/d13p-always.yaml passed for resource job/accounts-db-init
NOTES

#2. check that the names of the eleven plain files agree with each other, and that the configmap and secret fill the real settings class of the app.
# run the checks, the first lines show the objects and the counts
cd $T && python3 tools/crosscheck_all.py . $APP | sed -n 1,8p
# the end of the output: the verdict and the real settings
cd $T && python3 tools/crosscheck_all.py . $APP | tail -12
: <<'NOTES'
a service that selects the wrong label, an ingress that points at a missing service port, a secret that the pod names but nobody made: none of these is a yaml error
crosscheck_all.py reads the eleven files and checks each name against what it points at, it exits with an error if one check fails
the last part imports the real Settings class of your app folder, sets the environment the way envFrom would, and prints the types it got
the secret values are never printed, the program writes hidden in their place
on a cluster the same mistakes show up late, as a pod that waits or an endpoint list that is empty

try_it_out 1: run the checks, the first lines show the objects and the counts
    command:
        cd $T && python3 tools/crosscheck_all.py . $APP | sed -n 1,8p
    output:
        19 objects in 11 files:
          00-namespaces.yaml         Namespace/accounts-dev
          00-namespaces.yaml         Namespace/accounts-prod
          01-config.yaml             ConfigMap/accounts-api-config
          01-config.yaml             ConfigMap/accounts-db-config
          02-secrets.example.yaml    Secret/accounts-api-secrets
          02-secrets.example.yaml    Secret/accounts-db-credentials
          02-secrets.example.yaml    Secret/artifactory-pull

try_it_out 2: the end of the output: the verdict and the real settings
    command:
        cd $T && python3 tools/crosscheck_all.py . $APP | tail -12
    output:
          ACCESS_TOKEN_EXPIRE_MINUTES  -> int    30
          WEBHOOK_TOLERANCE_SECONDS    -> int    300
          WEBHOOK_MAX_ATTEMPTS         -> int    5
          WEBHOOK_RETRY_BASE_SECONDS   -> float  2.0
          SECRET_KEY                   -> str    <hidden>
          VALID_API_KEY                -> str    <hidden>
          WEBHOOK_SECRET               -> str    <hidden>
          DATABASE_URL                 -> str    <hidden>
          ok   every key is a real field of Settings
          ok   the three secrets differ from the defaults of the class

        29 of 29 checks ok
NOTES

#3. turn the configmap and the secret into environment variables the way envFrom does, and see that every value arrives as text.
# the names that reach the container, values hidden
cd $T && python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-api-config 02-secrets.example.yaml Secret/accounts-api-secrets | sed "s/=.*/=.../"
# the configmap values, which are plain text in the file
cd $T && grep -E "^  [A-Z_]+:" 01-config.yaml | head -6
# what a cluster prints for the same configmap, a labelled sample
kubectl get configmap accounts-api-config -n accounts-dev -o yaml
: <<'NOTES'
envFrom copies every key of the configmap and the secret into the container as an environment variable
everything in a configmap is text: 30 is the text 30, the settings class turns it into a number
the secret has two ways to be written, stringData as text and data as base64, the kubernetes api turns the first into the second
envfrom.py is a teaching simulation of that copy, it prints the names and hides everything after the equal sign
the example secret holds only made-up values, the real one is made with kubectl create secret and never committed

try_it_out 1: the names that reach the container, values hidden
    command:
        cd $T && python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-api-config 02-secrets.example.yaml Secret/accounts-api-secrets | sed "s/=.*/=.../"
    output:
        ALGORITHM=...
        ACCESS_TOKEN_EXPIRE_MINUTES=...
        WEBHOOK_TOLERANCE_SECONDS=...
        WEBHOOK_MAX_ATTEMPTS=...
        WEBHOOK_RETRY_BASE_SECONDS=...
        SECRET_KEY=...
        VALID_API_KEY=...
        WEBHOOK_SECRET=...
        DATABASE_URL=...

try_it_out 2: the configmap values, which are plain text in the file
    command:
        cd $T && grep -E "^  [A-Z_]+:" 01-config.yaml | head -6
    output:
          ALGORITHM: "HS256"
          ACCESS_TOKEN_EXPIRE_MINUTES: "30"
          WEBHOOK_TOLERANCE_SECONDS: "300"
          WEBHOOK_MAX_ATTEMPTS: "5"
          WEBHOOK_RETRY_BASE_SECONDS: "2"
          POSTGRES_USER: "accounts"

try_it_out 3: what a cluster prints for the same configmap, a labelled sample
    command:
        kubectl get configmap accounts-api-config -n accounts-dev -o yaml
    output (sample from the shape of any ConfigMap, https://kubernetes.io/docs/concepts/configuration/configmap/ (the page shows the file and the command, not the output of this command), not run here):
        (sample omitted: the source page shows the command but its output here would be invented, so this step only shows the command)
NOTES

#4. do the autoscaler arithmetic by hand and let a small program check it, including the 10 percent band and the limits.
# the formula, one decision per line
cd $T && python3 tools/hpa_calc.py . | sed -n "1,13p"
# a load that rises, then falls, with the scale-down window
cd $T && python3 tools/hpa_calc.py . | sed -n "15,50p"
: <<'NOTES'
desired replicas = ceil(current replicas x current value / target value)
the value is the average cpu use of the pods divided by the cpu request, not the limit
inside a 10 percent band around the target nothing changes, so a flapping number does not rebuild the pods
the result is clamped between minReplicas and maxReplicas, and scale-up is limited to two pods per minute by the policy in the file
hpa_calc.py is a teaching simulation of the formula with the numbers of 23-api-hpa.yaml, it is not the kubernetes controller

try_it_out 1: the formula, one decision per line
    command:
        cd $T && python3 tools/hpa_calc.py . | sed -n "1,13p"
    output:
        request 100m, limit 500m, target 70% of the request = 70m per Pod, replicas 2..6
        scaleUp policy: at most 2 Pods per 60 s; scaleDown stabilization window: 300 s

        part 1: the formula, one decision at a time (average CPU use per Pod in millicores)
        replicas  avg use   util  ratio  desired  how
               2      70m    70%   1.00        2  inside the 10% tolerance: no change
               2      76m    76%   1.09        2  inside the 10% tolerance: no change
               2     100m   100%   1.43        3  ceil(2 x 1.429) = 3
               2     140m   140%   2.00        4  ceil(2 x 2.000) = 4
               2     280m   280%   4.00        6  ceil(2 x 4.000) = 8, clamped to 6
               4      35m    35%   0.50        2  ceil(4 x 0.500) = 2
               6     200m   200%   2.86        6  ceil(6 x 2.857) = 18, clamped to 6
               3      20m    20%   0.29        2  ceil(3 x 0.286) = 1, clamped to 2

try_it_out 2: a load that rises, then falls, with the scale-down window
    command:
        cd $T && python3 tools/hpa_calc.py . | sed -n "15,50p"
    output:
        part 2: a made-up load over 8 minutes, one decision every 15 s (total CPU demand of all Pods together, in millicores)
         t(s)  demand replicas  avg use  util recommended  note
            0    140m        2      70m   70%           2  
           30    140m        2      70m   70%           2  
           60    560m        2     280m  280%           6  scale up, policy allows 4
           90    560m        4     140m  140%           6  wants more, policy says wait
          120    560m        4     140m  140%           6  scale up, policy allows 6
          150    560m        6      93m   93%           6  
          180    140m        6      23m   23%           2  wants 2, window still holds 6
          210    140m        6      23m   23%           2  wants 2, window still holds 6
          240    140m        6      23m   23%           2  wants 2, window still holds 6
          270    140m        6      23m   23%           2  wants 2, window still holds 6
          300    140m        6      23m   23%           2  wants 2, window still holds 6
          330    140m        6      23m   23%           2  wants 2, window still holds 6
          360    140m        6      23m   23%           2  wants 2, window still holds 6
          390    140m        6      23m   23%           2  wants 2, window still holds 6
          420    140m        6      23m   23%           2  wants 2, window still holds 6
          450    140m        6      23m   23%           2  wants 2, window still holds 6
          465    140m        6      23m   23%           2  scale down
          480    140m        2      70m   70%           2  
        (Pod start-up time, unready Pods and missing metrics are ignored here: the real controller treats them with extra rules)
NOTES

#5. ask who may do what, using the roles of the doc, and see that a namespace is a boundary.
# the answers for the pipeline account and the app account
cd $T && python3 tools/rbac_sim.py 40-rbac.yaml accounts-dev
# what a cluster prints for one such question, a labelled sample
kubectl auth can-i create deployments --namespace dev
: <<'NOTES'
a role lists verbs on resources inside one namespace, a role binding gives the role to a person or a service account
rbac_sim.py reads 40-rbac.yaml and answers the questions kubectl auth can-i would answer, it is a teaching simulation
jenkins-deployer may patch the deployment in accounts-dev but not in accounts-prod, and may not read secrets
the app service account has no role at all: the app never talks to the kubernetes api
on a cluster the real command is kubectl auth can-i patch deployments --as system:serviceaccount:accounts-dev:jenkins-deployer -n accounts-dev

try_it_out 1: the answers for the pipeline account and the app account
    command:
        cd $T && python3 tools/rbac_sim.py 40-rbac.yaml accounts-dev
    output:
        40-rbac.yaml applied in namespace accounts-dev

        jenkins-deployer   (user system:serviceaccount:accounts-dev:jenkins-deployer)
          can-i patch  apps/deployments     -n accounts-dev   -> yes  RoleBinding jenkins-deployer-is-deployer -> Role deployer
          can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i get    pods                 -n accounts-dev   -> yes  RoleBinding jenkins-deployer-is-deployer -> Role deployer
          can-i get    secrets              -n accounts-dev   -> no   no binding gives it
          can-i create batch/jobs           -n accounts-dev   -> yes  RoleBinding jenkins-deployer-is-deployer -> Role deployer
          can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
          can-i list   pods                 -n accounts-prod  -> no   no binding gives it

        accounts-api (the app)   (user system:serviceaccount:accounts-dev:accounts-api)
          can-i patch  apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i get    pods                 -n accounts-dev   -> no   no binding gives it
          can-i get    secrets              -n accounts-dev   -> no   no binding gives it
          can-i create batch/jobs           -n accounts-dev   -> no   no binding gives it
          can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
          can-i list   pods                 -n accounts-prod  -> no   no binding gives it

        a developer in group accounts-developers   (user ani)
          can-i patch  apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i get    pods                 -n accounts-dev   -> yes  RoleBinding developers-can-view -> ClusterRole view
          can-i get    secrets              -n accounts-dev   -> no   no binding gives it
          can-i create batch/jobs           -n accounts-dev   -> no   no binding gives it
          can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
          can-i list   pods                 -n accounts-prod  -> no   no binding gives it

        somebody with no binding   (user guest)
          can-i patch  apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
          can-i get    pods                 -n accounts-dev   -> no   no binding gives it
          can-i get    secrets              -n accounts-dev   -> no   no binding gives it
          can-i create batch/jobs           -n accounts-dev   -> no   no binding gives it
          can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
          can-i list   pods                 -n accounts-prod  -> no   no binding gives it

try_it_out 2: what a cluster prints for one such question, a labelled sample
    command:
        kubectl auth can-i create deployments --namespace dev
    output (sample from https://kubernetes.io/docs/reference/access-authn-authz/authorization/ (Authorization Overview, the page shows the command and the answer yes or no in its example), not run here):
        yes
NOTES

#6. make the database tables with a job-like container before the app starts, and see what the app does without them.
# build the image that contains init_db.py
docker build -q -f $DF -t $IMG $APP >/dev/null && docker run --rm $IMG ls /code
# make the env files the way envFrom would (the database address is the service name)
rm -rf /tmp/d13p-6 && mkdir -p /tmp/d13p-6 && cd $T && python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-api-config 02-secrets.example.yaml Secret/accounts-api-secrets > /tmp/d13p-6/app.env && python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-db-config 02-secrets.example.yaml Secret/accounts-db-credentials > /tmp/d13p-6/db.env && echo PGDATA=/var/lib/postgresql/data/pgdata >> /tmp/d13p-6/db.env && python3 tools/envfrom.py 02-secrets.example.yaml Secret/accounts-api-secrets | grep ^DATABASE_URL > /tmp/d13p-6/job.env && wc -l /tmp/d13p-6/*.env
# start the job before the database exists
docker network create d13p-net >/dev/null; docker run -d --name d13p-init --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13p-6/job.env --network d13p-net $IMG python3 init_db.py --wait 60 >/dev/null; sleep 4; docker logs d13p-init 2>&1 | sed "s/(exc=.*//" | cut -c1-120 | head -3
# start the database, wait until the job container has ended, read its log
docker run -d --name d13p-db --network d13p-net --network-alias accounts-db --env-file /tmp/d13p-6/db.env --memory 512m $DB >/dev/null; for i in $(seq 1 60); do [ "$(docker inspect -f "{{.State.Status}}" d13p-init)" = exited ] && break; sleep 1; done; docker logs d13p-init 2>&1 | sed "s/(exc=.*//" | cut -c1-120 | sed -E "s/attempt [0-9]+ failed/attempt N failed/" | sort | uniq -c | sort -rn | head -5; docker inspect -f "job container: exit={{.State.ExitCode}}" d13p-init
# drop the tables to go back to the state before the job, then start the api
docker exec d13p-db sh -c "PATH=\$PATH:/usr/lib/postgresql/16/bin; psql -U accounts -d accounts -c \"drop table accounts, users\""; docker run -d --name d13p-api --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true --memory 256m --cpus 0.5 --env-file /tmp/d13p-6/app.env --network d13p-net -p 127.0.0.1:21301:8000 $IMG >/dev/null; for i in $(seq 1 40); do curl -s -o /dev/null http://127.0.0.1:21301/docs && break; sleep 1; done; curl -s -o /dev/null -w "/docs -> HTTP %{http_code}\n" http://127.0.0.1:21301/docs
# register a user without tables
curl -s -w "  (HTTP %{http_code})\n" -X POST http://127.0.0.1:21301/register -H "content-type: application/json" -d '{"username":"ani","password":"testpw-not-real"}'; sleep 2; docker logs d13p-api 2>&1 | grep -E "does not exist" | head -1 | cut -c1-120
# run the job again, now the tables exist, then register twice
docker run --rm --name d13p-init2 --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13p-6/job.env --network d13p-net $IMG python3 init_db.py --wait 60; for i in 1 2; do curl -s -w "  (HTTP %{http_code})\n" -X POST http://127.0.0.1:21301/register -H "content-type: application/json" -d '{"username":"ani","password":"testpw-not-real"}'; done
# clean up
docker rm -f d13p-api d13p-db d13p-init >/dev/null 2>&1; docker network rm d13p-net >/dev/null; rm -rf /tmp/d13p-6; echo cleaned
: <<'NOTES'
the app does not create its tables, init_db.py does: it retries until the database answers, then creates the tables
the job runs with the same security flags as in 30-job-init-db.yaml: non-root user, read-only root file system, no capabilities
the job is started first on purpose and waits: the first attempts fail because the name accounts-db is not known yet, then the connection is refused while the database starts
the api answers 200 on /docs without tables, because that page does not touch the database, and 500 on /register
after the job the same call gives 201, the second call 400, and running the job again is harmless: create table if not exists
docker is only the imitation here: a container is not a pod and a docker network is not a service, the idea is the same

try_it_out 1: build the image that contains init_db.py
    command:
        docker build -q -f $DF -t $IMG $APP >/dev/null && docker run --rm $IMG ls /code
    output:
        app
        init_db.py

try_it_out 2: make the env files the way envFrom would (the database address is the service name)
    command:
        rm -rf /tmp/d13p-6 && mkdir -p /tmp/d13p-6 && cd $T && python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-api-config 02-secrets.example.yaml Secret/accounts-api-secrets > /tmp/d13p-6/app.env && python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-db-config 02-secrets.example.yaml Secret/accounts-db-credentials > /tmp/d13p-6/db.env && echo PGDATA=/var/lib/postgresql/data/pgdata >> /tmp/d13p-6/db.env && python3 tools/envfrom.py 02-secrets.example.yaml Secret/accounts-api-secrets | grep ^DATABASE_URL > /tmp/d13p-6/job.env && wc -l /tmp/d13p-6/*.env
    output:
          9 /tmp/d13p-6/app.env
          4 /tmp/d13p-6/db.env
          1 /tmp/d13p-6/job.env
         14 total

try_it_out 3: start the job before the database exists
    command:
        docker network create d13p-net >/dev/null; docker run -d --name d13p-init --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13p-6/job.env --network d13p-net $IMG python3 init_db.py --wait 60 >/dev/null; sleep 4; docker logs d13p-init 2>&1 | sed "s/(exc=.*//" | cut -c1-120 | head -3
    output:
        init_db: attempt 1 failed (gaierror), retrying in 1 second
        init_db: attempt 2 failed (gaierror), retrying in 1 second
        init_db: attempt 3 failed (gaierror), retrying in 1 second

try_it_out 4: start the database, wait until the job container has ended, read its log
    command:
        docker run -d --name d13p-db --network d13p-net --network-alias accounts-db --env-file /tmp/d13p-6/db.env --memory 512m $DB >/dev/null; for i in $(seq 1 60); do [ "$(docker inspect -f "{{.State.Status}}" d13p-init)" = exited ] && break; sleep 1; done; docker logs d13p-init 2>&1 | sed "s/(exc=.*//" | cut -c1-120 | sed -E "s/attempt [0-9]+ failed/attempt N failed/" | sort | uniq -c | sort -rn | head -5; docker inspect -f "job container: exit={{.State.ExitCode}}" d13p-init
    output:
              4 init_db: attempt N failed (gaierror), retrying in 1 second
              1 init_db: tables ready after 6 attempt(s): accounts, users
              1 init_db: attempt N failed (ConnectionRefusedError), retrying in 1 second
        job container: exit=0

try_it_out 5: drop the tables to go back to the state before the job, then start the api
    command:
        docker exec d13p-db sh -c "PATH=\$PATH:/usr/lib/postgresql/16/bin; psql -U accounts -d accounts -c \"drop table accounts, users\""; docker run -d --name d13p-api --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true --memory 256m --cpus 0.5 --env-file /tmp/d13p-6/app.env --network d13p-net -p 127.0.0.1:21301:8000 $IMG >/dev/null; for i in $(seq 1 40); do curl -s -o /dev/null http://127.0.0.1:21301/docs && break; sleep 1; done; curl -s -o /dev/null -w "/docs -> HTTP %{http_code}\n" http://127.0.0.1:21301/docs
    output:
        DROP TABLE
        /docs -> HTTP 200

try_it_out 6: register a user without tables
    command:
        curl -s -w "  (HTTP %{http_code})\n" -X POST http://127.0.0.1:21301/register -H "content-type: application/json" -d '{"username":"ani","password":"testpw-not-real"}'; sleep 2; docker logs d13p-api 2>&1 | grep -E "does not exist" | head -1 | cut -c1-120
    output:
        Internal Server Error  (HTTP 500)
        asyncpg.exceptions.UndefinedTableError: relation "users" does not exist

try_it_out 7: run the job again, now the tables exist, then register twice
    command:
        docker run --rm --name d13p-init2 --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13p-6/job.env --network d13p-net $IMG python3 init_db.py --wait 60; for i in 1 2; do curl -s -w "  (HTTP %{http_code})\n" -X POST http://127.0.0.1:21301/register -H "content-type: application/json" -d '{"username":"ani","password":"testpw-not-real"}'; done
    output:
        init_db: tables ready after 1 attempt(s): accounts, users
        {"id":1,"username":"ani"}  (HTTP 201)
        {"detail":"Username already taken"}  (HTTP 400)

try_it_out 8: clean up
    command:
        docker rm -f d13p-api d13p-db d13p-init >/dev/null 2>&1; docker network rm d13p-net >/dev/null; rm -rf /tmp/d13p-6; echo cleaned
    output:
        cleaned
NOTES

#7. render the chart with other values and see what changes: the image tag in two places, and a checksum that follows the configmap.
# the objects of the chart with default values
cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev | grep -E "^# Source|^kind:" | paste -d" " - - | sed "s/# Source: accounts-api.templates.//"
# a new image tag, in the label, the deployment and the job
cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev --set image.tag=44-1dcebe6 | grep -n "image:\|version:"
# the checksum before and after one setting changes
cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev | grep checksum/config; python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev --set config.ALGORITHM=HS512 | grep -E "ALGORITHM|checksum/config"
# what real helm prints for an install, a labelled sample
helm install accounts-api chart/accounts-api --namespace accounts-dev
: <<'NOTES'
helm_render.py is a hand-made stand-in for helm template, it is NOT helm and says so in its first line
--set image.tag=... changes the tag of the api container and of the job, because both templates read the same value
the checksum/config annotation is a hash of the rendered configmap: change a setting and the hash changes, so the pods are replaced on the next upgrade
that is the reason for the annotation: a changed configmap alone does not restart the pods that read it as environment variables
on a cluster the command is helm template accounts-api chart/accounts-api --namespace accounts-dev --set image.tag=44-1dcebe6

try_it_out 1: the objects of the chart with default values
    command:
        cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev | grep -E "^# Source|^kind:" | paste -d" " - - | sed "s/# Source: accounts-api.templates.//"
    output:
        configmap.yaml kind: ConfigMap
        configmap.yaml kind: ConfigMap
        db-service.yaml kind: Service
        db-statefulset.yaml kind: StatefulSet
        deployment.yaml kind: Deployment
        hpa.yaml kind: HorizontalPodAutoscaler
        ingress.yaml kind: Ingress
        job-init-db.yaml kind: Job
        rbac.yaml kind: ServiceAccount
        rbac.yaml kind: Role
        rbac.yaml kind: RoleBinding
        rbac.yaml kind: RoleBinding
        secret.yaml kind: Secret
        secret.yaml kind: Secret
        secret.yaml kind: Secret
        service.yaml kind: Service
        serviceaccount.yaml kind: ServiceAccount

try_it_out 2: a new image tag, in the label, the deployment and the job
    command:
        cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev --set image.tag=44-1dcebe6 | grep -n "image:\|version:"
    output:
        86:          image: postgres:16
        149:        app.kubernetes.io/version: "44-1dcebe6"
        170:          image: artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
        327:          image: artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6

try_it_out 3: the checksum before and after one setting changes
    command:
        cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev | grep checksum/config; python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev --set config.ALGORITHM=HS512 | grep -E "ALGORITHM|checksum/config"
    output:
                checksum/config: f889744143094f2b77a8aff018acd3f9c9216a4ac0329370f1947ed95af775b6
          ALGORITHM: "HS512"
                checksum/config: f29af719725d90ad2f267365195e28d3ff1386a11911787db90ba19f256c05f1

try_it_out 4: what real helm prints for an install, a labelled sample
    command:
        helm install accounts-api chart/accounts-api --namespace accounts-dev
    output (sample from https://helm.sh/docs/intro/using_helm/ (the page shows the fields NAME, LAST DEPLOYED, NAMESPACE, STATUS, REVISION for another chart; the values here would be invented), not run here):
        (sample omitted: the source page shows the command but its output here would be invented, so this step only shows the command)
NOTES

#8. prove that the chart gives the same objects as the plain files, and see the one difference on purpose.
# compare the chart and the plain files
cd $T && python3 tools/compare_chart.py .
# the first lines of the prod deployment, rendered
cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-prod -f chart/accounts-api/values-prod.yaml --set image.tag=44-1dcebe6 | awk "/Source: accounts-api\/templates\/deployment.yaml/{f=1} f" | head -14
: <<'NOTES'
compare_chart.py renders the chart for dev and compares every object with the plain file of the same kind and name
sixteen objects are equal, and one differs: the plain deployment has a replicas line, the chart leaves it out when the autoscaler is on
the autoscaler owns the replica count, a replicas line in the file would be reset on every apply
the prod values file changes sizes and the number of replicas, the render of the prod deployment shows the result
compare_chart.py compares the parsed objects, not the text, so the order of keys and the comments do not matter

try_it_out 1: compare the chart and the plain files
    command:
        cd $T && python3 tools/compare_chart.py .
    output:
        plain files: 17 objects; chart default render: 17 objects
        ConfigMap/accounts-api-config          same
        ConfigMap/accounts-db-config           same
        Deployment/accounts-api                 1 difference(s)
              /spec/replicas: only in the plain file: 2
        HorizontalPodAutoscaler/accounts-api                 same
        Ingress/accounts-api                 same
        Job/accounts-db-init             same
        Role/deployer                     same
        RoleBinding/developers-can-view          same
        RoleBinding/jenkins-deployer-is-deployer same
        Secret/accounts-api-secrets         same
        Secret/accounts-db-credentials      same
        Secret/artifactory-pull             same
        Service/accounts-api                 same
        Service/accounts-db                  same
        ServiceAccount/accounts-api                 same
        ServiceAccount/jenkins-deployer             same
        StatefulSet/accounts-db                  same

try_it_out 2: the first lines of the prod deployment, rendered
    command:
        cd $T && python3 tools/helm_render.py chart/accounts-api --namespace accounts-prod -f chart/accounts-api/values-prod.yaml --set image.tag=44-1dcebe6 | awk "/Source: accounts-api\/templates\/deployment.yaml/{f=1} f" | head -14
    output:
        # Source: accounts-api/templates/deployment.yaml
        apiVersion: apps/v1
        kind: Deployment
        metadata:
          name: accounts-api
          labels:
            app.kubernetes.io/name: accounts-api
            app.kubernetes.io/part-of: accounts
            app.kubernetes.io/instance: accounts-api
            app.kubernetes.io/managed-by: Helm
            helm.sh/chart: accounts-api-0.1.0
        spec:
          revisionHistoryLimit: 5
          strategy:
NOTES
