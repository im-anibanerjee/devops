# 16 config secrets and storage: solved practice questions
# every question is small and runs on its own, with a shell, python 3 and (questions 1, 2, 4, 5, 7, 8) docker
# run the whole file with: bash "16 config secrets and storage.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows
# run it from the devops folder of the repo: the variable T below points at kubernetes/config
# python tools: python3 -m venv v && v/bin/pip install kubernetes kubernetes-validate pyyaml cryptography croniter, then activate it (the commands below use python3 and kubernetes-validate by name)
# the base image in the docker questions is pybase:2, and the database image is pgbase:1: stand-ins built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written and postgres:16 wherever pgbase:1 is written; the database commands are the same
# there is no kubernetes cluster and no kubectl on the machine used to write this doc: every command that needs a cluster is printed as a labelled sample, never as a result
# the samples start with: output (sample from <source>, not run here)
# pvc_binding_sim.py, statefulset_sim.py and job_sim.py are teaching simulations: their output says so, it is not kubernetes output
# the docker questions imitate an idea with plain docker: a bind mount is not a configmap volume and a container is not a pod
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# all passwords and keys here are made up (testpw-not-real), none is a real credential
# the outputs were printed when each question was run for real, times and addresses will differ a little on your machine
T=kubernetes/config

#1. change an environment file and a mounted file while the program runs, and see which one follows.
# make the folder, the two config files and the program
rm -rf /tmp/p1 && mkdir -p /tmp/p1/conf
cat > /tmp/p1/show.py <<'EOF'
import os, time
for i in range(4):
    print(f"[{i}] env GREETING={os.environ.get('GREETING')!r} file={open('/etc/app/app.conf').read().strip()!r}", flush=True)
    time.sleep(1)
EOF
cd /tmp/p1 && echo GREETING=hello-v1 > app.env && echo color=blue > conf/app.conf && cat app.env conf/app.conf
# start the container, edit both files while it runs, read the log
cd /tmp/p1 && docker run -d --name d11p-cfg --env-file app.env -v $PWD/conf:/etc/app:ro -v $PWD/show.py:/show.py:ro pybase:2 python3 /show.py >/dev/null; sleep 1.5; echo GREETING=hello-v2 > app.env; echo color=green > conf/app.conf; sleep 4; docker logs d11p-cfg
# clean up
docker rm -f d11p-cfg >/dev/null; rm -rf /tmp/p1; echo cleaned
: <<'NOTES'
a configmap can reach a pod as environment variables or as files, docker has the same two paths
--env-file copies the values into the process when it starts, nobody can change them from outside
a bind-mounted folder shows the host files live, like a configmap volume that the kubelet refreshes
the program prints one env value and one file value every second, four times
the early lines show the old values, then the file value changes to green and the env value stays hello-v1
to see a new env value the container has to be restarted, in kubernetes that is a rollout
the edit happens about one and a half seconds after the start, so the line where the change appears can differ on your machine

try_it_out 1: make the folder, the two config files and the program
    command:
        rm -rf /tmp/p1 && mkdir -p /tmp/p1/conf
        cat > /tmp/p1/show.py <<'EOF'
        import os, time
        for i in range(4):
            print(f"[{i}] env GREETING={os.environ.get('GREETING')!r} file={open('/etc/app/app.conf').read().strip()!r}", flush=True)
            time.sleep(1)
        EOF
        cd /tmp/p1 && echo GREETING=hello-v1 > app.env && echo color=blue > conf/app.conf && cat app.env conf/app.conf
    output:
        GREETING=hello-v1
        color=blue

try_it_out 2: start the container, edit both files while it runs, read the log
    command:
        cd /tmp/p1 && docker run -d --name d11p-cfg --env-file app.env -v $PWD/conf:/etc/app:ro -v $PWD/show.py:/show.py:ro pybase:2 python3 /show.py >/dev/null; sleep 1.5; echo GREETING=hello-v2 > app.env; echo color=green > conf/app.conf; sleep 4; docker logs d11p-cfg
    output:
        [0] env GREETING='hello-v1' file='color=blue'
        [1] env GREETING='hello-v1' file='color=blue'
        [2] env GREETING='hello-v1' file='color=green'
        [3] env GREETING='hello-v1' file='color=green'

try_it_out 3: clean up
    command:
        docker rm -f d11p-cfg >/dev/null; rm -rf /tmp/p1; echo cleaned
    output:
        cleaned
NOTES

#2. mount one file instead of a folder, edit it two ways, and see the update stop.
# make the files
rm -rf /tmp/p2 && mkdir -p /tmp/p2/conf
cat > /tmp/p2/show1.py <<'EOF'
import time
for i in range(4):
    print(f"[{i}] /etc/app.conf={open('/etc/app.conf').read().strip()!r}", flush=True)
    time.sleep(1)
EOF
cd /tmp/p2 && echo color=blue > single.conf && ls -i single.conf
# start, edit in place, then replace the file
cd /tmp/p2 && docker run -d --name d11p-one -v $PWD/single.conf:/etc/app.conf:ro -v $PWD/show1.py:/show.py:ro pybase:2 python3 /show.py >/dev/null; sleep 1.5; echo color=green > single.conf; sleep 1; printf 'color=red\n' > new.conf && mv new.conf single.conf; ls -i single.conf; echo "host now has: $(cat single.conf)"; sleep 2.5; docker logs d11p-one
# clean up
docker rm -f d11p-one >/dev/null; rm -rf /tmp/p2; echo cleaned
: <<'NOTES'
a configmap key mounted through subpath is a single-file mount, and it is never refreshed
the same thing happens in docker when one file is bind-mounted
echo > file rewrites the same file in place: the container sees it
writing a new file and moving it over the old name makes a different file with the same name
ls -i prints the inode number, the identity of the file: it changes after the move
the container keeps pointing at the old file, so it never sees red
editors and sed -i work like the move, so this surprises people

try_it_out 1: make the files
    command:
        rm -rf /tmp/p2 && mkdir -p /tmp/p2/conf
        cat > /tmp/p2/show1.py <<'EOF'
        import time
        for i in range(4):
            print(f"[{i}] /etc/app.conf={open('/etc/app.conf').read().strip()!r}", flush=True)
            time.sleep(1)
        EOF
        cd /tmp/p2 && echo color=blue > single.conf && ls -i single.conf
    output:
        1442754 single.conf

try_it_out 2: start, edit in place, then replace the file
    command:
        cd /tmp/p2 && docker run -d --name d11p-one -v $PWD/single.conf:/etc/app.conf:ro -v $PWD/show1.py:/show.py:ro pybase:2 python3 /show.py >/dev/null; sleep 1.5; echo color=green > single.conf; sleep 1; printf 'color=red\n' > new.conf && mv new.conf single.conf; ls -i single.conf; echo "host now has: $(cat single.conf)"; sleep 2.5; docker logs d11p-one
    output:
        1442719 single.conf
        host now has: color=red
        [0] /etc/app.conf='color=blue'
        [1] /etc/app.conf='color=blue'
        [2] /etc/app.conf='color=green'
        [3] /etc/app.conf='color=green'

try_it_out 3: clean up
    command:
        docker rm -f d11p-one >/dev/null; rm -rf /tmp/p2; echo cleaned
    output:
        cleaned
NOTES

#3. show that base64 is not encryption, and what real encryption looks like.
# encode and decode on the command line
echo -n testpw-not-real | base64; echo dGVzdHB3LW5vdC1yZWFs | base64 --decode; echo; echo testpw-not-real | base64
# the python demo
python3 $T/tools/secret_demo.py
# read a secret back from a cluster
kubectl get secret db-user-pass -o jsonpath='{.data}'; echo 'UyFCXCpkJHpEc2I9' | base64 --decode
: <<'NOTES'
base64 is a way of writing bytes as text, it has no key, anyone can reverse it
echo adds a newline, echo -n does not, and the two give different base64: a classic password bug
secret_demo.py does the same in python, builds the secret object the api server would hold, and then encrypts with a key
decrypting with the wrong key fails, with the right key it works: that is the difference
the last step is a sample of how a secret is read back with kubectl
the password is the made-up testpw-not-real

try_it_out 1: encode and decode on the command line
    command:
        echo -n testpw-not-real | base64; echo dGVzdHB3LW5vdC1yZWFs | base64 --decode; echo; echo testpw-not-real | base64
    output:
        dGVzdHB3LW5vdC1yZWFs
        testpw-not-real
        dGVzdHB3LW5vdC1yZWFsCg==

try_it_out 2: the python demo
    command:
        python3 $T/tools/secret_demo.py
    output:
        1. base64 is a reversible re-spelling, no key involved
           'testpw-not-real'    -> 'dGVzdHB3LW5vdC1yZWFs'     -> back: 'testpw-not-real'
           'admin'              -> 'YWRtaW4='                 -> back: 'admin'
           the kubernetes.io docs example value, decoded with no key at all:
            b'S!B\\*d$zDsb=' b'admin'

        2. the trailing newline trap (echo adds one, echo -n does not)
           echo  'testpw-not-real'    -> dGVzdHB3LW5vdC1yZWFsCg==
           echo -n 'testpw-not-real'  -> dGVzdHB3LW5vdC1yZWFs

        3. stringData against data: the API server turns stringData into base64 data
        {
          "apiVersion": "v1",
          "data": {
            "POSTGRES_PASSWORD": "dGVzdHB3LW5vdC1yZWFs"
          },
          "kind": "Secret",
          "metadata": {
            "name": "accounts-db-credentials",
            "namespace": "accounts-dev"
          },
          "type": "Opaque"
        }

        4. real encryption is different: it needs a key, and without the key the text is useless
           ciphertext (first 40 chars): gAAAAABrMTVNvAN6swOaevRWYBqJAbkhBcyvJjKk...
           decrypt with the wrong key -> InvalidToken
           decrypt with the right key -> testpw-not-real

try_it_out 3: read a secret back from a cluster
    command:
        kubectl get secret db-user-pass -o jsonpath='{.data}'; echo 'UyFCXCpkJHpEc2I9' | base64 --decode
    output (sample from the Kubernetes page Managing Secrets using kubectl, https://kubernetes.io/docs/tasks/configmap-secret/managing-secret-using-kubectl/, not run here):
        { "password": "UyFCXCpkJHpEc2I9", "username": "YWRtaW4=" }
        S!B\*d$zDsb=
NOTES

#4. keep a secret in memory only: a tmpfs mount instead of a disk folder.
# make the check program
rm -rf /tmp/p4 && mkdir -p /tmp/p4/conf
cat > /tmp/p4/tmpfs_check.py <<'EOF'
import os
open("/run/secrets/db_password", "w").write("testpw-not-real")
for line in open("/proc/mounts"):
    if "/run/secrets" in line or line.split()[1] == "/":
        print(line.strip()[:110])
print("file:", open("/run/secrets/db_password").read())
EOF
# run it with a tmpfs mount
docker run --rm --tmpfs /run/secrets:size=1m,mode=0700 -v /tmp/p4/tmpfs_check.py:/t.py:ro pybase:2 python3 /t.py | cut -c1-110
# no disk volume was made
docker volume ls --filter name=^d11p-
# clean up
rm -rf /tmp/p4; echo cleaned
: <<'NOTES'
a secret volume in a pod is meant to be a memory-backed folder, docker has --tmpfs for the same shape
the program writes a made-up password into /run/secrets and prints the mount lines it finds
the first line is the container root file system, a layered disk
the second line is tmpfs, memory only, at most 1 mb, readable only by its owner (mode=700), nothing can be run from it (noexec)
docker volume ls shows no volume was made: nothing was written to a disk
when the container ends the memory is released

try_it_out 1: make the check program
    command:
        rm -rf /tmp/p4 && mkdir -p /tmp/p4/conf
        cat > /tmp/p4/tmpfs_check.py <<'EOF'
        import os
        open("/run/secrets/db_password", "w").write("testpw-not-real")
        for line in open("/proc/mounts"):
            if "/run/secrets" in line or line.split()[1] == "/":
                print(line.strip()[:110])
        print("file:", open("/run/secrets/db_password").read())
        EOF
    output:
        (no output)

try_it_out 2: run it with a tmpfs mount
    command:
        docker run --rm --tmpfs /run/secrets:size=1m,mode=0700 -v /tmp/p4/tmpfs_check.py:/t.py:ro pybase:2 python3 /t.py | cut -c1-110
    output:
        overlay / overlay rw,relatime,lowerdir=/var/lib/docker/containerd/daemon/io.containerd.snapshotter.v1.overlayf
        tmpfs /run/secrets tmpfs rw,nosuid,nodev,noexec,relatime,size=1024k,mode=700 0 0
        file: testpw-not-real

try_it_out 3: no disk volume was made
    command:
        docker volume ls --filter name=^d11p-
    output:
        DRIVER    VOLUME NAME

try_it_out 4: clean up
    command:
        rm -rf /tmp/p4; echo cleaned
    output:
        cleaned
NOTES

#5. share a folder between two containers, make it read-only for one, and see it outlive them.
# create the volume and write a file
docker volume create d11p-scratch >/dev/null; docker run --rm -v d11p-scratch:/scratch pybase:2 python3 -c "open('/scratch/hello.txt','w').write('written by writer')"; echo written
# read it through a read-only mount and try to write
docker run --rm -v d11p-scratch:/scratch:ro pybase:2 python3 -c "print(open('/scratch/hello.txt').read())"; docker run --rm -v d11p-scratch:/scratch:ro pybase:2 python3 -c "open('/scratch/x','w')" 2>&1 | tail -1
# no container is left, the volume is
docker ps -a --filter name=^d11p- --format '{{.Names}}'; docker volume ls --filter name=^d11p- --format '{{.Name}}'
# the memory-backed variant
docker run --rm --tmpfs /scratch:size=8m pybase:2 python3 -c "print([l.split()[2] for l in open('/proc/mounts') if l.split()[1]=='/scratch'])"
# clean up
docker volume rm d11p-scratch >/dev/null; echo cleaned
: <<'NOTES'
an emptydir is a folder shared by the containers of one pod and deleted with the pod
a docker named volume is the nearest thing: two containers mount the same volume
the second mount has :ro, like readOnly: true, and a write through it fails with errno 30
after both containers are gone the volume and its file are still there: this is closer to a persistent volume than to an emptydir
--tmpfs is the shape of emptydir with medium Memory: the mount type says tmpfs

try_it_out 1: create the volume and write a file
    command:
        docker volume create d11p-scratch >/dev/null; docker run --rm -v d11p-scratch:/scratch pybase:2 python3 -c "open('/scratch/hello.txt','w').write('written by writer')"; echo written
    output:
        written

try_it_out 2: read it through a read-only mount and try to write
    command:
        docker run --rm -v d11p-scratch:/scratch:ro pybase:2 python3 -c "print(open('/scratch/hello.txt').read())"; docker run --rm -v d11p-scratch:/scratch:ro pybase:2 python3 -c "open('/scratch/x','w')" 2>&1 | tail -1
    output:
        written by writer
        OSError: [Errno 30] Read-only file system: '/scratch/x'

try_it_out 3: no container is left, the volume is
    command:
        docker ps -a --filter name=^d11p- --format '{{.Names}}'; docker volume ls --filter name=^d11p- --format '{{.Name}}'
    output:
        d11p-scratch

try_it_out 4: the memory-backed variant
    command:
        docker run --rm --tmpfs /scratch:size=8m pybase:2 python3 -c "print([l.split()[2] for l in open('/proc/mounts') if l.split()[1]=='/scratch'])"
    output:
        ['tmpfs']

try_it_out 5: clean up
    command:
        docker volume rm d11p-scratch >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#6. validate the storage manifests, bind a claim to a volume on paper, and read the real listings.
# validate the three storage files
cd $T/volumes && kubernetes-validate --strict -k 1.34 emptydir-two-containers.yaml pv-and-pvc.yaml storageclass-example.yaml 2>&1 | sed 's/^INFO //'
# break the claim and validate again
sed 's/accessModes/accessmodes/' $T/volumes/pv-and-pvc.yaml > /tmp/d11p-bad.yaml; kubernetes-validate --strict -k 1.34 /tmp/d11p-bad.yaml 2>&1 | sed 's/^INFO //' | cut -c1-210; rm -f /tmp/d11p-bad.yaml
# bind on paper
python3 $T/tools/pvc_binding_sim.py $T/volumes/pv-and-pvc.yaml
# the listings of a cluster
kubectl get pvc task-pv-claim; kubectl get pv task-pv-volume
: <<'NOTES'
kubernetes-validate checks each file against the real api schema of one version, here 1.34, with --strict
sed misspells every accessModes in the file, so the volume and the claim are rejected in strict mode while the pod still passes
pvc_binding_sim.py applies the documented binding rules to the real volume and claim: same class, big enough, modes covered, smallest fit wins
it is a teaching simulation, it prints candidates, the winner, what Retain does after the claim is deleted, and a claim that stays Pending
a persistent volume has no namespace, a claim has one
the last step is a sample of the listings a cluster prints

try_it_out 1: validate the three storage files
    command:
        cd $T/volumes && kubernetes-validate --strict -k 1.34 emptydir-two-containers.yaml pv-and-pvc.yaml storageclass-example.yaml 2>&1 | sed 's/^INFO //'
    output:
        emptydir-two-containers.yaml passed for resource pod/shared-scratch against version 1.34
        pv-and-pvc.yaml passed for resource persistentvolume/pv-demo-1gi against version 1.34
        pv-and-pvc.yaml passed for resource persistentvolumeclaim/pvc-demo against version 1.34
        pv-and-pvc.yaml passed for resource pod/pvc-user against version 1.34
        storageclass-example.yaml passed for resource storageclass/fast-example against version 1.34

try_it_out 2: break the claim and validate again
    command:
        sed 's/accessModes/accessmodes/' $T/volumes/pv-and-pvc.yaml > /tmp/d11p-bad.yaml; kubernetes-validate --strict -k 1.34 /tmp/d11p-bad.yaml 2>&1 | sed 's/^INFO //' | cut -c1-210; rm -f /tmp/d11p-bad.yaml
    output:
        ERROR /tmp/d11p-bad.yaml did not validate for resource persistentvolume/pv-demo-1gi against version 1.34: spec: Additional properties are not allowed ('accessmodes' was unexpected)
        ERROR /tmp/d11p-bad.yaml did not validate for resource persistentvolumeclaim/pvc-demo against version 1.34: spec: Additional properties are not allowed ('accessmodes' was unexpected)
        /tmp/d11p-bad.yaml passed for resource pod/pvc-user against version 1.34

try_it_out 3: bind on paper
    command:
        python3 $T/tools/pvc_binding_sim.py $T/volumes/pv-and-pvc.yaml
    output:
        claim pvc-demo: needs 500 Mi, ['ReadWriteOnce'], class 'manual'
           pv-demo-1gi        1024 Mi  manual  -> candidate
           pv-tiny             100 Mi  manual  -> too small
           pv-big-fast        5120 Mi  fast    -> class differs
           pv-5gi-manual      5120 Mi  manual  -> candidate
           result: Bound to pv-demo-1gi (smallest candidate)

        claim deleted -> volume pv-demo-1gi reclaim policy is Retain: the volume is kept with its data, status Released, nobody can claim it until an admin cleans it

        claim too-big: needs 20480 Mi, ['ReadWriteMany'], class 'manual'
           pv-demo-1gi        1024 Mi  manual  -> taken
           pv-tiny             100 Mi  manual  -> too small
           pv-big-fast        5120 Mi  fast    -> class differs
           pv-5gi-manual      5120 Mi  manual  -> too small
           result: Pending (no volume fits, and class has no provisioner)

try_it_out 4: the listings of a cluster
    command:
        kubectl get pvc task-pv-claim; kubectl get pv task-pv-volume
    output (sample from the Kubernetes task Configure a Pod to Use a PersistentVolume for Storage, https://kubernetes.io/docs/tasks/configure-pod-container/configure-persistent-volume-storage/, not run here):
        NAME            STATUS    VOLUME           CAPACITY   ACCESSMODES   STORAGECLASS   AGE
        task-pv-claim   Bound     task-pv-volume   10Gi       RWO           manual         30s

        NAME             CAPACITY   ACCESSMODES   RECLAIMPOLICY   STATUS    CLAIM                   STORAGECLASS   REASON    AGE
        task-pv-volume   10Gi       RWO           Retain          Bound     default/task-pv-claim   manual                   2m
NOTES

#7. replace a database container and keep the data: same name, same disk; then give it a different disk.
# start the first database and write a row
docker run -d --name d11p-db-0 --hostname d11p-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -e PGDATA=/var/lib/postgresql/data/pgdata -v d11p-data-0:/var/lib/postgresql/data pgbase:1 >/dev/null; for i in $(seq 1 30); do docker exec d11p-db-0 /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "create table notes(id int, body text); insert into notes values (1, 'written before the pod was replaced')"; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "select id, body from notes"
# replace it: same name, same host name, same volume
docker rm -f d11p-db-0 >/dev/null; docker run -d --name d11p-db-0 --hostname d11p-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -e PGDATA=/var/lib/postgresql/data/pgdata -v d11p-data-0:/var/lib/postgresql/data pgbase:1 >/dev/null; for i in $(seq 1 30); do docker exec d11p-db-0 /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; docker exec d11p-db-0 hostname; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "select id, body from notes"
# replace it again with a different volume
docker rm -f d11p-db-0 >/dev/null; docker run -d --name d11p-db-0 --hostname d11p-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -e PGDATA=/var/lib/postgresql/data/pgdata -v d11p-data-other:/var/lib/postgresql/data pgbase:1 >/dev/null; for i in $(seq 1 30); do docker exec d11p-db-0 /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "select id, body from notes" 2>&1 | head -1
# clean up
docker rm -f d11p-db-0 >/dev/null; docker volume rm d11p-data-0 d11p-data-other >/dev/null; echo cleaned
# do the files agree
python3 $T/tools/crosscheck_app.py $T kubernetes/networking ../../shared/accounts-ctx 2>&1 | head -30
# names and order as a simulation
python3 $T/tools/statefulset_sim.py $T/accounts-db-statefulset.yaml | head -14
# the pods of a statefulset in a cluster
kubectl get pods -l app=nginx
: <<'NOTES'
a statefulset gives each pod a fixed name and its own claim, so a replacement finds its data again
docker imitates it with a fixed container name, host name and named volume, using the database image
PGDATA points at a sub-folder of the mount because a real disk holds a lost+found folder and the database refuses a non-empty directory
step 1 writes one row, step 2 replaces the container with the same volume and reads the row, step 3 uses a different volume and the table does not exist
step 4 checks the real files agree: settings reach the real settings class of the api, the statefulset matches the headless service of doc 14
step 5 is the ordering and naming rules as a teaching simulation on the real statefulset file
the last step is a sample of what kubectl shows

try_it_out 1: start the first database and write a row
    command:
        docker run -d --name d11p-db-0 --hostname d11p-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -e PGDATA=/var/lib/postgresql/data/pgdata -v d11p-data-0:/var/lib/postgresql/data pgbase:1 >/dev/null; for i in $(seq 1 30); do docker exec d11p-db-0 /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "create table notes(id int, body text); insert into notes values (1, 'written before the pod was replaced')"; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "select id, body from notes"
    output:
        CREATE TABLE
        INSERT 0 1
        1|written before the pod was replaced

try_it_out 2: replace it: same name, same host name, same volume
    command:
        docker rm -f d11p-db-0 >/dev/null; docker run -d --name d11p-db-0 --hostname d11p-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -e PGDATA=/var/lib/postgresql/data/pgdata -v d11p-data-0:/var/lib/postgresql/data pgbase:1 >/dev/null; for i in $(seq 1 30); do docker exec d11p-db-0 /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; docker exec d11p-db-0 hostname; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "select id, body from notes"
    output:
        d11p-db-0
        1|written before the pod was replaced

try_it_out 3: replace it again with a different volume
    command:
        docker rm -f d11p-db-0 >/dev/null; docker run -d --name d11p-db-0 --hostname d11p-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -e PGDATA=/var/lib/postgresql/data/pgdata -v d11p-data-other:/var/lib/postgresql/data pgbase:1 >/dev/null; for i in $(seq 1 30); do docker exec d11p-db-0 /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; docker exec -e PGPASSWORD=testpw-not-real d11p-db-0 psql -h 127.0.0.1 -U accounts -d accounts -tA -c "select id, body from notes" 2>&1 | head -1
    output:
        ERROR:  relation "notes" does not exist

try_it_out 4: clean up
    command:
        docker rm -f d11p-db-0 >/dev/null; docker volume rm d11p-data-0 d11p-data-other >/dev/null; echo cleaned
    output:
        cleaned

try_it_out 5: do the files agree
    command:
        python3 $T/tools/crosscheck_app.py $T kubernetes/networking ../../shared/accounts-ctx 2>&1 | head -30
    output:
        ConfigMap accounts-api-config keys: ['ACCESS_TOKEN_EXPIRE_MINUTES', 'ALGORITHM', 'WEBHOOK_MAX_ATTEMPTS', 'WEBHOOK_RETRY_BASE_SECONDS', 'WEBHOOK_TOLERANCE_SECONDS']
        Secret    accounts-api-secrets keys: ['DATABASE_URL', 'SECRET_KEY', 'VALID_API_KEY', 'WEBHOOK_SECRET']

        the real Settings class, filled only from those two files:
          ACCESS_TOKEN_EXPIRE_MINUTES  -> int    30
          ALGORITHM                    -> str    'HS256'
          WEBHOOK_MAX_ATTEMPTS         -> int    5
          WEBHOOK_RETRY_BASE_SECONDS   -> float  2.0
          WEBHOOK_TOLERANCE_SECONDS    -> int    300
          DATABASE_URL                 -> str    <hidden>
          SECRET_KEY                   -> str    <hidden>
          VALID_API_KEY                -> str    <hidden>
          WEBHOOK_SECRET               -> str    <hidden>
          every key is a real field of Settings: True

        StatefulSet accounts-db against the headless Service accounts-db
          serviceName equals the Service name : True
          Service is headless (clusterIP None): True
          Service selector matches Pod labels : True
          Service targetPort = container port : True (5432)
          claim name of Pod 0                 : data-accounts-db-0
          host in DATABASE_URL is the Service : True
          DATABASE_URL user/db = ConfigMap    : True

try_it_out 6: names and order as a simulation
    command:
        python3 $T/tools/statefulset_sim.py $T/accounts-db-statefulset.yaml | head -14
    output:
        statefulset accounts-db, governing service accounts-db, claim template data, policy OrderedReady
        t=  0s  claim data-accounts-db-0 created (new)
        t=  0s  pod accounts-db-0 starting (needs its claim)
        t= 20s  pod accounts-db-0 Ready   dns name accounts-db-0.accounts-db.accounts-dev.svc.cluster.local
        t= 20s  claim data-accounts-db-1 created (new)
        t= 20s  pod accounts-db-1 starting (needs its claim and accounts-db-0 Ready)
        t= 40s  pod accounts-db-1 Ready   dns name accounts-db-1.accounts-db.accounts-dev.svc.cluster.local
        t= 40s  claim data-accounts-db-2 created (new)
        t= 40s  pod accounts-db-2 starting (needs its claim and accounts-db-1 Ready)
        t= 60s  pod accounts-db-2 Ready   dns name accounts-db-2.accounts-db.accounts-dev.svc.cluster.local

        pods: ['accounts-db-0', 'accounts-db-1', 'accounts-db-2']   claims: ['data-accounts-db-0', 'data-accounts-db-1', 'data-accounts-db-2']

        pod accounts-db-1 is deleted by hand (a node died); the controller makes a new one with the SAME name:

try_it_out 7: the pods of a statefulset in a cluster
    command:
        kubectl get pods -l app=nginx
    output (sample from the Kubernetes tutorial StatefulSet Basics (search excerpt, the page body did not load), https://kubernetes.io/docs/tutorials/stateful-application/basic-stateful-set/, not run here):
        NAME      READY     STATUS    RESTARTS   AGE
        web-0     1/1       Running   0          1m
        web-1     1/1       Running   0          1m
NOTES

#8. count retries like a job, read a cron schedule, and see what the schema check cannot catch.
# make the script
rm -rf /tmp/p8 && mkdir -p /tmp/p8/conf
cat > /tmp/p8/flaky.py <<'EOF'
import os, sys
p = "/state/count"
n = int(open(p).read()) + 1 if os.path.exists(p) else 1
open(p, "w").write(str(n))
if n < int(sys.argv[1]):
    print(f"attempt {n}: failing on purpose"); sys.exit(1)
print(f"attempt {n}: the work is done"); sys.exit(0)
EOF
# succeeds on the third attempt with 3 retries allowed
docker run -d --name d11p-job --restart on-failure:3 -v d11p-state:/state -v /tmp/p8/flaky.py:/flaky.py:ro pybase:2 python3 /flaky.py 3 >/dev/null; sleep 6; docker logs d11p-job; docker inspect -f 'status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}' d11p-job
# needs 9 attempts but only 3 retries are allowed
docker rm -f d11p-job >/dev/null; docker volume rm d11p-state >/dev/null; docker run -d --name d11p-job --restart on-failure:3 -v d11p-state:/state -v /tmp/p8/flaky.py:/flaky.py:ro pybase:2 python3 /flaky.py 9 >/dev/null; sleep 6; docker logs d11p-job; docker inspect -f 'status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}' d11p-job
# clean up
docker rm -f d11p-job >/dev/null; docker volume rm d11p-state >/dev/null; rm -rf /tmp/p8; echo cleaned
# the counting rule as a simulation
python3 $T/tools/job_sim.py $T/jobs/job-toy.yaml $T/jobs/cronjob-recurring-bills.yaml
# the schedule of the real cronjob
python3 $T/tools/cron_next_runs.py $T/jobs/cronjob-recurring-bills.yaml
# restartPolicy Always passes the schema check
sed 's/OnFailure/Always/' $T/jobs/job-toy.yaml > /tmp/d11p-job.yaml; kubernetes-validate --strict -k 1.34 /tmp/d11p-job.yaml 2>&1 | sed 's/^INFO //'; rm -f /tmp/d11p-job.yaml
: <<'NOTES'
a job retries a failing pod until it succeeds or the failures pass backoffLimit
docker --restart on-failure:N is the same idea: N retries, so N + 1 attempts in all
flaky.py counts its attempts in a file on a volume and fails until the attempt number you give it
with 3 it succeeds on attempt 3, with 9 and a budget of 3 retries it stops after 4 attempts with exit 1
job_sim.py is a teaching simulation of the counting rule and the three concurrencyPolicy values, read from the real files
cron_next_runs.py uses the real croniter library to list the next runs of the schedule in the real cronjob file, from a fixed now
the last step shows restartPolicy Always passes the schema check although a job rejects it when applied: the schema only knows it is a string

try_it_out 1: make the script
    command:
        rm -rf /tmp/p8 && mkdir -p /tmp/p8/conf
        cat > /tmp/p8/flaky.py <<'EOF'
        import os, sys
        p = "/state/count"
        n = int(open(p).read()) + 1 if os.path.exists(p) else 1
        open(p, "w").write(str(n))
        if n < int(sys.argv[1]):
            print(f"attempt {n}: failing on purpose"); sys.exit(1)
        print(f"attempt {n}: the work is done"); sys.exit(0)
        EOF
    output:
        (no output)

try_it_out 2: succeeds on the third attempt with 3 retries allowed
    command:
        docker run -d --name d11p-job --restart on-failure:3 -v d11p-state:/state -v /tmp/p8/flaky.py:/flaky.py:ro pybase:2 python3 /flaky.py 3 >/dev/null; sleep 6; docker logs d11p-job; docker inspect -f 'status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}' d11p-job
    output:
        attempt 1: failing on purpose
        attempt 2: failing on purpose
        attempt 3: the work is done
        status=exited exit=0 restarts=2

try_it_out 3: needs 9 attempts but only 3 retries are allowed
    command:
        docker rm -f d11p-job >/dev/null; docker volume rm d11p-state >/dev/null; docker run -d --name d11p-job --restart on-failure:3 -v d11p-state:/state -v /tmp/p8/flaky.py:/flaky.py:ro pybase:2 python3 /flaky.py 9 >/dev/null; sleep 6; docker logs d11p-job; docker inspect -f 'status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}' d11p-job
    output:
        attempt 1: failing on purpose
        attempt 2: failing on purpose
        attempt 3: failing on purpose
        attempt 4: failing on purpose
        status=exited exit=1 restarts=3

try_it_out 4: clean up
    command:
        docker rm -f d11p-job >/dev/null; docker volume rm d11p-state >/dev/null; rm -rf /tmp/p8; echo cleaned
    output:
        cleaned

try_it_out 5: the counting rule as a simulation
    command:
        python3 $T/tools/job_sim.py $T/jobs/job-toy.yaml $T/jobs/cronjob-recurring-bills.yaml
    output:
        job toy-batch: completions=3 parallelism=1 backoffLimit=4 restartPolicy=OnFailure
        run 1: every pod succeeds
          attempt 1: Succeeded
          attempt 2: Succeeded
          attempt 3: Succeeded
          3 of 3 completions reached: the Job is Complete (failed attempts along the way: 0)
        run 2: pod 2 fails once
          attempt 1: Succeeded
          attempt 2: Failed
          attempt 3: Succeeded
          attempt 4: Succeeded
          3 of 3 completions reached: the Job is Complete (failed attempts along the way: 1)
        run 3: every pod fails
          attempt 1: Failed
          attempt 2: Failed
          attempt 3: Failed
          attempt 4: Failed
          attempt 5: Failed
          failures 5 > backoffLimit 4: the Job is marked Failed, no more attempts

        cronjob recurring-bills: schedule '0 6 * * *' concurrencyPolicy=Forbid
        a run is still going (a slow day) when the next tick arrives:
          Allow    -> start the new Job too: two run at once
          Forbid   -> skip the new tick: the old Job keeps going   <- the manifest's choice
          Replace  -> cancel the old Job and start the new one

try_it_out 6: the schedule of the real cronjob
    command:
        python3 $T/tools/cron_next_runs.py $T/jobs/cronjob-recurring-bills.yaml
    output:
        schedule from the manifest: '0 6 * * *'  timeZone: Etc/UTC
          minute        = 0
          hour          = 6
          day of month  = *
          month         = *
          day of week   = *
        pretend now is 2026-12-27 07:30 UTC - the next five runs:
           Mon 2026-12-28 06:00 UTC
           Tue 2026-12-29 06:00 UTC
           Wed 2026-12-30 06:00 UTC
           Thu 2026-12-31 06:00 UTC
           Fri 2027-01-01 06:00 UTC
        '*/15 * * * *'   next two: ['Sun 12-27 07:45', 'Sun 12-27 08:00']
        '0 0 1 * *'      next two: ['Fri 01-01 00:00', 'Mon 02-01 00:00']
        '30 6 * * 1-5'   next two: ['Mon 12-28 06:30', 'Tue 12-29 06:30']

try_it_out 7: restartPolicy Always passes the schema check
    command:
        sed 's/OnFailure/Always/' $T/jobs/job-toy.yaml > /tmp/d11p-job.yaml; kubernetes-validate --strict -k 1.34 /tmp/d11p-job.yaml 2>&1 | sed 's/^INFO //'; rm -f /tmp/d11p-job.yaml
    output:
        /tmp/d11p-job.yaml passed for resource job/toy-batch against version 1.34
NOTES
