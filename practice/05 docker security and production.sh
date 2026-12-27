# 05 docker security and production: solved practice questions
# every question is small and runs on its own, with only docker and a shell
# run the whole file with: bash "05 docker security and production.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# the base image here is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same
# the multi-line blocks that start with : <<'NOTES' and end with NOTES are shell comments (a here-document given to the no-op command), the same job the triple-quote notes do in the python practice files
# a here-document is used instead of : ' so that the commands inside the blocks may hold apostrophes
# each question builds its own small folder under /tmp/d05p and uses names that start with d05p-, so this file stands alone
# the outputs were printed when each question was run for real, times, ids and counts will differ a little on your machine
# question 6 builds a base image from its image id as a digest, that works with the image store of the engine used here, on another engine use the digest that docker images --digests prints

#1. who am i inside the container, and what can that user read on a mounted host file?
# the three identities
docker run --rm pybase:2 id; docker run --rm --user 10001 pybase:2 id; docker run --rm --user 10001:10001 pybase:2 id
# make a private file on the host
mkdir -p /tmp/d05p/q1 && cd /tmp/d05p/q1 && echo private-text > private.txt && chmod 600 private.txt && ls -l private.txt | cut -c1-10
# read it as root and as 10001
docker run --rm -v /tmp/d05p/q1:/mnt/h:ro pybase:2 cat /mnt/h/private.txt; docker run --rm --user 10001:10001 -v /tmp/d05p/q1:/mnt/h:ro pybase:2 cat /mnt/h/private.txt 2>&1 | tail -1
# clean up
rm -rf /tmp/d05p/q1; echo cleaned
: <<'NOTES'
root inside a container is user 0, the same number as root on the host
--user 10001 gives a user number but group 0, because docker invents no group
--user 10001:10001 gives both numbers, the safer form
a mounted host file keeps its owner and mode, so root reads a mode 600 file and user 10001 does not
this is why a normal user is the first lock

try_it_out 1: the three identities
    command:
        docker run --rm pybase:2 id; docker run --rm --user 10001 pybase:2 id; docker run --rm --user 10001:10001 pybase:2 id
    output:
        uid=0(root) gid=0(root) groups=0(root)
        uid=10001 gid=0(root) groups=0(root)
        uid=10001 gid=10001 groups=10001

try_it_out 2: make a private file on the host
    command:
        mkdir -p /tmp/d05p/q1 && cd /tmp/d05p/q1 && echo private-text > private.txt && chmod 600 private.txt && ls -l private.txt | cut -c1-10
    output:
        -rw-------

try_it_out 3: read it as root and as 10001
    command:
        docker run --rm -v /tmp/d05p/q1:/mnt/h:ro pybase:2 cat /mnt/h/private.txt; docker run --rm --user 10001:10001 -v /tmp/d05p/q1:/mnt/h:ro pybase:2 cat /mnt/h/private.txt 2>&1 | tail -1
    output:
        private-text
        cat: /mnt/h/private.txt: Permission denied

try_it_out 4: clean up
    command:
        rm -rf /tmp/d05p/q1; echo cleaned
    output:
        cleaned
NOTES

#2. make the root file system read-only and give one place back with a tmpfs.
# a normal write, then a read-only one
W="open('/x', 'w'); print('write ok')"; docker run --rm pybase:2 python3 -c "$W"; docker run --rm --read-only pybase:2 python3 -c "$W" 2>&1 | tail -1
# a tmpfs gives /tmp back
docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=1m pybase:2 sh -c "python3 -c \"open('/tmp/x', 'w'); print('tmp write ok')\"; grep ' /tmp ' /proc/mounts"
# the size limit and noexec
docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=1m pybase:2 python3 -c "open('/tmp/big','wb').write(bytes(5000000))" 2>&1 | tail -1; docker run --rm --read-only --tmpfs /tmp:rw,noexec,size=1m pybase:2 sh -c 'cp /bin/sh /tmp/sh2; /tmp/sh2 -c true' 2>&1 | tail -1
: <<'NOTES'
--read-only mounts the root of the container read-only, even for root
--tmpfs gives an in-memory folder that is empty at each start
noexec stops programs from being started out of that folder, size= caps how much memory it can use
the third command writes 5 mb into a 1 mb tmpfs and fails with no space left
an app needs this list of places: find them with docker diff on a normal run

try_it_out 1: a normal write, then a read-only one
    command:
        W="open('/x', 'w'); print('write ok')"; docker run --rm pybase:2 python3 -c "$W"; docker run --rm --read-only pybase:2 python3 -c "$W" 2>&1 | tail -1
    output:
        write ok
        OSError: [Errno 30] Read-only file system: '/x'

try_it_out 2: a tmpfs gives /tmp back
    command:
        docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=1m pybase:2 sh -c "python3 -c \"open('/tmp/x', 'w'); print('tmp write ok')\"; grep ' /tmp ' /proc/mounts"
    output:
        tmp write ok
        tmpfs /tmp tmpfs rw,nosuid,nodev,noexec,relatime,size=1024k,mode=755 0 0

try_it_out 3: the size limit and noexec
    command:
        docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=1m pybase:2 python3 -c "open('/tmp/big','wb').write(bytes(5000000))" 2>&1 | tail -1; docker run --rm --read-only --tmpfs /tmp:rw,noexec,size=1m pybase:2 sh -c 'cp /bin/sh /tmp/sh2; /tmp/sh2 -c true' 2>&1 | tail -1
    output:
        OSError: [Errno 28] No space left on device
        sh: 1: /tmp/sh2: Permission denied
NOTES

#3. drop all capabilities and see which operations stop working.
# the masks
docker run --rm pybase:2 grep -E 'CapEff|CapBnd' /proc/self/status; docker run --rm --cap-drop ALL pybase:2 grep -E 'CapEff|CapBnd' /proc/self/status
# chown with and without the power
P="import os; os.chown('/tmp', 1, 1); print('chown ok')"; docker run --rm pybase:2 python3 -c "$P" 2>&1 | tail -1; docker run --rm --cap-drop ALL pybase:2 python3 -c "$P" 2>&1 | tail -1; docker run --rm --cap-drop ALL --cap-add CHOWN pybase:2 python3 -c "$P" 2>&1 | tail -1
# the no-new-privileges flag
docker run --rm pybase:2 grep NoNewPrivs /proc/self/status; docker run --rm --security-opt no-new-privileges pybase:2 grep NoNewPrivs /proc/self/status
: <<'NOTES'
a container gets 14 capabilities by default, shown as a hexadecimal mask in CapEff
--cap-drop ALL empties the mask
chown is one of the powers inside the default set, so it works for root by default and fails with none
no-new-privileges sets a kernel flag, NoNewPrivs 1, that stops a process from gaining rights later
drop all and add back only what you proved you need

try_it_out 1: the masks
    command:
        docker run --rm pybase:2 grep -E 'CapEff|CapBnd' /proc/self/status; docker run --rm --cap-drop ALL pybase:2 grep -E 'CapEff|CapBnd' /proc/self/status
    output:
        CapEff:	00000000a80425fb
        CapBnd:	00000000a80425fb
        CapEff:	0000000000000000
        CapBnd:	0000000000000000

try_it_out 2: chown with and without the power
    command:
        P="import os; os.chown('/tmp', 1, 1); print('chown ok')"; docker run --rm pybase:2 python3 -c "$P" 2>&1 | tail -1; docker run --rm --cap-drop ALL pybase:2 python3 -c "$P" 2>&1 | tail -1; docker run --rm --cap-drop ALL --cap-add CHOWN pybase:2 python3 -c "$P" 2>&1 | tail -1
    output:
        chown ok
        PermissionError: [Errno 1] Operation not permitted: '/tmp'
        chown ok

try_it_out 3: the no-new-privileges flag
    command:
        docker run --rm pybase:2 grep NoNewPrivs /proc/self/status; docker run --rm --security-opt no-new-privileges pybase:2 grep NoNewPrivs /proc/self/status
    output:
        NoNewPrivs:	0
        NoNewPrivs:	1
NOTES

#4. see what each limit does at its ceiling: memory kills, pids refuses.
# a memory kill
docker rm -f d05p-oom >/dev/null 2>&1; docker run --name d05p-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "b = b'x' * (200 * 1024 * 1024); print('allocated')"; echo exit code: $?; docker inspect d05p-oom --format 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}'; docker rm d05p-oom >/dev/null
# write the forking program
mkdir -p /tmp/d05p/q4 && cd /tmp/d05p/q4 && cat > forkers.py <<'EOF'
import os, time
n = 0
try:
    while n < 60:
        if os.fork() == 0:
            time.sleep(2)
            os._exit(0)
        n += 1
except OSError as error:
    print('refused after', n, 'children:', error)
EOF
ls forkers.py
# run it with a limit of 10 processes
docker run --rm --pids-limit 10 -v /tmp/d05p/q4:/p:ro pybase:2 python3 /p/forkers.py
# clean up
rm -rf /tmp/d05p/q4; echo cleaned
: <<'NOTES'
memory over the limit means the kernel kills the program, exit code 137, OOMKilled true, and no message
the program here builds a 200 mb string under a 50 mb limit
--memory-swap equal to --memory switches swap off so the kill is certain
the pids limit does not kill, it makes the next fork fail with an ordinary error the program can handle
the forking program is only ever run with a limit

try_it_out 1: a memory kill
    command:
        docker rm -f d05p-oom >/dev/null 2>&1; docker run --name d05p-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "b = b'x' * (200 * 1024 * 1024); print('allocated')"; echo exit code: $?; docker inspect d05p-oom --format 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}'; docker rm d05p-oom >/dev/null
    output:
        exit code: 137
        OOMKilled=true ExitCode=137

try_it_out 2: write the forking program
    command:
        mkdir -p /tmp/d05p/q4 && cd /tmp/d05p/q4 && cat > forkers.py <<'EOF'
        import os, time
        n = 0
        try:
            while n < 60:
                if os.fork() == 0:
                    time.sleep(2)
                    os._exit(0)
                n += 1
        except OSError as error:
            print('refused after', n, 'children:', error)
        EOF
        ls forkers.py
    output:
        forkers.py

try_it_out 3: run it with a limit of 10 processes
    command:
        docker run --rm --pids-limit 10 -v /tmp/d05p/q4:/p:ro pybase:2 python3 /p/forkers.py
    output:
        refused after 9 children: [Errno 11] Resource temporarily unavailable

try_it_out 4: clean up
    command:
        rm -rf /tmp/d05p/q4; echo cleaned
    output:
        cleaned
NOTES

#5. where does a secret leak into an image, and where does it not?
# make the three dockerfiles
mkdir -p /tmp/d05p/q5 && cd /tmp/d05p/q5 && cat > Dockerfile.env <<'EOF'
FROM pybase:2
ENV DB_PASSWORD=testpw-not-real
EOF
cat > Dockerfile.arg <<'EOF'
FROM pybase:2
ARG TOKEN
RUN python3 -c "import sys; print(len(sys.argv[1]))" $TOKEN
EOF
cat > Dockerfile.mount <<'EOF'
FROM pybase:2
RUN --mount=type=secret,id=tok python3 -c "print(len(open('/run/secrets/tok').read()))"
EOF
printf 'token-not-real-12345' > tok.txt
ls
# build the three
cd /tmp/d05p/q5 && docker build -q -f Dockerfile.env -t d05p-env:1 . >/dev/null && docker build -q -f Dockerfile.arg --build-arg TOKEN=token-not-real-12345 -t d05p-arg:1 . >/dev/null && docker build -q -f Dockerfile.mount --secret id=tok,src=tok.txt -t d05p-mount:1 . >/dev/null && echo built
# how many history lines hold the value
for n in env arg mount; do echo -n "$n: "; docker history --no-trunc --format '{{.CreatedBy}}' d05p-$n:1 | grep -c -E 'testpw-not-real|token-not-real-12345'; done
# the env value is also in the image settings
docker image inspect d05p-env:1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep DB_PASSWORD
# clean up
docker rmi d05p-env:1 d05p-arg:1 d05p-mount:1 >/dev/null; rm -rf /tmp/d05p/q5; echo cleaned
: <<'NOTES'
an ENV line and an ARG used by a RUN both stay in docker history
the made-up values here are testpw-not-real and token-not-real-12345
a build secret mount makes the secret a file for one RUN step only
grep -c counts the history lines that contain the value, 0 means no trace
the mount needs buildkit, on by default in current docker
the secret file is passed from the host with --secret id=tok,src=tok.txt

try_it_out 1: make the three dockerfiles
    command:
        mkdir -p /tmp/d05p/q5 && cd /tmp/d05p/q5 && cat > Dockerfile.env <<'EOF'
        FROM pybase:2
        ENV DB_PASSWORD=testpw-not-real
        EOF
        cat > Dockerfile.arg <<'EOF'
        FROM pybase:2
        ARG TOKEN
        RUN python3 -c "import sys; print(len(sys.argv[1]))" $TOKEN
        EOF
        cat > Dockerfile.mount <<'EOF'
        FROM pybase:2
        RUN --mount=type=secret,id=tok python3 -c "print(len(open('/run/secrets/tok').read()))"
        EOF
        printf 'token-not-real-12345' > tok.txt
        ls
    output:
        Dockerfile.arg
        Dockerfile.env
        Dockerfile.mount
        tok.txt

try_it_out 2: build the three
    command:
        cd /tmp/d05p/q5 && docker build -q -f Dockerfile.env -t d05p-env:1 . >/dev/null && docker build -q -f Dockerfile.arg --build-arg TOKEN=token-not-real-12345 -t d05p-arg:1 . >/dev/null && docker build -q -f Dockerfile.mount --secret id=tok,src=tok.txt -t d05p-mount:1 . >/dev/null && echo built
    output:
        built

try_it_out 3: how many history lines hold the value
    command:
        for n in env arg mount; do echo -n "$n: "; docker history --no-trunc --format '{{.CreatedBy}}' d05p-$n:1 | grep -c -E 'testpw-not-real|token-not-real-12345'; done
    output:
        env: 1
        arg: 2
        mount: 0

try_it_out 4: the env value is also in the image settings
    command:
        docker image inspect d05p-env:1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep DB_PASSWORD
    output:
        DB_PASSWORD=testpw-not-real

try_it_out 5: clean up
    command:
        docker rmi d05p-env:1 d05p-arg:1 d05p-mount:1 >/dev/null; rm -rf /tmp/d05p/q5; echo cleaned
    output:
        cleaned
NOTES

#6. a tag moves, a digest does not: rebuild three times and compare.
# release 1 of the base
mkdir -p /tmp/d05p/q6 && cd /tmp/d05p/q6 && ST=$(date +%s%N) && mkdir -p b1 b2 && printf "FROM pybase:2\nRUN echo release-1-$ST > /release.txt\n" > b1/Dockerfile && printf "FROM pybase:2\nRUN echo release-2-$ST > /release.txt\n" > b2/Dockerfile && docker build -q -t d05p-base:stable b1 >/dev/null && docker run --rm d05p-base:stable cat /release.txt | sed 's/-[0-9]*$//'
# note its digest and write two downstream dockerfiles
cd /tmp/d05p/q6 && D=$(docker image inspect d05p-base:stable --format '{{.Id}}') && echo "digest: ${D:0:19}..." && printf 'FROM d05p-base:stable\nCMD ["cat", "/release.txt"]\n' > by_tag.Dockerfile && printf "FROM d05p-base@$D\nCMD [\"cat\", \"/release.txt\"]\n" > by_digest.Dockerfile && docker build -q -f by_tag.Dockerfile -t d05p-down:tag1 . >/dev/null && docker build -q -f by_digest.Dockerfile -t d05p-down:dig1 . >/dev/null && echo built both
# the maintainer publishes release 2 under the same tag
cd /tmp/d05p/q6 && docker build -q -t d05p-base:stable b2 >/dev/null && docker run --rm d05p-base:stable cat /release.txt | sed 's/-[0-9]*$//'
# rebuild both downstream images
cd /tmp/d05p/q6 && docker build -q --no-cache -f by_tag.Dockerfile -t d05p-down:tag2 . >/dev/null && docker build -q --no-cache -f by_digest.Dockerfile -t d05p-down:dig2 . >/dev/null && echo -n 'by tag:    ' && docker run --rm d05p-down:tag2 | sed 's/-[0-9]*$//' && echo -n 'by digest: ' && docker run --rm d05p-down:dig2 | sed 's/-[0-9]*$//'
# clean up
docker rmi d05p-down:tag1 d05p-down:dig1 d05p-down:tag2 d05p-down:dig2 >/dev/null 2>&1; docker rmi d05p-base:stable >/dev/null 2>&1; rm -rf /tmp/d05p/q6; echo cleaned
: <<'NOTES'
the base image prints a release text that holds a unique stamp, so no cache from another run can fool it
the tag d05p-base:stable is built twice, release 1 and then release 2, under the same name
the downstream image built from the tag follows the move, the one built from the digest does not
here the digest is the image id of release 1, written FROM name@sha256:id
a pinned digest also stops automatic security fixes, so someone has to bump it on purpose

try_it_out 1: release 1 of the base
    command:
        mkdir -p /tmp/d05p/q6 && cd /tmp/d05p/q6 && ST=$(date +%s%N) && mkdir -p b1 b2 && printf "FROM pybase:2\nRUN echo release-1-$ST > /release.txt\n" > b1/Dockerfile && printf "FROM pybase:2\nRUN echo release-2-$ST > /release.txt\n" > b2/Dockerfile && docker build -q -t d05p-base:stable b1 >/dev/null && docker run --rm d05p-base:stable cat /release.txt | sed 's/-[0-9]*$//'
    output:
        release-1

try_it_out 2: note its digest and write two downstream dockerfiles
    command:
        cd /tmp/d05p/q6 && D=$(docker image inspect d05p-base:stable --format '{{.Id}}') && echo "digest: ${D:0:19}..." && printf 'FROM d05p-base:stable\nCMD ["cat", "/release.txt"]\n' > by_tag.Dockerfile && printf "FROM d05p-base@$D\nCMD [\"cat\", \"/release.txt\"]\n" > by_digest.Dockerfile && docker build -q -f by_tag.Dockerfile -t d05p-down:tag1 . >/dev/null && docker build -q -f by_digest.Dockerfile -t d05p-down:dig1 . >/dev/null && echo built both
    output:
        digest: sha256:800e6c3b7fd1...
        built both

try_it_out 3: the maintainer publishes release 2 under the same tag
    command:
        cd /tmp/d05p/q6 && docker build -q -t d05p-base:stable b2 >/dev/null && docker run --rm d05p-base:stable cat /release.txt | sed 's/-[0-9]*$//'
    output:
        release-2

try_it_out 4: rebuild both downstream images
    command:
        cd /tmp/d05p/q6 && docker build -q --no-cache -f by_tag.Dockerfile -t d05p-down:tag2 . >/dev/null && docker build -q --no-cache -f by_digest.Dockerfile -t d05p-down:dig2 . >/dev/null && echo -n 'by tag:    ' && docker run --rm d05p-down:tag2 | sed 's/-[0-9]*$//' && echo -n 'by digest: ' && docker run --rm d05p-down:dig2 | sed 's/-[0-9]*$//'
    output:
        by tag:    release-2
        by digest: release-1

try_it_out 5: clean up
    command:
        docker rmi d05p-down:tag1 d05p-down:dig1 d05p-down:tag2 d05p-down:dig2 >/dev/null 2>&1; docker rmi d05p-base:stable >/dev/null 2>&1; rm -rf /tmp/d05p/q6; echo cleaned
    output:
        cleaned
NOTES

#7. compare restart policies on a program that always fails.
# start three containers with three policies
for p in no on-failure:2 always; do docker rm -f d05p-rp-${p%%:*} >/dev/null 2>&1; docker run -d --name d05p-rp-${p%%:*} --restart $p pybase:2 sh -c 'sleep 1; exit 1' >/dev/null; done; sleep 10; echo started and waited 10 seconds
# what each one did
for n in no on-failure always; do docker inspect d05p-rp-$n --format "{{.HostConfig.RestartPolicy.Name}} {{.HostConfig.RestartPolicy.MaximumRetryCount}}: status={{.State.Status}} restarts={{.RestartCount}}"; done
# clean up
docker rm -f d05p-rp-no d05p-rp-on-failure d05p-rp-always >/dev/null; echo cleaned
: <<'NOTES'
the program sleeps one second and exits with code 1, so it always fails
no never restarts, on-failure:2 restarts twice and then gives up, always keeps restarting with a growing pause
the restart count is kept by docker and read with docker inspect
always would also restart a program that ends well, which suits servers and not one-time jobs
docker kill and docker stop are never restarted, only a real crash is, so do not test a policy with docker kill

try_it_out 1: start three containers with three policies
    command:
        for p in no on-failure:2 always; do docker rm -f d05p-rp-${p%%:*} >/dev/null 2>&1; docker run -d --name d05p-rp-${p%%:*} --restart $p pybase:2 sh -c 'sleep 1; exit 1' >/dev/null; done; sleep 10; echo started and waited 10 seconds
    output:
        started and waited 10 seconds

try_it_out 2: what each one did
    command:
        for n in no on-failure always; do docker inspect d05p-rp-$n --format "{{.HostConfig.RestartPolicy.Name}} {{.HostConfig.RestartPolicy.MaximumRetryCount}}: status={{.State.Status}} restarts={{.RestartCount}}"; done
    output:
        no 0: status=exited restarts=0
        on-failure 2: status=exited restarts=2
        always 0: status=restarting restarts=6

try_it_out 3: clean up
    command:
        docker rm -f d05p-rp-no d05p-rp-on-failure d05p-rp-always >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#8. the job of process 1: orphans and the stop signal, with and without --init.
# write the two helper programs
mkdir -p /tmp/d05p/q8 && cd /tmp/d05p/q8 && cat > orphans.py <<'EOF'
import os, time
for n in range(3):
    child = os.fork()
    if child == 0:
        if os.fork() == 0:
            time.sleep(1)
            os._exit(0)
        os._exit(0)
    os.waitpid(child, 0)
time.sleep(60)
EOF
cat > zcount.py <<'EOF'
import os
states = [open('/proc/' + p + '/stat').read().rsplit(')', 1)[1].split()[0] for p in os.listdir('/proc') if p.isdigit()]
print(states.count('Z'), 'zombie entries')
EOF
ls
# count zombies without and with --init
docker run -d --name d05p-z1 -v /tmp/d05p/q8:/p:ro pybase:2 python3 /p/orphans.py >/dev/null; docker run -d --name d05p-z2 --init -v /tmp/d05p/q8:/p:ro pybase:2 python3 /p/orphans.py >/dev/null; sleep 4; echo -n 'without --init: '; docker exec d05p-z1 python3 /p/zcount.py; echo -n 'with --init:    '; docker exec d05p-z2 python3 /p/zcount.py; docker rm -f d05p-z1 d05p-z2 >/dev/null
# time docker stop without and with --init
for f in '' '--init'; do docker run -d --name d05p-sg $f pybase:2 python3 -c 'import time; time.sleep(600)' >/dev/null; sleep 1; S=$(date +%s.%N); docker stop -t 3 d05p-sg >/dev/null; E=$(date +%s.%N); echo "flag [$f]: stop took $(python3 -c "print(round($E-$S,1))") s, exit code $(docker inspect d05p-sg --format '{{.State.ExitCode}}')"; docker rm d05p-sg >/dev/null; done
# clean up
rm -rf /tmp/d05p/q8; echo cleaned
: <<'NOTES'
a program that is process 1 must collect orphans and answer the stop signal
the orphan program makes three grandchildren that lose their parent, then waits
without --init the orphans stay as zombies (state Z) because python as process 1 never waits for strangers
a sleeper with no signal handler ignores docker stop, which waits the whole timeout and then kills it (137)
with --init the stop is quick and the exit code is 143, 128 plus the signal number 15
the stop timeout is shortened to 3 seconds here to keep the question quick

try_it_out 1: write the two helper programs
    command:
        mkdir -p /tmp/d05p/q8 && cd /tmp/d05p/q8 && cat > orphans.py <<'EOF'
        import os, time
        for n in range(3):
            child = os.fork()
            if child == 0:
                if os.fork() == 0:
                    time.sleep(1)
                    os._exit(0)
                os._exit(0)
            os.waitpid(child, 0)
        time.sleep(60)
        EOF
        cat > zcount.py <<'EOF'
        import os
        states = [open('/proc/' + p + '/stat').read().rsplit(')', 1)[1].split()[0] for p in os.listdir('/proc') if p.isdigit()]
        print(states.count('Z'), 'zombie entries')
        EOF
        ls
    output:
        orphans.py
        zcount.py

try_it_out 2: count zombies without and with --init
    command:
        docker run -d --name d05p-z1 -v /tmp/d05p/q8:/p:ro pybase:2 python3 /p/orphans.py >/dev/null; docker run -d --name d05p-z2 --init -v /tmp/d05p/q8:/p:ro pybase:2 python3 /p/orphans.py >/dev/null; sleep 4; echo -n 'without --init: '; docker exec d05p-z1 python3 /p/zcount.py; echo -n 'with --init:    '; docker exec d05p-z2 python3 /p/zcount.py; docker rm -f d05p-z1 d05p-z2 >/dev/null
    output:
        without --init: 3 zombie entries
        with --init:    0 zombie entries

try_it_out 3: time docker stop without and with --init
    command:
        for f in '' '--init'; do docker run -d --name d05p-sg $f pybase:2 python3 -c 'import time; time.sleep(600)' >/dev/null; sleep 1; S=$(date +%s.%N); docker stop -t 3 d05p-sg >/dev/null; E=$(date +%s.%N); echo "flag [$f]: stop took $(python3 -c "print(round($E-$S,1))") s, exit code $(docker inspect d05p-sg --format '{{.State.ExitCode}}')"; docker rm d05p-sg >/dev/null; done
    output:
        flag []: stop took 3.1 s, exit code 137
        flag [--init]: stop took 0.1 s, exit code 143

try_it_out 4: clean up
    command:
        rm -rf /tmp/d05p/q8; echo cleaned
    output:
        cleaned
NOTES
