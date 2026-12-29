# 06 docker commands: solved practice questions
# every question is small and runs on its own, with only docker and a shell
# run the whole file with: bash "06 docker commands.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# the base image here is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same (python:3.13-slim also has touch and true, pybase:2 does not)
# the multi-line blocks that start with : <<'NOTES' and end with NOTES are shell comments (a here-document given to the no-op command), the same job the triple-quote notes do in the python practice files
# a here-document is used instead of : ' so that the commands inside the blocks may hold apostrophes
# each question builds its own small folder under /tmp and uses names that start with d06p-, so this file stands alone
# the outputs were printed when each question was run for real, times, ids and counts will differ a little on your machine
# question 8 uses prune commands, every one of them is limited with a label filter, never run docker system prune to repeat it on a machine with other work on it

#1. build a small web image, run it with a name and a published port, call it, read its log and clean up.
# make the build folder
rm -rf /tmp/d06p1 && mkdir -p /tmp/d06p1 && cd /tmp/d06p1 && echo "<h1>hello from practice 1</h1>" > index.html && printf 'FROM pybase:2\nWORKDIR /site\nCOPY index.html .\nEXPOSE 8000\nCMD ["python3", "-m", "http.server", "8000"]\n' > Dockerfile && cat Dockerfile
# build the image
cd /tmp/d06p1 && docker build -q -t d06p-web:1 . >/dev/null && docker images d06p-web --format "{{.Repository}}:{{.Tag}}"
# run it with a name and a published port
docker run -d --name d06p-web -p 127.0.0.1:20690:8000 d06p-web:1 >/dev/null; sleep 2; docker ps --filter name=d06p-web --format "table {{.Names}}\t{{.Image}}\t{{.Ports}}"
# call it
curl -s http://127.0.0.1:20690/
# read its log
docker logs d06p-web
# clean up
docker rm -f d06p-web >/dev/null; docker rmi d06p-web:1 >/dev/null; rm -rf /tmp/d06p1; echo cleaned
: <<'NOTES'
docker build -t gives the image a name, -q prints only the id
docker run -d starts it in the background, --name names it, -p host:container publishes the port
127.0.0.1 in front of the host port keeps the port private to this computer
curl from the host reaches the container through the published port
docker logs shows the web server access line for that request
docker rm -f removes a running container, docker rmi removes the image name

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/d06p1 && mkdir -p /tmp/d06p1 && cd /tmp/d06p1 && echo "<h1>hello from practice 1</h1>" > index.html && printf 'FROM pybase:2\nWORKDIR /site\nCOPY index.html .\nEXPOSE 8000\nCMD ["python3", "-m", "http.server", "8000"]\n' > Dockerfile && cat Dockerfile
    output:
        FROM pybase:2
        WORKDIR /site
        COPY index.html .
        EXPOSE 8000
        CMD ["python3", "-m", "http.server", "8000"]

try_it_out 2: build the image
    command:
        cd /tmp/d06p1 && docker build -q -t d06p-web:1 . >/dev/null && docker images d06p-web --format "{{.Repository}}:{{.Tag}}"
    output:
        d06p-web:1

try_it_out 3: run it with a name and a published port
    command:
        docker run -d --name d06p-web -p 127.0.0.1:20690:8000 d06p-web:1 >/dev/null; sleep 2; docker ps --filter name=d06p-web --format "table {{.Names}}\t{{.Image}}\t{{.Ports}}"
    output:
        NAMES      IMAGE        PORTS
        d06p-web   d06p-web:1   127.0.0.1:20690->8000/tcp

try_it_out 4: call it
    command:
        curl -s http://127.0.0.1:20690/
    output:
        <h1>hello from practice 1</h1>

try_it_out 5: read its log
    command:
        docker logs d06p-web
    output:
        172.17.0.1 - - [29/Dec/2026 18:26:09] "GET / HTTP/1.1" 200 -

try_it_out 6: clean up
    command:
        docker rm -f d06p-web >/dev/null; docker rmi d06p-web:1 >/dev/null; rm -rf /tmp/d06p1; echo cleaned
    output:
        cleaned
NOTES

#2. show the states created, running and exited with create, start, stop and ps -a.
# create, nothing runs yet
docker create --name d06p-s pybase:2 sleep 300 >/dev/null; docker ps -a --filter name=d06p-s --format "{{.Names}} {{.Status}}"; docker ps --filter name=d06p-s -q | wc -l
# start it
docker start d06p-s >/dev/null; sleep 1; docker ps --filter name=d06p-s --format "{{.Names}} {{.Status}}"
# stop it with a 1 second timeout
docker stop -t 1 d06p-s >/dev/null; docker ps -a --filter name=d06p-s --format "{{.Names}} {{.Status}}"
# read the stored state
docker inspect d06p-s --format "status={{.State.Status}} exit={{.State.ExitCode}}"
# remove it
docker rm d06p-s; docker ps -a --filter name=d06p-s -q | wc -l
: <<'NOTES'
docker create makes the container and does not start it, ps -a shows Created
docker start starts it, plain ps shows it as Up
docker stop sends SIGTERM and then SIGKILL after the timeout, here 1 second
sleep as process 1 does not handle SIGTERM, so it is killed and the exit code is 137
the exited container is still listed by ps -a until docker rm removes it

try_it_out 1: create, nothing runs yet
    command:
        docker create --name d06p-s pybase:2 sleep 300 >/dev/null; docker ps -a --filter name=d06p-s --format "{{.Names}} {{.Status}}"; docker ps --filter name=d06p-s -q | wc -l
    output:
        d06p-s Created
        0

try_it_out 2: start it
    command:
        docker start d06p-s >/dev/null; sleep 1; docker ps --filter name=d06p-s --format "{{.Names}} {{.Status}}"
    output:
        d06p-s Up 1 second

try_it_out 3: stop it with a 1 second timeout
    command:
        docker stop -t 1 d06p-s >/dev/null; docker ps -a --filter name=d06p-s --format "{{.Names}} {{.Status}}"
    output:
        d06p-s Exited (137) Less than a second ago

try_it_out 4: read the stored state
    command:
        docker inspect d06p-s --format "status={{.State.Status}} exit={{.State.ExitCode}}"
    output:
        status=exited exit=137

try_it_out 5: remove it
    command:
        docker rm d06p-s; docker ps -a --filter name=d06p-s -q | wc -l
    output:
        d06p-s
        0
NOTES

#3. measure docker stop against docker kill, with and without --init, and read the exit codes.
# stop without --init
docker run -d --name d06p-a pybase:2 sleep 300 >/dev/null; s=$(date +%s%N); docker stop -t 3 d06p-a >/dev/null; e=$(date +%s%N); echo "stop without init: $(( (e-s)/1000000 )) ms, exit $(docker inspect d06p-a --format '{{.State.ExitCode}}')"
# stop with --init
docker run -d --init --name d06p-b pybase:2 sleep 300 >/dev/null; s=$(date +%s%N); docker stop -t 3 d06p-b >/dev/null; e=$(date +%s%N); echo "stop with init: $(( (e-s)/1000000 )) ms, exit $(docker inspect d06p-b --format '{{.State.ExitCode}}')"
# kill
docker run -d --name d06p-c pybase:2 sleep 300 >/dev/null; s=$(date +%s%N); docker kill d06p-c >/dev/null; e=$(date +%s%N); echo "kill: $(( (e-s)/1000000 )) ms, exit $(docker inspect d06p-c --format '{{.State.ExitCode}}')"
# clean up
docker rm d06p-a d06p-b d06p-c >/dev/null; echo cleaned
: <<'NOTES'
without --init the sleep program is process 1 and ignores SIGTERM, so stop waits the whole timeout, 3 seconds
the exit code 137 is 128 plus 9, the signal SIGKILL
with --init a small init program is process 1, it passes SIGTERM on and sleep ends at once
the exit code 143 is 128 plus 15, the signal SIGTERM
docker kill sends SIGKILL without waiting, so it is fast and the code is 137
times are in milliseconds from date, the stop without init is close to 3000

try_it_out 1: stop without --init
    command:
        docker run -d --name d06p-a pybase:2 sleep 300 >/dev/null; s=$(date +%s%N); docker stop -t 3 d06p-a >/dev/null; e=$(date +%s%N); echo "stop without init: $(( (e-s)/1000000 )) ms, exit $(docker inspect d06p-a --format '{{.State.ExitCode}}')"
    output:
        stop without init: 3145 ms, exit 137

try_it_out 2: stop with --init
    command:
        docker run -d --init --name d06p-b pybase:2 sleep 300 >/dev/null; s=$(date +%s%N); docker stop -t 3 d06p-b >/dev/null; e=$(date +%s%N); echo "stop with init: $(( (e-s)/1000000 )) ms, exit $(docker inspect d06p-b --format '{{.State.ExitCode}}')"
    output:
        stop with init: 147 ms, exit 143

try_it_out 3: kill
    command:
        docker run -d --name d06p-c pybase:2 sleep 300 >/dev/null; s=$(date +%s%N); docker kill d06p-c >/dev/null; e=$(date +%s%N); echo "kill: $(( (e-s)/1000000 )) ms, exit $(docker inspect d06p-c --format '{{.State.ExitCode}}')"
    output:
        kill: 146 ms, exit 137

try_it_out 4: clean up
    command:
        docker rm d06p-a d06p-b d06p-c >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#4. show the exit codes 125, 126 and 127, and the rule that options go before the image name.
# 125: an unknown flag
docker run --rm --not-a-flag pybase:2 >/dev/null 2>&1; echo "exit code: $?"
# 126: found but not executable
docker run --rm pybase:2 /etc/hostname >/dev/null 2>&1; echo "exit code: $?"
# 127: not found
docker run --rm pybase:2 no-such-program >/dev/null 2>&1; echo "exit code: $?"
# options after the image name belong to the program
docker run --rm pybase:2 echo --rm
# and without a program
docker run --name d06p-bad pybase:2 --rm >/dev/null 2>&1; echo "exit code: $?"; docker rm -f d06p-bad >/dev/null
: <<'NOTES'
125 means the docker command itself failed, here an unknown flag
126 means the program was found but cannot be run, /etc/hostname is a file and not a program
127 means the program was not found in the path
words after the image name belong to the container, so --rm after echo is just text that echo prints
with no program except --rm the engine looks for a program called --rm, which does not exist, exit 127

try_it_out 1: 125: an unknown flag
    command:
        docker run --rm --not-a-flag pybase:2 >/dev/null 2>&1; echo "exit code: $?"
    output:
        exit code: 125

try_it_out 2: 126: found but not executable
    command:
        docker run --rm pybase:2 /etc/hostname >/dev/null 2>&1; echo "exit code: $?"
    output:
        exit code: 126

try_it_out 3: 127: not found
    command:
        docker run --rm pybase:2 no-such-program >/dev/null 2>&1; echo "exit code: $?"
    output:
        exit code: 127

try_it_out 4: options after the image name belong to the program
    command:
        docker run --rm pybase:2 echo --rm
    output:
        --rm

try_it_out 5: and without a program
    command:
        docker run --name d06p-bad pybase:2 --rm >/dev/null 2>&1; echo "exit code: $?"; docker rm -f d06p-bad >/dev/null
    output:
        exit code: 127
NOTES

#5. show that -e beats ENV, that --env-file works, and read the value back with docker inspect.
# make and build the image
rm -rf /tmp/d06p5 && mkdir -p /tmp/d06p5 && cd /tmp/d06p5 && printf 'FROM pybase:2\nENV GREETING=hello\nCMD ["sh", "-c", "echo greeting is $GREETING"]\n' > Dockerfile && docker build -q -t d06p-env:1 . >/dev/null && cat Dockerfile
# the default from ENV
docker run --rm d06p-env:1
# override with -e
docker run --rm -e GREETING=changed d06p-env:1
# override with a file
printf 'GREETING=from a file\n' > /tmp/d06p5/demo.env && docker run --rm --env-file /tmp/d06p5/demo.env d06p-env:1
# read the stored environment back
docker create --name d06p-e -e GREETING=changed d06p-env:1 >/dev/null; docker inspect d06p-e --format "{{json .Config.Env}}"
# clean up
docker rm d06p-e >/dev/null; docker rmi d06p-env:1 >/dev/null; rm -rf /tmp/d06p5; echo cleaned
: <<'NOTES'
ENV in the Dockerfile sets a default that every container sees
-e KEY=VALUE overrides it for one container
--env-file reads many KEY=VALUE lines from a file, the values here are made up
docker inspect --format with json prints the stored environment of a container that never ran
environment values are visible to anyone who can run docker inspect, so they are no place for real secrets

try_it_out 1: make and build the image
    command:
        rm -rf /tmp/d06p5 && mkdir -p /tmp/d06p5 && cd /tmp/d06p5 && printf 'FROM pybase:2\nENV GREETING=hello\nCMD ["sh", "-c", "echo greeting is $GREETING"]\n' > Dockerfile && docker build -q -t d06p-env:1 . >/dev/null && cat Dockerfile
    output:
        FROM pybase:2
        ENV GREETING=hello
        CMD ["sh", "-c", "echo greeting is $GREETING"]

try_it_out 2: the default from ENV
    command:
        docker run --rm d06p-env:1
    output:
        greeting is hello

try_it_out 3: override with -e
    command:
        docker run --rm -e GREETING=changed d06p-env:1
    output:
        greeting is changed

try_it_out 4: override with a file
    command:
        printf 'GREETING=from a file\n' > /tmp/d06p5/demo.env && docker run --rm --env-file /tmp/d06p5/demo.env d06p-env:1
    output:
        greeting is from a file

try_it_out 5: read the stored environment back
    command:
        docker create --name d06p-e -e GREETING=changed d06p-env:1 >/dev/null; docker inspect d06p-e --format "{{json .Config.Env}}"
    output:
        ["GREETING=changed","PATH=/usr/local/bin:/usr/bin"]

try_it_out 6: clean up
    command:
        docker rm d06p-e >/dev/null; docker rmi d06p-env:1 >/dev/null; rm -rf /tmp/d06p5; echo cleaned
    output:
        cleaned
NOTES

#6. create a network, show name lookup, connect and disconnect a running container, and the refusal to remove a busy network.
# create the network and two containers
docker network create d06p-net >/dev/null && docker run -d --name d06p-one --network d06p-net pybase:2 sleep 300 >/dev/null && docker run -d --name d06p-two --network d06p-net pybase:2 sleep 300 >/dev/null && docker network inspect d06p-net --format "{{range .Containers}}{{.Name}} {{end}}"
# lookup by name from one container to the other
docker exec d06p-two python3 -c "import socket; print(socket.gethostbyname('d06p-one'))"
# no lookup on the default bridge
docker run --rm pybase:2 python3 -c "import socket; socket.gethostbyname('d06p-one')" 2>&1 | tail -1
# connect to a second network
docker network create d06p-net2 >/dev/null; docker network connect d06p-net2 d06p-two; docker inspect d06p-two --format '{{range $n, $v := .NetworkSettings.Networks}}{{$n}} {{end}}'
# disconnect again
docker network disconnect d06p-net2 d06p-two; docker inspect d06p-two --format '{{range $n, $v := .NetworkSettings.Networks}}{{$n}} {{end}}'
# a busy network cannot be removed
docker network rm d06p-net 2>&1 | head -1 | cut -c1-90
# clean up
docker rm -f d06p-one d06p-two >/dev/null; docker network rm d06p-net d06p-net2 >/dev/null; echo cleaned
: <<'NOTES'
on a network you create, container names resolve to addresses
on the default bridge network there is no name lookup, the error is Name or service not known
docker network connect adds a running container to a second network, disconnect removes it
docker network rm refuses while a container is attached and names the containers

try_it_out 1: create the network and two containers
    command:
        docker network create d06p-net >/dev/null && docker run -d --name d06p-one --network d06p-net pybase:2 sleep 300 >/dev/null && docker run -d --name d06p-two --network d06p-net pybase:2 sleep 300 >/dev/null && docker network inspect d06p-net --format "{{range .Containers}}{{.Name}} {{end}}"
    output:
        d06p-two d06p-one 

try_it_out 2: lookup by name from one container to the other
    command:
        docker exec d06p-two python3 -c "import socket; print(socket.gethostbyname('d06p-one'))"
    output:
        172.19.0.2

try_it_out 3: no lookup on the default bridge
    command:
        docker run --rm pybase:2 python3 -c "import socket; socket.gethostbyname('d06p-one')" 2>&1 | tail -1
    output:
        socket.gaierror: [Errno -2] Name or service not known

try_it_out 4: connect to a second network
    command:
        docker network create d06p-net2 >/dev/null; docker network connect d06p-net2 d06p-two; docker inspect d06p-two --format '{{range $n, $v := .NetworkSettings.Networks}}{{$n}} {{end}}'
    output:
        d06p-net d06p-net2 

try_it_out 5: disconnect again
    command:
        docker network disconnect d06p-net2 d06p-two; docker inspect d06p-two --format '{{range $n, $v := .NetworkSettings.Networks}}{{$n}} {{end}}'
    output:
        d06p-net 

try_it_out 6: a busy network cannot be removed
    command:
        docker network rm d06p-net 2>&1 | head -1 | cut -c1-90
    output:
        Error response from daemon: error while removing network: network d06p-net has active endp

try_it_out 7: clean up
    command:
        docker rm -f d06p-one d06p-two >/dev/null; docker network rm d06p-net d06p-net2 >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#7. compare a named volume, a read-only bind mount and tmpfs.
# named volume: write in one container, read in another
docker volume create d06p-vol >/dev/null; docker run --rm -v d06p-vol:/data pybase:2 sh -c 'echo kept > /data/a.txt'; docker run --rm -v d06p-vol:/data pybase:2 cat /data/a.txt
# bind mount, read-only
rm -rf /tmp/d06p7 && mkdir -p /tmp/d06p7 && echo from the host > /tmp/d06p7/f.txt; docker run --rm -v /tmp/d06p7:/host:ro pybase:2 sh -c 'cat /host/f.txt; echo x > /host/g.txt' 2>&1
# tmpfs
docker run --rm --tmpfs /scratch:size=1m pybase:2 sh -c 'echo fast > /scratch/f; cat /scratch/f'; docker run --rm --tmpfs /scratch:size=1m pybase:2 ls /scratch
# a volume in use cannot be removed
docker run -d --name d06p-v -v d06p-vol:/data pybase:2 sleep 300 >/dev/null; docker volume rm d06p-vol 2>&1 | cut -c1-70
# clean up
docker rm -f d06p-v >/dev/null; docker volume rm d06p-vol >/dev/null; rm -rf /tmp/d06p7; echo cleaned
: <<'NOTES'
a named volume keeps data after the container that wrote it is gone, a second container reads it
a bind mount shows a host folder inside the container, :ro makes it read-only and the write fails
tmpfs is a folder in memory, it works but leaves nothing on disk
docker volume rm refuses while a container uses the volume

try_it_out 1: named volume: write in one container, read in another
    command:
        docker volume create d06p-vol >/dev/null; docker run --rm -v d06p-vol:/data pybase:2 sh -c 'echo kept > /data/a.txt'; docker run --rm -v d06p-vol:/data pybase:2 cat /data/a.txt
    output:
        kept

try_it_out 2: bind mount, read-only
    command:
        rm -rf /tmp/d06p7 && mkdir -p /tmp/d06p7 && echo from the host > /tmp/d06p7/f.txt; docker run --rm -v /tmp/d06p7:/host:ro pybase:2 sh -c 'cat /host/f.txt; echo x > /host/g.txt' 2>&1
    output:
        from the host
        sh: 1: cannot create /host/g.txt: Read-only file system

try_it_out 3: tmpfs
    command:
        docker run --rm --tmpfs /scratch:size=1m pybase:2 sh -c 'echo fast > /scratch/f; cat /scratch/f'; docker run --rm --tmpfs /scratch:size=1m pybase:2 ls /scratch
    output:
        fast

try_it_out 4: a volume in use cannot be removed
    command:
        docker run -d --name d06p-v -v d06p-vol:/data pybase:2 sleep 300 >/dev/null; docker volume rm d06p-vol 2>&1 | cut -c1-70
    output:
        Error response from daemon: remove d06p-vol: volume is in use - [a98d0

try_it_out 5: clean up
    command:
        docker rm -f d06p-v >/dev/null; docker volume rm d06p-vol >/dev/null; rm -rf /tmp/d06p7; echo cleaned
    output:
        cleaned
NOTES

#8. prune with label filters and show that the objects without the label survive.
# make labelled and unlabelled objects
docker run --name d06p-old --label d06p=1 pybase:2 sh -c true; docker run --name d06p-keep pybase:2 sh -c true; docker network create --label d06p=1 d06p-n1 >/dev/null; docker network create d06p-n2 >/dev/null; docker volume create --label d06p=1 d06p-v1 >/dev/null; docker volume create d06p-v2 >/dev/null; docker ps -a --filter name=d06p- --format "{{.Names}} {{.Status}}"
# container prune with the label
docker container prune -f --filter label=d06p=1 | sed -n 1p; docker ps -a --filter name=d06p- --format "{{.Names}}"
# volume prune, plain and with -a
docker volume prune -f --filter label=d06p=1 | tail -1; docker volume ls --filter name=d06p- --format "{{.Name}}"; docker volume prune -a -f --filter label=d06p=1 | sed -n 1,2p; docker volume ls --filter name=d06p- --format "{{.Name}}"
# network prune with the label
docker network prune -f --filter label=d06p=1; docker network ls --filter name=d06p- --format "{{.Name}}"
# clean up what is left
docker rm d06p-keep >/dev/null; docker network rm d06p-n2 >/dev/null; docker volume rm d06p-v2 >/dev/null; echo cleaned
: <<'NOTES'
every object is made in two copies, one with the label d06p=1 and one without
container prune with --filter label=d06p=1 removes only the stopped container that has the label
plain volume prune removes only anonymous volumes, so a named labelled volume survives it
volume prune -a removes the named labelled volume too, the unlabelled one is still there
network prune with the label removes only the labelled network
never use docker system prune to repeat this, it also deletes the build cache of the whole engine

try_it_out 1: make labelled and unlabelled objects
    command:
        docker run --name d06p-old --label d06p=1 pybase:2 sh -c true; docker run --name d06p-keep pybase:2 sh -c true; docker network create --label d06p=1 d06p-n1 >/dev/null; docker network create d06p-n2 >/dev/null; docker volume create --label d06p=1 d06p-v1 >/dev/null; docker volume create d06p-v2 >/dev/null; docker ps -a --filter name=d06p- --format "{{.Names}} {{.Status}}"
    output:
        d06p-keep Exited (0) Less than a second ago
        d06p-old Exited (0) Less than a second ago

try_it_out 2: container prune with the label
    command:
        docker container prune -f --filter label=d06p=1 | sed -n 1p; docker ps -a --filter name=d06p- --format "{{.Names}}"
    output:
        Deleted Containers:
        d06p-keep

try_it_out 3: volume prune, plain and with -a
    command:
        docker volume prune -f --filter label=d06p=1 | tail -1; docker volume ls --filter name=d06p- --format "{{.Name}}"; docker volume prune -a -f --filter label=d06p=1 | sed -n 1,2p; docker volume ls --filter name=d06p- --format "{{.Name}}"
    output:
        Total reclaimed space: 0B
        d06p-v1
        d06p-v2
        Deleted Volumes:
        d06p-v1
        d06p-v2

try_it_out 4: network prune with the label
    command:
        docker network prune -f --filter label=d06p=1; docker network ls --filter name=d06p- --format "{{.Name}}"
    output:
        Deleted Networks:
        d06p-n1

        d06p-n2

try_it_out 5: clean up what is left
    command:
        docker rm d06p-keep >/dev/null; docker network rm d06p-n2 >/dev/null; docker volume rm d06p-v2 >/dev/null; echo cleaned
    output:
        cleaned
NOTES
