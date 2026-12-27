# 10 services and ingress: solved practice questions
# every question is small and runs on its own, with a shell, python 3 and (questions 1, 6, 7) docker
# run the whole file with: bash "10 services and ingress.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# run it from the devops folder of the repo: the variable T below points at kubernetes/networking
# python tools: python3 -m venv v && v/bin/pip install kubernetes kubernetes-validate pyyaml, then activate it (the commands below use python3 and kubernetes-validate by name)
# the base image in the docker questions is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same
# there is no kubernetes cluster and no kubectl on the machine used to write this doc: every command that needs a cluster is printed as a labelled sample, never as a result
# the samples start with: output (sample from <source>, not run here)
# selector_demo.py, kubeproxy_sim.py, dns_names.py (the lookup part) and netpol_eval.py are teaching simulations: their output says so, it is not kubernetes output
# the docker questions imitate an idea with plain docker: containers on a network are not pods and a network alias is not a service
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# the outputs were printed when each question was run for real, ip addresses and counts will differ a little on your machine
T=kubernetes/networking

#1. imitate a service with docker: one name in front of two containers, then replace one.
# make the server script
rm -rf /tmp/p1 && mkdir -p /tmp/p1
cat > /tmp/p1/srv.py <<'EOF'
import http.server, os
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
EOF
docker network create d10p-net >/dev/null; echo ready
# start two members of the name
docker run -d --name d10p-a --network d10p-net --network-alias accounts-api -e WHO=api-a -v /tmp/p1:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker run -d --name d10p-b --network d10p-net --network-alias accounts-api -e WHO=api-b -v /tmp/p1:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; docker ps --filter name=^d10p- --format '{{.Names}}'
# ask the name
docker run --rm --network d10p-net pybase:2 python3 -c "import socket, urllib.request as u; print('name accounts-api ->', sorted(socket.gethostbyname_ex('accounts-api')[2])); print([u.urlopen('http://accounts-api:8000/').read().decode().split(' |')[0] for _ in range(6)])"
# remove one and start a replacement
docker rm -f d10p-a >/dev/null; docker run -d --name d10p-c --network d10p-net --network-alias accounts-api -e WHO=api-c -v /tmp/p1:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; docker run --rm --network d10p-net pybase:2 python3 -c "import socket, urllib.request as u; print('name accounts-api ->', sorted(socket.gethostbyname_ex('accounts-api')[2])); print([u.urlopen('http://accounts-api:8000/').read().decode().split(' |')[0] for _ in range(6)])"
# clean up
docker rm -f d10p-b d10p-c >/dev/null; docker network rm d10p-net >/dev/null; rm -rf /tmp/p1; echo cleaned
: <<'NOTES'
a pod ip is not stable, so programs call a name, in kubernetes a service gives it
docker imitates this with a network alias: two containers share the alias accounts-api
the client asks the docker dns for the name and gets both addresses, then calls it six times
the order of the answers is shuffled, so the replies are mixed and the counts differ on your machine
one container is removed and a new one joins under the same alias
docker may hand the freed address to the newcomer, so the list can look the same: the members still changed, the replies now come from api-c
the name keeps working while its members change, which is the whole reason for a service
this is an imitation: a real service has one virtual ip and kube-proxy picks the pod

try_it_out 1: make the server script
    command:
        rm -rf /tmp/p1 && mkdir -p /tmp/p1
        cat > /tmp/p1/srv.py <<'EOF'
        import http.server, os
        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
                self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
            def log_message(self, *a): pass
        http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
        EOF
        docker network create d10p-net >/dev/null; echo ready
    output:
        ready

try_it_out 2: start two members of the name
    command:
        docker run -d --name d10p-a --network d10p-net --network-alias accounts-api -e WHO=api-a -v /tmp/p1:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker run -d --name d10p-b --network d10p-net --network-alias accounts-api -e WHO=api-b -v /tmp/p1:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; docker ps --filter name=^d10p- --format '{{.Names}}'
    output:
        d10p-b
        d10p-a

try_it_out 3: ask the name
    command:
        docker run --rm --network d10p-net pybase:2 python3 -c "import socket, urllib.request as u; print('name accounts-api ->', sorted(socket.gethostbyname_ex('accounts-api')[2])); print([u.urlopen('http://accounts-api:8000/').read().decode().split(' |')[0] for _ in range(6)])"
    output:
        name accounts-api -> ['172.18.0.2', '172.18.0.3']
        ['hello from api-a', 'hello from api-b', 'hello from api-a', 'hello from api-a', 'hello from api-a', 'hello from api-b']

try_it_out 4: remove one and start a replacement
    command:
        docker rm -f d10p-a >/dev/null; docker run -d --name d10p-c --network d10p-net --network-alias accounts-api -e WHO=api-c -v /tmp/p1:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; docker run --rm --network d10p-net pybase:2 python3 -c "import socket, urllib.request as u; print('name accounts-api ->', sorted(socket.gethostbyname_ex('accounts-api')[2])); print([u.urlopen('http://accounts-api:8000/').read().decode().split(' |')[0] for _ in range(6)])"
    output:
        name accounts-api -> ['172.18.0.2', '172.18.0.3']
        ['hello from api-c', 'hello from api-b', 'hello from api-c', 'hello from api-c', 'hello from api-c', 'hello from api-b']

try_it_out 5: clean up
    command:
        docker rm -f d10p-b d10p-c >/dev/null; docker network rm d10p-net >/dev/null; rm -rf /tmp/p1; echo cleaned
    output:
        cleaned
NOTES

#2. read the selector of the real service and see which pods it picks.
# run the simulation
cd $T/tools && python3 selector_demo.py ../accounts-api-service.yaml
# the list in a real cluster
kubectl get endpointslices -l kubernetes.io/service-name=my-nginx
: <<'NOTES'
a service finds its pods by labels, not by name
selector_demo.py reads the selector from the real file accounts-api-service.yaml
it applies the matching rule to five made-up pods: only pods with all the selector pairs count
a pod that matches but is not ready is kept out of the list of endpoints
the last situation uses the wrong label and the list becomes empty, the classic reason for no endpoints
the script is a teaching simulation of the rule, it is not kubernetes
the sample at the end shows how the same list looks in a cluster

try_it_out 1: run the simulation
    command:
        cd $T/tools && python3 selector_demo.py ../accounts-api-service.yaml
    output:
        service selector read from the real manifest: {'app.kubernetes.io/name': 'accounts-api'}
        --- 1. three api pods, one not ready, a database pod, a pod in another namespace
          endpoints (receive traffic): ['10.244.1.11:8000', '10.244.2.7:8000']
          matched but not ready      : ['accounts-api-7d9-ccc']
        --- 2. the third pod passes its readiness probe
          endpoints (receive traffic): ['10.244.1.11:8000', '10.244.2.7:8000', '10.244.1.12:8000']
          matched but not ready      : -
        --- 3. the pods carry app=accounts-api instead of the name label (a typo-style mismatch)
          endpoints (receive traffic): <none>
          matched but not ready      : -

        --- matchExpressions (used by Deployments, NetworkPolicies, node affinity)
          {'tier': 'api'}                        -> True
          {'tier': 'db'}                         -> False
          {'tier': 'web', 'debug': 'true'}       -> False
          {'tier': 'web'}                        -> True

try_it_out 2: the list in a real cluster
    command:
        kubectl get endpointslices -l kubernetes.io/service-name=my-nginx
    output (sample from the Kubernetes tutorial Connecting Applications with Services, https://kubernetes.io/docs/tutorials/services/connect-applications-service/, not run here):
        NAME             ADDRESSTYPE   PORTS   ENDPOINTS               AGE
        my-nginx-7vzhx   IPv4          80      10.244.2.5,10.244.3.4   21s
NOTES

#3. check that the service, the policies and the ingress agree with the deployment of doc 09.
# run the cross check
python3 $T/tools/crosscheck_09.py $T kubernetes/basics/accounts-api-deployment.yaml
# a service in a cluster
kubectl get svc my-nginx
: <<'NOTES'
the check reads two real files: the deployment of doc 09 and the networking folder of doc 10
it takes the labels of the pod template, the ones the pods will carry
the service selector, each policy podSelector and the ingress backend are tested against them
allow-api-to-db says False for the api pods on purpose, it is written for the database pods
this proves the files agree with each other, it does not prove a cluster accepts them
the last step is a sample of what kubectl shows for a service once it is applied

try_it_out 1: run the cross check
    command:
        python3 $T/tools/crosscheck_09.py $T kubernetes/basics/accounts-api-deployment.yaml
    output:
        deployment accounts-api namespace accounts-dev
        pod template labels: {'app.kubernetes.io/name': 'accounts-api', 'app.kubernetes.io/part-of': 'accounts', 'app.kubernetes.io/version': '1.0'}
        container ports    : {'http': 8000}
        service accounts-api selects the pods : True | same namespace: True
        service targetPort 8000 is the container port: True
        deployment selector matches its own pod labels: True
        policy default-deny-ingress               selects the api pods: True
        policy allow-ingress-controller-to-api    selects the api pods: True
        policy allow-api-to-db                    selects the api pods: False
        ingress backend: service accounts-api port {'name': 'http'} -> exists: True

try_it_out 2: a service in a cluster
    command:
        kubectl get svc my-nginx
    output (sample from the Kubernetes tutorial Connecting Applications with Services, https://kubernetes.io/docs/tutorials/services/connect-applications-service/, not run here):
        NAME       TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
        my-nginx   ClusterIP   10.0.162.149   <none>        80/TCP    21s
NOTES

#4. validate every manifest of the folder offline, then break one on purpose.
# validate the files that doc 13 uses
cd $T && kubernetes-validate --strict -k 1.34 00-namespace.yaml accounts-api-service.yaml accounts-db-headless-service.yaml accounts-api-ingress.yaml networkpolicies.yaml 2>&1 | sed 's/^INFO //'
# break one and validate again
sed 's/targetPort/targetport/' $T/accounts-api-service.yaml > /tmp/d10p-bad.yaml; kubernetes-validate --strict -k 1.34 /tmp/d10p-bad.yaml 2>&1 | tail -2 | cut -c1-200; rm -f /tmp/d10p-bad.yaml
: <<'NOTES'
kubernetes-validate checks a file against the real api schema of one kubernetes version, here 1.34
--strict also rejects fields that do not exist, which the plain mode lets through
the broken copy has targetPort written as targetport
the check is offline: it cannot tell whether a selector matches any pod, that is question 3

try_it_out 1: validate the files that doc 13 uses
    command:
        cd $T && kubernetes-validate --strict -k 1.34 00-namespace.yaml accounts-api-service.yaml accounts-db-headless-service.yaml accounts-api-ingress.yaml networkpolicies.yaml 2>&1 | sed 's/^INFO //'
    output:
        00-namespace.yaml passed for resource namespace/accounts-dev against version 1.34
        accounts-api-service.yaml passed for resource service/accounts-api against version 1.34
        accounts-db-headless-service.yaml passed for resource service/accounts-db against version 1.34
        accounts-api-ingress.yaml passed for resource ingress/accounts-api against version 1.34
        networkpolicies.yaml passed for resource networkpolicy/default-deny-ingress against version 1.34
        networkpolicies.yaml passed for resource networkpolicy/allow-ingress-controller-to-api against version 1.34
        networkpolicies.yaml passed for resource networkpolicy/allow-api-to-db against version 1.34

try_it_out 2: break one and validate again
    command:
        sed 's/targetPort/targetport/' $T/accounts-api-service.yaml > /tmp/d10p-bad.yaml; kubernetes-validate --strict -k 1.34 /tmp/d10p-bad.yaml 2>&1 | tail -2 | cut -c1-200; rm -f /tmp/d10p-bad.yaml
    output:
        ERROR /tmp/d10p-bad.yaml did not validate for resource service/accounts-api against version 1.34: spec.ports.0: Additional properties are not allowed ('targetport' was unexpected)
NOTES

#5. build the dns names of a service and a pod, and watch the search list at work.
# run the name builder and the lookups
cd $T/tools && python3 dns_names.py
# the resolv.conf of a pod
cat /etc/resolv.conf
# the dns service of the cluster
kubectl get services kube-dns --namespace=kube-system
: <<'NOTES'
a service name is service.namespace.svc.cluster.local
a pod of a stateful set behind a headless service also gets its own name
inside a pod the resolver tries the short name with each search suffix first, because of ndots:5
dns_names.py is a teaching simulation of that rule with made-up addresses
the samples show the resolv.conf of a pod and the dns service of a cluster, from the documentation

try_it_out 1: run the name builder and the lookups
    command:
        cd $T/tools && python3 dns_names.py
    output:
        names built from parts:
          accounts-api.accounts-dev.svc.cluster.local
          accounts-db.accounts-prod.svc.cluster.local
          accounts-db-0.accounts-db.accounts-dev.svc.cluster.local

        lookup of 'accounts-api' from a pod in namespace 'accounts-dev' (ndots:5)
          try 1: accounts-api.accounts-dev.svc.cluster.local                  -> ['10.96.14.20']

        lookup of 'accounts-api.accounts-prod' from a pod in namespace 'accounts-dev' (ndots:5)
          try 1: accounts-api.accounts-prod.accounts-dev.svc.cluster.local    -> NXDOMAIN
          try 2: accounts-api.accounts-prod.svc.cluster.local                 -> ['10.96.77.3']

        lookup of 'accounts-db-0.accounts-db' from a pod in namespace 'accounts-dev' (ndots:5)
          try 1: accounts-db-0.accounts-db.accounts-dev.svc.cluster.local     -> ['10.244.2.9']

        lookup of 'api.payments.example.com' from a pod in namespace 'accounts-dev' (ndots:5)
          try 1: api.payments.example.com.accounts-dev.svc.cluster.local      -> NXDOMAIN
          try 2: api.payments.example.com.svc.cluster.local                   -> NXDOMAIN
          try 3: api.payments.example.com.cluster.local                       -> NXDOMAIN
          try 4: api.payments.example.com                                     -> ['203.0.113.80']

        lookup of 'accounts-api' from a pod in namespace 'accounts-prod' (ndots:5)
          try 1: accounts-api.accounts-prod.svc.cluster.local                 -> ['10.96.77.3']

try_it_out 2: the resolv.conf of a pod
    command:
        cat /etc/resolv.conf
    output (sample from the Kubernetes page DNS for Services and Pods, https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/, not run here):
        nameserver 10.32.0.10
        search <namespace>.svc.cluster.local svc.cluster.local cluster.local
        options ndots:5

try_it_out 3: the dns service of the cluster
    command:
        kubectl get services kube-dns --namespace=kube-system
    output (sample from the Kubernetes tutorial Connecting Applications with Services, https://kubernetes.io/docs/tutorials/services/connect-applications-service/, not run here):
        NAME       TYPE        CLUSTER-IP   EXTERNAL-IP   PORT(S)         AGE
        kube-dns   ClusterIP   10.0.0.10    <none>        53/UDP,53/TCP   8m
NOTES

#6. see how a virtual address becomes a pod: the kube-proxy rule chain and a real docker port mapping.
# run the simulation
cd $T/tools && python3 kubeproxy_sim.py | head -12
# a real port mapping
rm -rf /tmp/p6 && mkdir -p /tmp/p6
cat > /tmp/p6/srv.py <<'EOF'
import http.server, os
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
EOF
docker run -d --name d10p-pub -p 127.0.0.1:21050:8000 -e WHO=pub -v /tmp/p6:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; docker port d10p-pub; curl -s http://127.0.0.1:21050/hello; echo
# clean up
docker rm -f d10p-pub >/dev/null; rm -rf /tmp/p6; echo cleaned
: <<'NOTES'
kube-proxy in iptables mode writes one rule per endpoint, rule i fires with probability 1 over the rules left
the simulation prints those probabilities and spreads new connections, about a third each
docker does a similar translation for a published port: a nat rule sends the host port to the container
docker port shows the mapping and curl proves it works
the host port 21050 is inside the range of this doc, change it if it is busy on your machine

try_it_out 1: run the simulation
    command:
        cd $T/tools && python3 kubeproxy_sim.py | head -12
    output:
        probabilities written into the chain (as iptables --probability values):
          rule 1: jump to 10.244.1.11  with probability 0.33333
          rule 2: jump to 10.244.2.7   with probability 0.50000
          rule 3: jump to 10.244.1.12  with probability 1.00000   (no probability: last rule always matches)

        30000 new connections:
          10.244.1.11    9991   33.3 %
          10.244.2.7     9988   33.3 %
          10.244.1.12   10021   33.4 %

        ipvs-style round robin for 7 new connections:
          ['10.244.1.11', '10.244.2.7', '10.244.1.12', '10.244.1.11', '10.244.2.7', '10.244.1.12', '10.244.1.11']

try_it_out 2: a real port mapping
    command:
        rm -rf /tmp/p6 && mkdir -p /tmp/p6
        cat > /tmp/p6/srv.py <<'EOF'
        import http.server, os
        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
                self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
            def log_message(self, *a): pass
        http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
        EOF
        docker run -d --name d10p-pub -p 127.0.0.1:21050:8000 -e WHO=pub -v /tmp/p6:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; docker port d10p-pub; curl -s http://127.0.0.1:21050/hello; echo
    output:
        8000/tcp -> 127.0.0.1:21050
        hello from pub | path=/hello

try_it_out 3: clean up
    command:
        docker rm -f d10p-pub >/dev/null; rm -rf /tmp/p6; echo cleaned
    output:
        cleaned
NOTES

#7. keep a database away from the front: two docker networks, then the same idea as a network policy.
# make the files
rm -rf /tmp/p7 && mkdir -p /tmp/p7
cat > /tmp/p7/srv.py <<'EOF'
import http.server, os
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
EOF
cat > /tmp/p7/probe.py <<'EOF'
import socket, sys
target, port = sys.argv[1], int(sys.argv[2])
try:
    ip = socket.gethostbyname(target)
except OSError as e:
    print(f"{target}:{port} -> cannot even find the name ({e.__class__.__name__})"); sys.exit(1)
try:
    socket.create_connection((ip, port), timeout=2).close()
    print(f"{target}:{port} ({ip}) -> connected")
except OSError as e:
    print(f"{target}:{port} ({ip}) -> blocked or refused ({e.__class__.__name__})")
EOF
# build the networks and the two containers
docker network create d10p-front >/dev/null; docker network create d10p-back >/dev/null; docker run -d --name d10p-api --network d10p-front --network-alias accounts-api -e WHO=api -v /tmp/p7:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker network connect d10p-back d10p-api; docker run -d --name d10p-db --network d10p-back --network-alias accounts-db -e WHO=db -v /tmp/p7:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; echo started
# probe from the front network
for t in accounts-api accounts-db; do docker run --rm --network d10p-front -v /tmp/p7:/app:ro pybase:2 python3 /app/probe.py $t 8000; done
# probe from the back network
for t in accounts-api accounts-db; do docker run --rm --network d10p-back -v /tmp/p7:/app:ro pybase:2 python3 /app/probe.py $t 8000; done
# clean up
docker rm -f d10p-api d10p-db >/dev/null; docker network rm d10p-front d10p-back >/dev/null; rm -rf /tmp/p7; echo cleaned
# the same idea as policies
cd $T/tools && python3 netpol_eval.py ../networkpolicies.yaml | head -14
: <<'NOTES'
the api sits on both networks, the web side only on the front one, the database only on the back one
a probe on the front network cannot even find the name of the database: docker isolates by network
a probe on the back network finds the database but not the name accounts-api: the api joined that network without the alias, an alias belongs to one network only
the api container itself is on both networks, only its alias is on the front one
kubernetes does it with a network policy: the cluster is open by default, a default deny plus small allow rules close it
netpol_eval.py applies the rules of the real networkpolicies.yaml to made-up pods, a teaching simulation
a policy only works when the network plugin enforces it

try_it_out 1: make the files
    command:
        rm -rf /tmp/p7 && mkdir -p /tmp/p7
        cat > /tmp/p7/srv.py <<'EOF'
        import http.server, os
        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
                self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
            def log_message(self, *a): pass
        http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
        EOF
        cat > /tmp/p7/probe.py <<'EOF'
        import socket, sys
        target, port = sys.argv[1], int(sys.argv[2])
        try:
            ip = socket.gethostbyname(target)
        except OSError as e:
            print(f"{target}:{port} -> cannot even find the name ({e.__class__.__name__})"); sys.exit(1)
        try:
            socket.create_connection((ip, port), timeout=2).close()
            print(f"{target}:{port} ({ip}) -> connected")
        except OSError as e:
            print(f"{target}:{port} ({ip}) -> blocked or refused ({e.__class__.__name__})")
        EOF
    output:
        (no output)

try_it_out 2: build the networks and the two containers
    command:
        docker network create d10p-front >/dev/null; docker network create d10p-back >/dev/null; docker run -d --name d10p-api --network d10p-front --network-alias accounts-api -e WHO=api -v /tmp/p7:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker network connect d10p-back d10p-api; docker run -d --name d10p-db --network d10p-back --network-alias accounts-db -e WHO=db -v /tmp/p7:/app:ro pybase:2 python3 /app/srv.py >/dev/null; sleep 2; echo started
    output:
        started

try_it_out 3: probe from the front network
    command:
        for t in accounts-api accounts-db; do docker run --rm --network d10p-front -v /tmp/p7:/app:ro pybase:2 python3 /app/probe.py $t 8000; done
    output:
        accounts-api:8000 (172.18.0.2) -> connected
        accounts-db:8000 -> cannot even find the name (gaierror)

try_it_out 4: probe from the back network
    command:
        for t in accounts-api accounts-db; do docker run --rm --network d10p-back -v /tmp/p7:/app:ro pybase:2 python3 /app/probe.py $t 8000; done
    output:
        accounts-api:8000 -> cannot even find the name (gaierror)
        accounts-db:8000 (172.19.0.3) -> connected

try_it_out 5: clean up
    command:
        docker rm -f d10p-api d10p-db >/dev/null; docker network rm d10p-front d10p-back >/dev/null; rm -rf /tmp/p7; echo cleaned
    output:
        cleaned

try_it_out 6: the same idea as policies
    command:
        cd $T/tools && python3 netpol_eval.py ../networkpolicies.yaml | head -14
    output:
        --- all three policies applied
          ingress-nginx-controller   -> accounts-api-1 :8000  ALLOW  allowed by allow-ingress-controller-to-api
          ingress-nginx-controller   -> accounts-api-1 :22    DENY   selected by default-deny-ingress, allow-ingress-controller-to-api but no rule allows it
          accounts-api-1             -> accounts-db-0  :5432  ALLOW  allowed by allow-api-to-db
          ingress-nginx-controller   -> accounts-db-0  :5432  DENY   selected by default-deny-ingress, allow-api-to-db but no rule allows it
          toy-batch-xyz              -> accounts-api-1 :8000  DENY   selected by default-deny-ingress, allow-ingress-controller-to-api but no rule allows it
          toy-batch-xyz              -> accounts-db-0  :5432  DENY   selected by default-deny-ingress, allow-api-to-db but no rule allows it
          prod-accounts-api-1        -> accounts-db-0  :5432  DENY   selected by default-deny-ingress, allow-api-to-db but no rule allows it
          accounts-api-1             -> toy-batch-xyz  :80    DENY   selected by default-deny-ingress but no rule allows it
        --- only the two allow policies (no default deny)
          ingress-nginx-controller   -> accounts-api-1 :8000  ALLOW  allowed by allow-ingress-controller-to-api
          ingress-nginx-controller   -> accounts-api-1 :22    DENY   selected by allow-ingress-controller-to-api but no rule allows it
          accounts-api-1             -> accounts-db-0  :5432  ALLOW  allowed by allow-api-to-db
          ingress-nginx-controller   -> accounts-db-0  :5432  DENY   selected by allow-api-to-db but no rule allows it
        Traceback (most recent call last):
          File "/home/claude/work/series/out/devops/kubernetes/networking/tools/netpol_eval.py", line 55, in <module>
            run("only the two allow policies (no default deny)", [p for p in policies if p["metadata"]["name"] != "default-deny-ingress"])
            ~~~^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
          File "/home/claude/work/series/out/devops/kubernetes/networking/tools/netpol_eval.py", line 53, in run
            print(f"  {s:26} -> {d:15}:{port:<5} {'ALLOW' if ok else 'DENY ':5}  {why}")
            ~~~~~^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
        BrokenPipeError: [Errno 32] Broken pipe
NOTES

#8. route by host and path like an ingress: a tiny stand-in router in front of two services.
# make the files
rm -rf /tmp/p8 && mkdir -p /tmp/p8
cat > /tmp/p8/srv.py <<'EOF'
import http.server, os
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
EOF
cat > /tmp/p8/rules.json <<'EOF'
{"spec": {"rules": [{"host": "accounts.example.test", "http": {"paths": [
  {"path": "/api", "pathType": "Prefix", "backend": {"service": {"name": "accounts-api", "port": {"number": 8000}}}},
  {"path": "/", "pathType": "Prefix", "backend": {"service": {"name": "web", "port": {"number": 8000}}}}]}}]}}
EOF
docker network create d10p-net >/dev/null; echo ready
# start the two services and the router
docker run -d --name d10p-api --network d10p-net --network-alias accounts-api -e WHO=accounts-api -v /tmp/p8:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker run -d --name d10p-web --network d10p-net --network-alias web -e WHO=web -v /tmp/p8:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker run -d --name d10p-router --network d10p-net -p 127.0.0.1:21051:8080 -v "$PWD/$T/tools/mini_ingress.py:/m.py:ro" -v /tmp/p8/rules.json:/rules.json:ro pybase:2 python3 /m.py /rules.json >/dev/null; sleep 2; echo started
# call it
for p in / /api/accounts/7 /apiary /api; do echo "GET $p -> $(curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21051$p)"; done; echo "other host -> $(curl -s -H 'Host: other.example.test' http://127.0.0.1:21051/)"
# clean up
docker rm -f d10p-api d10p-web d10p-router >/dev/null; docker network rm d10p-net >/dev/null; rm -rf /tmp/p8; echo cleaned
: <<'NOTES'
an ingress is a set of rules, an ingress controller is the program that applies them
mini_ingress.py is a stand-in that reads the rules (as json) and routes by host and path
path /api with type Prefix matches /api and /api/x but not /apiary, because whole path elements are compared
the longest matching path wins, and a host with no rule gets a 404 from the default backend
the router publishes host port 21051, curl sends the Host header by hand because accounts.example.test is not a real name
this is not nginx and not a real controller, it only shows the decisions a controller makes

try_it_out 1: make the files
    command:
        rm -rf /tmp/p8 && mkdir -p /tmp/p8
        cat > /tmp/p8/srv.py <<'EOF'
        import http.server, os
        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                b = ("hello from %s | path=%s" % (os.environ["WHO"], self.path)).encode()
                self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
            def log_message(self, *a): pass
        http.server.ThreadingHTTPServer(("0.0.0.0", 8000), H).serve_forever()
        EOF
        cat > /tmp/p8/rules.json <<'EOF'
        {"spec": {"rules": [{"host": "accounts.example.test", "http": {"paths": [
          {"path": "/api", "pathType": "Prefix", "backend": {"service": {"name": "accounts-api", "port": {"number": 8000}}}},
          {"path": "/", "pathType": "Prefix", "backend": {"service": {"name": "web", "port": {"number": 8000}}}}]}}]}}
        EOF
        docker network create d10p-net >/dev/null; echo ready
    output:
        ready

try_it_out 2: start the two services and the router
    command:
        docker run -d --name d10p-api --network d10p-net --network-alias accounts-api -e WHO=accounts-api -v /tmp/p8:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker run -d --name d10p-web --network d10p-net --network-alias web -e WHO=web -v /tmp/p8:/app:ro pybase:2 python3 /app/srv.py >/dev/null; docker run -d --name d10p-router --network d10p-net -p 127.0.0.1:21051:8080 -v "$PWD/$T/tools/mini_ingress.py:/m.py:ro" -v /tmp/p8/rules.json:/rules.json:ro pybase:2 python3 /m.py /rules.json >/dev/null; sleep 2; echo started
    output:
        started

try_it_out 3: call it
    command:
        for p in / /api/accounts/7 /apiary /api; do echo "GET $p -> $(curl -s -H 'Host: accounts.example.test' http://127.0.0.1:21051$p)"; done; echo "other host -> $(curl -s -H 'Host: other.example.test' http://127.0.0.1:21051/)"
    output:
        GET / -> hello from web | path=/
        GET /api/accounts/7 -> hello from accounts-api | path=/api/accounts/7
        GET /apiary -> hello from web | path=/apiary
        GET /api -> hello from accounts-api | path=/api
        other host -> 404 no rule for this host and path (the default backend answers)

try_it_out 4: clean up
    command:
        docker rm -f d10p-api d10p-web d10p-router >/dev/null; docker network rm d10p-net >/dev/null; rm -rf /tmp/p8; echo cleaned
    output:
        cleaned
NOTES
