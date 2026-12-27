# 08 kubernetes fundamentals: solved practice questions
# every question is small and runs on its own, with a shell, python 3 and (question 1) docker
# run the whole file with: bash "08 kubernetes fundamentals.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# run it from the devops folder of the repo: the variable T below points at kubernetes/basics
# python tools: python3 -m venv v && v/bin/pip install kubernetes kubernetes-validate pyyaml, then activate it (the commands below use python3 and kubernetes-validate by name)
# the base image in question 1 is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same
# there is no kubernetes cluster and no kubectl on the machine used to write this doc: every command that needs a cluster is printed as a labelled sample, never as a result
# the samples start with: output (sample from <source>, not run here)
# two scripts are teaching simulations (reconcile_sim.py, applyflow_sim.py): their output says so on the first line, it is not kubernetes output
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# the outputs were printed when each question was run for real, times and ports will differ on your machine
T=kubernetes/basics

#1. show what docker alone does when a container crashes, when you kill it, and when you want three copies.
# a crashing program with and without a restart policy
docker run -d --name d08-plain pybase:2 python3 -c "import time, sys; time.sleep(3); sys.exit(1)" >/dev/null; docker run -d --name d08-keeper --restart on-failure:3 pybase:2 python3 -c "import time, sys; time.sleep(3); sys.exit(1)" >/dev/null; sleep 20; docker inspect -f "{{.Name}} status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}} policy={{.HostConfig.RestartPolicy.Name}}" d08-plain d08-keeper
# a killed container is not restarted
docker run -d --name d08-web --restart always -p 127.0.0.1:20801:8080 pybase:2 python3 -m http.server 8080 >/dev/null; sleep 1; docker kill d08-web; sleep 2; docker ps -a --filter name=^d08-web$ --format "table {{.Names}}\t{{.Status}}"
# three copies by hand, then one lost
for n in 1 2 3; do docker run -d --name d08-copy$n -p 127.0.0.1:2080$((n+1)):8080 pybase:2 python3 -m http.server 8080 >/dev/null; done; docker rm -f d08-copy2; sleep 1; docker ps --filter name=^d08-copy --format "table {{.Names}}\t{{.Status}}"
# the same name again is refused
docker run -d --name d08-copy1 -p 127.0.0.1:20805:8080 pybase:2 python3 -m http.server 8080 2>&1 | cut -c1-120
# clean up
docker rm -f $(docker ps -aq --filter name=^d08-) >/dev/null; docker ps -a --filter name=^d08- --format "{{.Names}}" | wc -l
: <<'NOTES'
a restart policy restarts a program that crashed, on the same machine, up to the limit you set
the container with no policy stays exited with exit code 1, nothing notices
docker kill stops a container for good even with restart always: exit code 137 means killed by signal 9
three copies are three separate commands with three names and three ports, nothing keeps the number at three
a second docker run with the same name fails: there is no apply that updates what exists
this is the gap kubernetes fills, see the doc section why

try_it_out 1: a crashing program with and without a restart policy
    command:
        docker run -d --name d08-plain pybase:2 python3 -c "import time, sys; time.sleep(3); sys.exit(1)" >/dev/null; docker run -d --name d08-keeper --restart on-failure:3 pybase:2 python3 -c "import time, sys; time.sleep(3); sys.exit(1)" >/dev/null; sleep 20; docker inspect -f "{{.Name}} status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}} policy={{.HostConfig.RestartPolicy.Name}}" d08-plain d08-keeper
    output:
        /d08-plain status=exited exit=1 restarts=0 policy=no
        /d08-keeper status=exited exit=1 restarts=3 policy=on-failure

try_it_out 2: a killed container is not restarted
    command:
        docker run -d --name d08-web --restart always -p 127.0.0.1:20801:8080 pybase:2 python3 -m http.server 8080 >/dev/null; sleep 1; docker kill d08-web; sleep 2; docker ps -a --filter name=^d08-web$ --format "table {{.Names}}\t{{.Status}}"
    output:
        d08-web
        NAMES     STATUS
        d08-web   Exited (137) 2 seconds ago

try_it_out 3: three copies by hand, then one lost
    command:
        for n in 1 2 3; do docker run -d --name d08-copy$n -p 127.0.0.1:2080$((n+1)):8080 pybase:2 python3 -m http.server 8080 >/dev/null; done; docker rm -f d08-copy2; sleep 1; docker ps --filter name=^d08-copy --format "table {{.Names}}\t{{.Status}}"
    output:
        d08-copy2
        NAMES       STATUS
        d08-copy3   Up 1 second
        d08-copy1   Up 1 second

try_it_out 4: the same name again is refused
    command:
        docker run -d --name d08-copy1 -p 127.0.0.1:20805:8080 pybase:2 python3 -m http.server 8080 2>&1 | cut -c1-120
    output:
        docker: Error response from daemon: Conflict. The container name "/d08-copy1" is already in use by container "96d54442b1

        Run 'docker run --help' for more information

try_it_out 5: clean up
    command:
        docker rm -f $(docker ps -aq --filter name=^d08-) >/dev/null; docker ps -a --filter name=^d08- --format "{{.Names}}" | wc -l
    output:
        0
NOTES

#2. run the reconciliation loop simulation and the apply-to-running-pod simulation, and read them.
# the control loop
cd $T && python3 reconcile_sim.py | head -30
# from apply to a running pod
cd $T && python3 applyflow_sim.py | head -30
: <<'NOTES'
both programs are teaching simulations in python: no cluster, no kubernetes code, the first output line says so
the loop compares the desired count with the actual count and acts on the difference, again and again
the apply simulation prints the steps of the walk: api server, etcd, deployment controller, replicaset controller, scheduler, kubelet
the controllers never call each other, each one watches the api server and acts on what it sees
the real flow is in the doc section applyflow, the real components in the section arch

try_it_out 1: the control loop
    command:
        cd $T && python3 reconcile_sim.py | head -30
    output:
        TEACHING SIMULATION (python, not a cluster, not kubernetes output)
        tick 1: the user applies replicas: 3
            state before the loop runs: []
            controller: have 0, want 3 -> create accounts-api-01
            controller: have 1, want 3 -> create accounts-api-02
            controller: have 2, want 3 -> create accounts-api-03
            state after:  ['accounts-api-01', 'accounts-api-02', 'accounts-api-03']
        tick 2: a pod crashes (node problem)
            state before the loop runs: ['accounts-api-01', 'accounts-api-03']
            controller: have 2, want 3 -> create accounts-api-04
            state after:  ['accounts-api-01', 'accounts-api-03', 'accounts-api-04']
        tick 3: the user changes replicas to 5
            state before the loop runs: ['accounts-api-01', 'accounts-api-03', 'accounts-api-04']
            controller: have 3, want 5 -> create accounts-api-05
            controller: have 4, want 5 -> create accounts-api-06
            state after:  ['accounts-api-01', 'accounts-api-03', 'accounts-api-04', 'accounts-api-05', 'accounts-api-06']
        tick 4: two pods are deleted by mistake
            state before the loop runs: ['accounts-api-04', 'accounts-api-05', 'accounts-api-06']
            controller: have 3, want 5 -> create accounts-api-07
            controller: have 4, want 5 -> create accounts-api-08
            state after:  ['accounts-api-04', 'accounts-api-05', 'accounts-api-06', 'accounts-api-07', 'accounts-api-08']
        tick 5: the user changes replicas to 2
            state before the loop runs: ['accounts-api-04', 'accounts-api-05', 'accounts-api-06', 'accounts-api-07', 'accounts-api-08']
            controller: have 5, want 2 -> delete accounts-api-08
            controller: have 4, want 2 -> delete accounts-api-07
            controller: have 3, want 2 -> delete accounts-api-06
            state after:  ['accounts-api-04', 'accounts-api-05']

try_it_out 2: from apply to a running pod
    command:
        cd $T && python3 applyflow_sim.py | head -30
    output:
         1. kubectl              reads the yaml file, sends it to the api server (POST .../deployments)
         2. api server           checks who you are, whether you may, and that the object is valid
         3. api server           stored the Deployment in etcd, answers 'created' (nothing runs yet)
         4. deployment ctrl      sees a Deployment with no ReplicaSet, creates ReplicaSet accounts-api-7d9
         5. replicaset ctrl      has 0 of 2 Pods, creates Pod accounts-api-7d9-a (node field empty)
         6. replicaset ctrl      has 1 of 2 Pods, creates Pod accounts-api-7d9-b (node field empty)
         7. scheduler            Pod accounts-api-7d9-a: fits ['node-a', 'node-b', 'node-c'], scores {'node-a': 1500, 'node-b': 400, 'node-c': 1800}, picks node-c; writes node=node-c
         8. scheduler            Pod accounts-api-7d9-b: fits ['node-a', 'node-b', 'node-c'], scores {'node-a': 1500, 'node-b': 400, 'node-c': 1300}, picks node-a; writes node=node-a
         9. kubelet on node-c    sees Pod accounts-api-7d9-a assigned to it, asks the runtime to pull accounts-api:1.0 and start it
        10. kubelet on node-c    reports status of accounts-api-7d9-a: phase Running (written back through the api server)
        11. kubelet on node-a    sees Pod accounts-api-7d9-b assigned to it, asks the runtime to pull accounts-api:1.0 and start it
        12. kubelet on node-a    reports status of accounts-api-7d9-b: phase Running (written back through the api server)

        final state in the store:
          pod accounts-api-7d9-a   node=node-c  phase=Running
          pod accounts-api-7d9-b   node=node-a  phase=Running
        free cpu (millicores) left on nodes: {'node-a': 1400, 'node-b': 400, 'node-c': 1700}
NOTES

#3. build a pod with the official python client and print the json the api server would receive.
# build the pod and print it
cd $T && python3 build_pod.py | head -50
# the apiVersions the client knows for deployments
cd $T && python3 api_versions.py
: <<'NOTES'
the kubernetes python package has a class for every api object, here V1Pod and its parts
sanitize_for_serialization turns the object into the plain dict, with the camelCase names of the yaml
the output is what kubectl apply sends after it turns yaml into json
no cluster is needed, the program only builds an object in memory
the metadata fields printed at the end are the real fields of V1ObjectMeta

try_it_out 1: build the pod and print it
    command:
        cd $T && python3 build_pod.py | head -50
    output:
        {
          "apiVersion": "v1",
          "kind": "Pod",
          "metadata": {
            "labels": {
              "app.kubernetes.io/name": "accounts-api"
            },
            "name": "accounts-api-pod",
            "namespace": "accounts-dev"
          },
          "spec": {
            "containers": [
              {
                "image": "accounts-api:1.0",
                "name": "accounts-api",
                "ports": [
                  {
                    "containerPort": 8000,
                    "name": "http"
                  }
                ]
              }
            ]
          }
        }

        python attribute  ->  json field name (V1Container, first 8)
          args                 args
          command              command
          env                  env
          env_from             envFrom
          image                image
          image_pull_policy    imagePullPolicy
          lifecycle            lifecycle
          liveness_probe       livenessProbe

        top level fields of a Pod object: ['apiVersion', 'kind', 'metadata', 'spec', 'status']
        fields of V1PodStatus: ['allocatedResources', 'conditions', 'containerStatuses', 'ephemeralContainerStatuses', 'extendedResourceClaimStatus', 'hostIP', 'hostIPs', 'initContainerStatuses', 'message', 'nodeAllocatableResourceClaimStatuses', 'nominatedNodeName', 'observedGeneration', 'phase', 'podIP', 'podIPs', 'qosClass', 'reason', 'resize', 'resourceClaimStatuses', 'resources', 'startTime', 'volumeHealth']

try_it_out 2: the apiVersions the client knows for deployments
    command:
        cd $T && python3 api_versions.py
    output:
        kind                       apiVersion
        Pod                        v1
        Service                    v1
        ConfigMap                  v1
        Secret                     v1
        Namespace                  v1
        ServiceAccount             v1
        PersistentVolumeClaim      v1
        Deployment                 apps/v1
        ReplicaSet                 apps/v1
        StatefulSet                apps/v1
        DaemonSet                  apps/v1
        Job                        batch/v1
        CronJob                    batch/v1
        Ingress                    networking.k8s.io/v1
        NetworkPolicy              networking.k8s.io/v1
        HorizontalPodAutoscaler    autoscaling/v1, autoscaling/v2
        Role                       rbac.authorization.k8s.io/v1
        RoleBinding                rbac.authorization.k8s.io/v1
NOTES

#4. print the http requests kubectl would send for common commands, without any server.
# the requests
cd $T && python3 request_capture.py | head -40
: <<'NOTES'
kubectl is a client of a rest api: every command is an http request to the api server
the program replaces the network call of the official client by a function that prints the request and stops
get is a GET, apply is a PATCH or POST with a body, delete is a DELETE, scale is a PATCH on a subresource
the paths show the namespace and the api group of each object

try_it_out 1: the requests
    command:
        cd $T && python3 request_capture.py | head -40
    output:
        kubectl apply of a Deployment (create) is a POST to the collection:
          POST https://example-api-server:6443/apis/apps/v1/namespaces/accounts-dev/deployments
          body: {"apiVersion": "apps/v1", "kind": "Deployment", "metadata": {"name": "accounts-api"}, "spec": {"replicas": 2, "selector": {"matchLabels": {"app.kubernetes.io/name": "accounts-api"}}, "template": {"met...

        kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api is a GET with a query string:
          GET https://example-api-server:6443/api/v1/namespaces/accounts-dev/pods?labelSelector=app.kubernetes.io/name%3Daccounts-api

        kubectl get pod accounts-api-pod -n accounts-dev is a GET of one named object:
          GET https://example-api-server:6443/api/v1/namespaces/accounts-dev/pods/accounts-api-pod

        kubectl delete pod accounts-api-pod -n accounts-dev is a DELETE:
          DELETE https://example-api-server:6443/api/v1/namespaces/accounts-dev/pods/accounts-api-pod

        kubectl get nodes (nodes are not in a namespace):
          GET https://example-api-server:6443/api/v1/nodes

        kubectl scale deployment accounts-api --replicas=5 patches the scale subresource (json patch):
          PATCH https://example-api-server:6443/apis/apps/v1/namespaces/accounts-dev/deployments/accounts-api/scale
          body: [{"op": "replace", "path": "/spec/replicas", "value": 5}]
NOTES

#5. run the label selector program and find the selector that selects nothing.
# run the matcher
cd $T && python3 selectors_demo.py | head -40
: <<'NOTES'
a selector picks objects by their labels, matchLabels means every pair must be equal
matchExpressions has the operators In, NotIn, Exists and DoesNotExist
a selector with a typo is not an error: it selects zero objects and everything goes quiet
this is the cause of a service with no endpoints and of a deployment that cannot find its own pods
the program is a teaching reimplementation of the matching rules, not kubernetes code

try_it_out 1: run the matcher
    command:
        cd $T && python3 selectors_demo.py | head -40
    output:
        TEACHING REIMPLEMENTATION (python), pods in the made-up namespace:
          accounts-api-7d9-aaa   {'app.kubernetes.io/name': 'accounts-api', 'app.kubernetes.io/version': '1.0', 'tier': 'backend'}
          accounts-api-7d9-bbb   {'app.kubernetes.io/name': 'accounts-api', 'app.kubernetes.io/version': '1.1', 'tier': 'backend'}
          accounts-db-0          {'app.kubernetes.io/name': 'accounts-db', 'tier': 'database'}
          debug-shell            {'run': 'debug'}

        matchLabels name=accounts-api
            -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb']
        matchLabels name=accounts-api AND version=1.1
            -> ['accounts-api-7d9-bbb']
        matchLabels with a typo: name=account-api
            -> []
        expression tier In (backend, database)
            -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'accounts-db-0']
        expression tier NotIn (database)
            -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'debug-shell']
        expression tier Exists
            -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'accounts-db-0']
        expression tier DoesNotExist
            -> ['debug-shell']
        empty selector {}
            -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'accounts-db-0', 'debug-shell']
NOTES

#6. validate a good manifest and four broken ones offline against the real kubernetes schema.
# the good files
cd $T && for f in pod-accounts-api namespace-accounts-dev; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1; done
# the four broken files
cd $T && for f in bad-missing-selector bad-unknown-field bad-apiversion bad-unquoted-label; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | cut -c1-230; done
# what yaml does to some values
cd $T && python3 yaml_pitfalls.py
: <<'NOTES'
kubernetes-validate checks a file against the official api schema of one kubernetes version, here 1.34
strict mode rejects fields the schema does not know: without it a typo passes silently
a missing required field, an unknown field and a number where a string is needed are all caught
an old apiVersion gives a warning that no schema exists for it in that version
the validator cannot know a wrong image tag or a wrong port: only a cluster finds those
yaml_pitfalls.py shows why version: 1.0 becomes a number

try_it_out 1: the good files
    command:
        cd $T && for f in pod-accounts-api namespace-accounts-dev; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1; done
    output:
        INFO pod-accounts-api.yaml passed for resource pod/accounts-api-pod against version 1.34
        INFO namespace-accounts-dev.yaml passed for resource namespace/accounts-dev against version 1.34

try_it_out 2: the four broken files
    command:
        cd $T && for f in bad-missing-selector bad-unknown-field bad-apiversion bad-unquoted-label; do kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | cut -c1-230; done
    output:
        ERROR bad-missing-selector.yaml did not validate for resource deployment/demo against version 1.34: spec: 'selector' is a required property
        ERROR bad-unknown-field.yaml did not validate for resource deployment/demo against version 1.34: spec.template.spec.containers.0: Additional properties are not allowed ('replica' was unexpected)
        WARN bad-apiversion.yaml Couldn't find schema for kind Deployment with api version apps/v1beta1 for kubernetes version 1.34
        ERROR bad-unquoted-label.yaml did not validate for resource pod/demo against version 1.34: metadata.labels.app.kubernetes.io/version: 1.0 is not of type 'string', 'null'

try_it_out 3: what yaml does to some values
    command:
        cd $T && python3 yaml_pitfalls.py
    output:
        version: 1.0       -> 1.0        float
        version: "1.0"     -> '1.0'      str
        enabled: yes       -> True       bool
        enabled: "yes"     -> 'yes'      str
        port: 8000         -> 8000       int
        port: "8000"       -> '8000'     str
        zip: 08            -> '08'       str
NOTES

#7. read a kubeconfig file with the real loader and see the kubectl config commands.
# read the sample file
cd $T && python3 kubeconfig_demo.py
# what kubectl prints for the same file
kubectl config get-contexts; kubectl config current-context; kubectl config use-context company-prod
: <<'NOTES'
a kubeconfig has three lists, clusters, users and contexts, and one current-context line
a context is a cluster plus a user plus a default namespace
the official python client reads the file with the same rules as kubectl
the example file has made-up servers and tokens, never commit a real kubeconfig
the commands that need kubectl are printed as a labelled sample

try_it_out 1: read the sample file
    command:
        cd $T && python3 kubeconfig_demo.py
    output:
        contexts found:
          * name=kind-learn     cluster=kind-learn     user=kind-learn      namespace=accounts-dev
            name=company-prod   cluster=company-prod   user=ani-at-company  namespace=accounts-prod
        current context: kind-learn

try_it_out 2: what kubectl prints for the same file
    command:
        kubectl config get-contexts; kubectl config current-context; kubectl config use-context company-prod
    output (sample from the kubectl reference, https://kubernetes.io/docs/reference/kubectl/generated/kubectl_config/kubectl_config_get-contexts/, not run here):
        CURRENT   NAME           CLUSTER        AUTHINFO         NAMESPACE
        *         kind-learn     kind-learn     kind-learn       accounts-dev
                  company-prod   company-prod   ani-at-company   accounts-prod

        $ kubectl config current-context
        kind-learn

        $ kubectl config use-context company-prod
        Switched to context "company-prod".
NOTES

#8. create a kind cluster, apply the pod and port-forward to it, then ask the api what a field means.
# create the cluster
kind create cluster --name learn
# look at the node
kubectl get nodes
# apply the pod and open a tunnel
kubectl apply -f $T/pod-accounts-api.yaml; kubectl get pod accounts-api-pod -n accounts-dev -o wide; kubectl port-forward pod/accounts-api-pod 8080:8000 -n accounts-dev
# what kubectl explain prints
kubectl explain deployment.spec.strategy
# the same field offline, real, from the 1.34 schema
cd $T && python3 explain_schema.py Deployment.spec.strategy.rollingUpdate
: <<'NOTES'
this question needs a cluster, so every output is a labelled sample: run the commands on your own machine and compare
kind runs each node as a docker container and writes a context into your kubeconfig
kind load docker-image is the step people forget: the node cannot see images in your docker
apply answers created as soon as the object is stored, the pod is not running yet at that moment
the last step reads the same field offline from the real schema, and that part ran for real

try_it_out 1: create the cluster
    command:
        kind create cluster --name learn
    output (sample from the kind quick start, https://kind.sigs.k8s.io/docs/user/quick-start/, not run here):
        Creating cluster "learn" ...
         [ok] Ensuring node image (kindest/node:v1.34.0)
         [ok] Preparing nodes
         [ok] Writing configuration
         [ok] Starting control-plane
         [ok] Installing CNI
         [ok] Installing StorageClass
        Set kubectl context to "kind-learn"
        You can now use your cluster with:

        kubectl cluster-info --context kind-learn

        $ kind get clusters
        learn

try_it_out 2: look at the node
    command:
        kubectl get nodes
    output (sample from the kind quick start, https://kind.sigs.k8s.io/docs/user/quick-start/, not run here):
        NAME                  STATUS   ROLES           AGE   VERSION
        learn-control-plane   Ready    control-plane   62s   v1.34.0


try_it_out 3: apply the pod and open a tunnel
    command:
        kubectl apply -f $T/pod-accounts-api.yaml; kubectl get pod accounts-api-pod -n accounts-dev -o wide; kubectl port-forward pod/accounts-api-pod 8080:8000 -n accounts-dev
    output (sample from the Kubernetes port-forward task, https://kubernetes.io/docs/tasks/access-application-cluster/port-forward-access-application-cluster/, not run here):
        pod/accounts-api-pod created

        $ kubectl get pod accounts-api-pod -n accounts-dev -o wide
        NAME               READY   STATUS    RESTARTS   AGE   IP           NODE                  NOMINATED NODE   READINESS GATES
        accounts-api-pod   1/1     Running   0          14s   10.244.0.5   learn-control-plane   <none>           <none>

        $ kubectl port-forward pod/accounts-api-pod 8080:8000 -n accounts-dev
        Forwarding from 127.0.0.1:8080 -> 8000
        Forwarding from [::1]:8080 -> 8000

try_it_out 4: what kubectl explain prints
    command:
        kubectl explain deployment.spec.strategy
    output (sample from the kubectl reference, https://kubernetes.io/docs/reference/kubectl/generated/kubectl_explain/, not run here):
        GROUP:      apps
        KIND:       Deployment
        VERSION:    v1

        FIELD: strategy <DeploymentStrategy>

        DESCRIPTION:
            The deployment strategy to use to replace existing pods with new ones.

        FIELDS:
          rollingUpdate	<RollingUpdateDeployment>
            Rolling update config params. Present only if DeploymentStrategyType =
            RollingUpdate.

          type	<string>
            Type of deployment. Can be "Recreate" or "RollingUpdate". Default is
            RollingUpdate.

try_it_out 5: the same field offline, real, from the 1.34 schema
    command:
        cd $T && python3 explain_schema.py Deployment.spec.strategy.rollingUpdate
    output:
        KIND: Deployment   FIELD: spec.strategy.rollingUpdate   TYPE: object
        DESCRIPTION: Rolling update config params. Present only if DeploymentStrategyType = RollingUpdate.
        FIELDS:
          maxSurge                     <object>
          maxUnavailable               <object>
NOTES
