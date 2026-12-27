# 01 docker fundamentals: solved practice questions
# every question is small and runs on its own, with only docker and a shell
# run the whole file with: bash "01 docker fundamentals.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# the base image here is pybase:1, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:1 is written, the commands are the same
# the multi-line blocks that start with : ' are shell comments, the same job the triple-quote notes do in the python practice files
# apostrophes are avoided inside those blocks so that the quotes stay balanced
# images app-one:1 and app-two:1 come from the two dockerfiles in doc 01 section 6, question 8 builds its own so this file stands alone

#1. run a container that prints a message and removes itself, then prove it is gone.
# run it
docker run --rm --name q1 pybase:1 echo "hello from q1"
# is any container named q1 left
docker ps -a --filter name=^q1$ -q | wc -l
: '
--rm removes the container as soon as its program ends
without --rm the stopped container stays in docker ps -a until you remove it
docker ps -a lists stopped containers too, -q prints only ids, wc -l counts them

try_it_out 1: run it
    command:
        docker run --rm --name q1 pybase:1 echo "hello from q1"
    output:
        hello from q1

try_it_out 2: is any container named q1 left
    command:
        docker ps -a --filter name=^q1$ -q | wc -l
    output:
        0
'

#2. start a web server container in the background, reach it from the host on port 8080, read its log, then clean up.
# start it
docker run -d --name q2 -p 8080:8000 pybase:1 python3 -m http.server 8000 | cut -c1-12
# call it from the host
sleep 2; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8080/
# read its log
docker logs q2
# stop and remove it
docker stop -t 1 q2; docker rm q2
: '
-d runs it in the background and prints the container id
-p 8080:8000 means host port 8080 goes to container port 8000, host side first
the server inside listens on 8000, the host reaches it on 8080
stop -t 1 waits one second for a polite exit, then kills, because a plain python server ignores sigterm as process 1 (section 9)

try_it_out 1: start it
    command:
        docker run -d --name q2 -p 8080:8000 pybase:1 python3 -m http.server 8000 | cut -c1-12
    output:
        0adfa6b45479

try_it_out 2: call it from the host
    command:
        sleep 2; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8080/
    output:
        200

try_it_out 3: read its log
    command:
        docker logs q2
    output:
        172.17.0.1 - - [27/Dec/2026 11:06:01] "GET / HTTP/1.1" 200 -

try_it_out 4: stop and remove it
    command:
        docker stop -t 1 q2; docker rm q2
    output:
        q2
        q2
'

#3. find the number the host gives to a container's first process, and compare it with the number the container sees.
# start a container
docker run -d --name q3 pybase:1 sleep 300 | cut -c1-12
# the host number
HOSTPID=$(docker inspect -f "{{.State.Pid}}" q3); echo "host number: $HOSTPID"; ps -o pid,ppid,comm -p $HOSTPID
# the container number
docker exec q3 ps -o pid,ppid,comm
# clean up
docker rm -f q3
: '
docker inspect with .State.Pid gives the host number
inside the container the same program is process 1
both are the same process, the pid namespace only changes the number it is called

try_it_out 1: start a container
    command:
        docker run -d --name q3 pybase:1 sleep 300 | cut -c1-12
    output:
        1fdc0561e336

try_it_out 2: the host number
    command:
        HOSTPID=$(docker inspect -f "{{.State.Pid}}" q3); echo "host number: $HOSTPID"; ps -o pid,ppid,comm -p $HOSTPID
    output:
        host number: 2606
          PID  PPID COMMAND
         2606  2582 sleep

try_it_out 3: the container number
    command:
        docker exec q3 ps -o pid,ppid,comm
    output:
            PID    PPID COMMAND
              1       0 sleep
              7       0 ps

try_it_out 4: clean up
    command:
        docker rm -f q3
    output:
        q3
'

#4. give a container a 32 mb memory limit, make it try to use 100 mb, and read the proof that the kernel killed it.
# run the greedy program
docker run --name q4 --memory=32m --memory-swap=32m pybase:1 python3 -c "x = bytearray(100*1024*1024)"; echo "exit code: $?"
# what docker recorded
docker inspect -f "OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}" q4
# clean up
docker rm q4
: '
--memory=32m sets the cgroup limit
--memory-swap=32m forbids swap, so the extra memory cannot hide on disk
the process is killed with signal 9, which shows as exit code 137 (128 + 9)
OOMKilled=true is docker saying the kernel stopped it for using too much memory

try_it_out 1: run the greedy program
    command:
        docker run --name q4 --memory=32m --memory-swap=32m pybase:1 python3 -c "x = bytearray(100*1024*1024)"; echo "exit code: $?"
    output:
        exit code: 137

try_it_out 2: what docker recorded
    command:
        docker inspect -f "OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}" q4
    output:
        OOMKilled=true ExitCode=137

try_it_out 3: clean up
    command:
        docker rm q4
    output:
        q4
'

#5. give one image three names, prove it is still one image, remove one name and prove the image survives.
# add three names
docker tag app-one:1 q5/app:1.0; docker tag app-one:1 q5/app:1; docker tag app-one:1 q5/app:latest
# list them
docker images q5/app --format "table {{.Repository}}\t{{.Tag}}\t{{.ID}}"
# remove one name
docker rmi q5/app:1.0
# the others still run it
docker run --rm q5/app:latest
# clean up
docker rmi q5/app:1 q5/app:latest
: '
docker tag adds a name, it copies nothing
the same image id on every row means one image
docker rmi on one name only untags it while other names still point at the image
the image is deleted only when its last name is removed and no container uses it

try_it_out 1: add three names
    command:
        docker tag app-one:1 q5/app:1.0; docker tag app-one:1 q5/app:1; docker tag app-one:1 q5/app:latest
    output:
        (no output)

try_it_out 2: list them
    command:
        docker images q5/app --format "table {{.Repository}}\t{{.Tag}}\t{{.ID}}"
    output:
        REPOSITORY   TAG       IMAGE ID
        q5/app       1         cf78f3320844
        q5/app       1.0       cf78f3320844
        q5/app       latest    cf78f3320844

try_it_out 3: remove one name
    command:
        docker rmi q5/app:1.0
    output:
        Untagged: q5/app:1.0

try_it_out 4: the others still run it
    command:
        docker run --rm q5/app:latest
    output:
        app one

try_it_out 5: clean up
    command:
        docker rmi q5/app:1 q5/app:latest
    output:
        Untagged: q5/app:1
        Untagged: q5/app:latest
'

#6. write a file inside a running container, see it listed as a change, copy it out to the host, remove the container, and show the copy survives.
# start and write
docker run -d --name q6 pybase:1 sleep 300 | cut -c1-12; docker exec q6 sh -c "echo quarterly report > /tmp/report.txt"
# what changed
docker diff q6
# copy it out and remove the container
docker cp q6:/tmp/report.txt /tmp/q6_report.txt; docker rm -f q6
# the copy is still on the host
cat /tmp/q6_report.txt
: '
a file written in a container lives in its writable layer
docker diff lists the change, A means added
docker cp copies between the host and a container in either direction
removing the container deletes the writable layer, the copy on the host stays

try_it_out 1: start and write
    command:
        docker run -d --name q6 pybase:1 sleep 300 | cut -c1-12; docker exec q6 sh -c "echo quarterly report > /tmp/report.txt"
    output:
        be01bd523b47

try_it_out 2: what changed
    command:
        docker diff q6
    output:
        C /tmp
        A /tmp/report.txt

try_it_out 3: copy it out and remove the container
    command:
        docker cp q6:/tmp/report.txt /tmp/q6_report.txt; docker rm -f q6
    output:
        q6

try_it_out 4: the copy is still on the host
    command:
        cat /tmp/q6_report.txt
    output:
        quarterly report
'

#7. measure how long docker stop takes for a program that handles sigterm and for one that does not, and shorten the wait.
# a program that ignores sigterm
docker run -d --name q7a pybase:1 python3 -c "import time; time.sleep(600)" >/dev/null; s=$(date +%s); docker stop q7a >/dev/null; e=$(date +%s); echo "took about $((e - s)) seconds"; docker inspect -f "exit code: {{.State.ExitCode}}" q7a
# a program that handles it
docker run -d --name q7b pybase:1 python3 -c "import signal,time,sys; signal.signal(signal.SIGTERM, lambda s,f: sys.exit(0)); time.sleep(600)" >/dev/null; sleep 1; s=$(date +%s); docker stop q7b >/dev/null; e=$(date +%s); echo "took about $((e - s)) seconds"; docker inspect -f "exit code: {{.State.ExitCode}}" q7b
# a shorter wait
docker run -d --name q7c pybase:1 python3 -c "import time; time.sleep(600)" >/dev/null; s=$(date +%s); docker stop -t 2 q7c >/dev/null; e=$(date +%s); echo "took about $((e - s)) seconds"
# clean up
docker rm q7a q7b q7c
: '
docker stop sends sigterm, waits 10 seconds, then sends sigkill
a program that handles sigterm exits at once with its own exit code
the first process of a container gets no default action for signals it does not handle, so sigterm is ignored and the 10 seconds run out
stop -t 2 changes the 10 seconds to 2
exit code 137 means it was killed, 0 means it left by itself

try_it_out 1: a program that ignores sigterm
    command:
        docker run -d --name q7a pybase:1 python3 -c "import time; time.sleep(600)" >/dev/null; s=$(date +%s); docker stop q7a >/dev/null; e=$(date +%s); echo "took about $((e - s)) seconds"; docker inspect -f "exit code: {{.State.ExitCode}}" q7a
    output:
        took about 10 seconds
        exit code: 137

try_it_out 2: a program that handles it
    command:
        docker run -d --name q7b pybase:1 python3 -c "import signal,time,sys; signal.signal(signal.SIGTERM, lambda s,f: sys.exit(0)); time.sleep(600)" >/dev/null; sleep 1; s=$(date +%s); docker stop q7b >/dev/null; e=$(date +%s); echo "took about $((e - s)) seconds"; docker inspect -f "exit code: {{.State.ExitCode}}" q7b
    output:
        took about 0 seconds
        exit code: 0

try_it_out 3: a shorter wait
    command:
        docker run -d --name q7c pybase:1 python3 -c "import time; time.sleep(600)" >/dev/null; s=$(date +%s); docker stop -t 2 q7c >/dev/null; e=$(date +%s); echo "took about $((e - s)) seconds"
    output:
        took about 2 seconds

try_it_out 4: clean up
    command:
        docker rm q7a q7b q7c
    output:
        q7a
        q7b
        q7c
'

#8. build two images from the same base that differ in one last file and show which layers they share.
# make the build folder
rm -rf /tmp/q8 2>/dev/null; mkdir -p /tmp/q8 && cd /tmp/q8 && printf "x = 1\n" > config.py && printf "print(1)\n" > a.py && printf "print(2)\n" > b.py && printf "FROM pybase:1\nWORKDIR /app\nCOPY config.py .\nCOPY a.py .\n" > Dockerfile.a && printf "FROM pybase:1\nWORKDIR /app\nCOPY config.py .\nCOPY b.py .\n" > Dockerfile.b && ls
# build both
cd /tmp/q8 && docker build -q -f Dockerfile.a -t q8-a:1 . >/dev/null && docker build -q -f Dockerfile.b -t q8-b:1 . >/dev/null && echo built
# compare the layer fingerprints
diff <(docker image inspect q8-a:1 --format "{{range .RootFS.Layers}}{{println .}}{{end}}" | cut -c1-26) <(docker image inspect q8-b:1 --format "{{range .RootFS.Layers}}{{println .}}{{end}}" | cut -c1-26); echo "(lines that start with < or > are the only layers that differ)"
# clean up
docker rmi q8-a:1 q8-b:1 >/dev/null; rm -rf /tmp/q8; echo cleaned
: '
each instruction that changes files makes one layer
docker image inspect with RootFS.Layers lists the layer fingerprints bottom first
diff prints only the lines that differ, so only the layer that holds the different file shows up
in a real project the first line would be FROM python:3.13-slim

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/q8 2>/dev/null; mkdir -p /tmp/q8 && cd /tmp/q8 && printf "x = 1\n" > config.py && printf "print(1)\n" > a.py && printf "print(2)\n" > b.py && printf "FROM pybase:1\nWORKDIR /app\nCOPY config.py .\nCOPY a.py .\n" > Dockerfile.a && printf "FROM pybase:1\nWORKDIR /app\nCOPY config.py .\nCOPY b.py .\n" > Dockerfile.b && ls
    output:
        Dockerfile.a
        Dockerfile.b
        a.py
        b.py
        config.py

try_it_out 2: build both
    command:
        cd /tmp/q8 && docker build -q -f Dockerfile.a -t q8-a:1 . >/dev/null && docker build -q -f Dockerfile.b -t q8-b:1 . >/dev/null && echo built
    output:
        built

try_it_out 3: compare the layer fingerprints
    command:
        diff <(docker image inspect q8-a:1 --format "{{range .RootFS.Layers}}{{println .}}{{end}}" | cut -c1-26) <(docker image inspect q8-b:1 --format "{{range .RootFS.Layers}}{{println .}}{{end}}" | cut -c1-26); echo "(lines that start with < or > are the only layers that differ)"
    output:
        4c4
        < sha256:1e93e6a8814d78fe1e7
        ---
        > sha256:2c0a313f7c9ae07d913
        (lines that start with < or > are the only layers that differ)

try_it_out 4: clean up
    command:
        docker rmi q8-a:1 q8-b:1 >/dev/null; rm -rf /tmp/q8; echo cleaned
    output:
        cleaned
'
