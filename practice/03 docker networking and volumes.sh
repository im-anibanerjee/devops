# 03 docker networking and volumes: solved practice questions
# every question is small and runs on its own, with only docker and a shell
# run the whole file with: bash "03 docker networking and volumes.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# the base image here is pybase:2 and the database image is pgbase:1, stand-ins built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, and postgres:16 wherever pgbase:1 is written
# with postgres:16 the pg_isready and psql commands are on the path, so /usr/lib/postgresql/16/bin/ can be left out
# the multi-line blocks that start with : ' are shell comments, the same job the triple-quote notes do in the python practice files
# apostrophes are avoided inside those blocks so that the quotes stay balanced
# every container, network and volume made here starts with d03- and is removed at the end of its question
# the outputs were printed when each question was run for real, addresses, ids and times will differ on your machine
# the passwords are made up for the test

#1. find the address, the gateway and the bridge of a container, and compare with what docker says.
# start a container that just waits
docker run -d --name d03-q1 pybase:2 sleep 300 >/dev/null && echo started
# the address of eth0 as the container sees it
docker exec d03-q1 python3 -c "import socket,fcntl,struct; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); print(socket.inet_ntoa(fcntl.ioctl(s.fileno(),0x8915,struct.pack('256s',b'eth0'))[20:24]))"
# the routes, the second column is the destination and the third the gateway
docker exec d03-q1 cat /proc/net/route | cut -f1-4
# what docker recorded
docker inspect d03-q1 --format 'address={{.NetworkSettings.Networks.bridge.IPAddress}} gateway={{.NetworkSettings.Networks.bridge.Gateway}}'
# the subnet of the bridge
docker network inspect bridge --format 'subnet={{(index .IPAM.Config 0).Subnet}}'
# clean up
docker rm -f d03-q1 >/dev/null; echo cleaned
: <<'NOTES'
a container has its own network card eth0 and its own address from the bridge subnet
the route file shows the gateway in hexadecimal with the bytes reversed, 010011AC is 172.17.0.1
docker network inspect bridge prints the same subnet and gateway
docker inspect prints the address docker gave to the container
the exact numbers will differ on your machine

try_it_out 1: start a container that just waits
    command:
        docker run -d --name d03-q1 pybase:2 sleep 300 >/dev/null && echo started
    output:
        started

try_it_out 2: the address of eth0 as the container sees it
    command:
        docker exec d03-q1 python3 -c "import socket,fcntl,struct; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); print(socket.inet_ntoa(fcntl.ioctl(s.fileno(),0x8915,struct.pack('256s',b'eth0'))[20:24]))"
    output:
        172.17.0.2

try_it_out 3: the routes, the second column is the destination and the third the gateway
    command:
        docker exec d03-q1 cat /proc/net/route | cut -f1-4
    output:
        Iface	Destination	Gateway 	Flags
        eth0	00000000	010011AC	0003
        eth0	000011AC	00000000	0001

try_it_out 4: what docker recorded
    command:
        docker inspect d03-q1 --format 'address={{.NetworkSettings.Networks.bridge.IPAddress}} gateway={{.NetworkSettings.Networks.bridge.Gateway}}'
    output:
        address=172.17.0.2 gateway=172.17.0.1

try_it_out 5: the subnet of the bridge
    command:
        docker network inspect bridge --format 'subnet={{(index .IPAM.Config 0).Subnet}}'
    output:
        subnet=172.17.0.0/16

try_it_out 6: clean up
    command:
        docker rm -f d03-q1 >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#2. show that expose publishes nothing and that -p 127.0.0.1:... publishes to the loopback only.
# build a tiny web image
rm -rf /tmp/d03-p2 && mkdir -p /tmp/d03-p2 && cd /tmp/d03-p2 && printf "FROM pybase:2\nEXPOSE 8000\nCMD [\"python3\", \"-m\", \"http.server\", \"8000\"]\n" > Dockerfile && docker build -q -t d03-p2:1 . >/dev/null && echo built
# one container with no -p and one with -p
docker run -d --name d03-q2a d03-p2:1 >/dev/null; docker run -d --name d03-q2b -p 127.0.0.1:20350:8000 d03-p2:1 >/dev/null; docker ps --filter name=d03-q2 --format "table {{.Names}}\t{{.Ports}}"
# the binding
docker port d03-q2b
# call it on the loopback
for i in $(seq 1 20); do curl -s -o /dev/null http://127.0.0.1:20350/ && break; sleep 1; done; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:20350/
# call it on the other address of the host
H=$(python3 -c "import socket; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.connect(('10.255.255.254',9)); print(s.getsockname()[0])" 2>/dev/null || hostname -I | cut -d" " -f1); echo "host address: $H"; curl -s --max-time 3 -o /dev/null -w "%{http_code}\n" http://$H:20350/; echo "curl exit code $? (7 means refused)"
# clean up
docker rm -f d03-q2a d03-q2b >/dev/null; docker rmi d03-p2:1 >/dev/null; rm -rf /tmp/d03-p2; echo cleaned
: <<'NOTES'
expose only records a port in the image, the ports column shows 8000/tcp with no arrow
-p 127.0.0.1:20350:8000 publishes the port on the loopback address of the host
docker port prints the binding, curl answers 200 on the loopback address
the same port called through another address of the host is refused
the other address of the host is found from the route to the outside, it will differ on your machine

try_it_out 1: build a tiny web image
    command:
        rm -rf /tmp/d03-p2 && mkdir -p /tmp/d03-p2 && cd /tmp/d03-p2 && printf "FROM pybase:2\nEXPOSE 8000\nCMD [\"python3\", \"-m\", \"http.server\", \"8000\"]\n" > Dockerfile && docker build -q -t d03-p2:1 . >/dev/null && echo built
    output:
        built

try_it_out 2: one container with no -p and one with -p
    command:
        docker run -d --name d03-q2a d03-p2:1 >/dev/null; docker run -d --name d03-q2b -p 127.0.0.1:20350:8000 d03-p2:1 >/dev/null; docker ps --filter name=d03-q2 --format "table {{.Names}}\t{{.Ports}}"
    output:
        NAMES     PORTS
        d03-q2b   127.0.0.1:20350->8000/tcp
        d03-q2a   8000/tcp

try_it_out 3: the binding
    command:
        docker port d03-q2b
    output:
        8000/tcp -> 127.0.0.1:20350

try_it_out 4: call it on the loopback
    command:
        for i in $(seq 1 20); do curl -s -o /dev/null http://127.0.0.1:20350/ && break; sleep 1; done; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:20350/
    output:
        200

try_it_out 5: call it on the other address of the host
    command:
        H=$(python3 -c "import socket; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.connect(('10.255.255.254',9)); print(s.getsockname()[0])" 2>/dev/null || hostname -I | cut -d" " -f1); echo "host address: $H"; curl -s --max-time 3 -o /dev/null -w "%{http_code}\n" http://$H:20350/; echo "curl exit code $? (7 means refused)"
    output:
        host address: 192.0.2.2
        000
        curl exit code 7 (7 means refused)

try_it_out 6: clean up
    command:
        docker rm -f d03-q2a d03-q2b >/dev/null; docker rmi d03-p2:1 >/dev/null; rm -rf /tmp/d03-p2; echo cleaned
    output:
        cleaned
NOTES

#3. show that names work on a network you create and not on the default bridge.
# two containers on the default bridge, one looks the other up
docker run -d --name d03-q3a pybase:2 sleep 300 >/dev/null; docker run --rm pybase:2 python3 -c "import socket; print(socket.gethostbyname('d03-q3a'))" 2>&1 | tail -1
# make a network and put two containers on it
docker network create d03-q3net >/dev/null; docker run -d --name d03-q3b --network d03-q3net pybase:2 sleep 300 >/dev/null; docker run --rm --network d03-q3net pybase:2 python3 -c "import socket; print(socket.gethostbyname('d03-q3b'))"
# why: the resolver setting inside a container on the network
docker run --rm --network d03-q3net pybase:2 grep nameserver /etc/resolv.conf
# clean up
docker rm -f d03-q3a d03-q3b >/dev/null; docker network rm d03-q3net >/dev/null; echo cleaned
: <<'NOTES'
on the default bridge a lookup of another container name fails
on a user-defined network the same lookup returns an address
python socket.gethostbyname is used as the lookup tool because the image has no nslookup
resolv.conf shows why: 127.0.0.11 is the embedded dns server of docker

try_it_out 1: two containers on the default bridge, one looks the other up
    command:
        docker run -d --name d03-q3a pybase:2 sleep 300 >/dev/null; docker run --rm pybase:2 python3 -c "import socket; print(socket.gethostbyname('d03-q3a'))" 2>&1 | tail -1
    output:
        socket.gaierror: [Errno -2] Name or service not known

try_it_out 2: make a network and put two containers on it
    command:
        docker network create d03-q3net >/dev/null; docker run -d --name d03-q3b --network d03-q3net pybase:2 sleep 300 >/dev/null; docker run --rm --network d03-q3net pybase:2 python3 -c "import socket; print(socket.gethostbyname('d03-q3b'))"
    output:
        172.24.0.2

try_it_out 3: why: the resolver setting inside a container on the network
    command:
        docker run --rm --network d03-q3net pybase:2 grep nameserver /etc/resolv.conf
    output:
        nameserver 127.0.0.11

try_it_out 4: clean up
    command:
        docker rm -f d03-q3a d03-q3b >/dev/null; docker network rm d03-q3net >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#4. let one container call another by name, and show that a different network cannot.
# a network, a server on it, and a server file
docker network create d03-q4net >/dev/null; docker network create d03-q4other >/dev/null; docker run -d --name d03-q4web --network d03-q4net pybase:2 python3 -m http.server 8000 >/dev/null; sleep 3; echo started
# a client on the same network
docker run --rm --network d03-q4net pybase:2 python3 -c "import urllib.request; print(urllib.request.urlopen('http://d03-q4web:8000/', timeout=5).status)"
# a client on the other network
docker run --rm --network d03-q4other pybase:2 python3 -c "import urllib.request; urllib.request.urlopen('http://d03-q4web:8000/', timeout=5)" 2>&1 | tail -1
# a client that is connected to both networks
docker run -d --name d03-q4cli --network d03-q4other pybase:2 sleep 300 >/dev/null; docker network connect d03-q4net d03-q4cli; docker exec d03-q4cli python3 -c "import urllib.request; print(urllib.request.urlopen('http://d03-q4web:8000/', timeout=5).status)"
# clean up
docker rm -f d03-q4web d03-q4cli >/dev/null; docker network rm d03-q4net d03-q4other >/dev/null; echo cleaned
: <<'NOTES'
a small web server runs in one container with no -p, only its network can reach it
a client container on the same network fetches it by the container name
a client on another network cannot even resolve the name
docker network connect gives a running container a second network, then the name works

try_it_out 1: a network, a server on it, and a server file
    command:
        docker network create d03-q4net >/dev/null; docker network create d03-q4other >/dev/null; docker run -d --name d03-q4web --network d03-q4net pybase:2 python3 -m http.server 8000 >/dev/null; sleep 3; echo started
    output:
        started

try_it_out 2: a client on the same network
    command:
        docker run --rm --network d03-q4net pybase:2 python3 -c "import urllib.request; print(urllib.request.urlopen('http://d03-q4web:8000/', timeout=5).status)"
    output:
        200

try_it_out 3: a client on the other network
    command:
        docker run --rm --network d03-q4other pybase:2 python3 -c "import urllib.request; urllib.request.urlopen('http://d03-q4web:8000/', timeout=5)" 2>&1 | tail -1
    output:
        urllib.error.URLError: <urlopen error [Errno -2] Name or service not known>

try_it_out 4: a client that is connected to both networks
    command:
        docker run -d --name d03-q4cli --network d03-q4other pybase:2 sleep 300 >/dev/null; docker network connect d03-q4net d03-q4cli; docker exec d03-q4cli python3 -c "import urllib.request; print(urllib.request.urlopen('http://d03-q4web:8000/', timeout=5).status)"
    output:
        200

try_it_out 5: clean up
    command:
        docker rm -f d03-q4web d03-q4cli >/dev/null; docker network rm d03-q4net d03-q4other >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#5. keep a file in a named volume across two containers, and show the container layer forgetting it.
# write to the container layer, remove the container, look again
docker run --name d03-q5a pybase:2 sh -c "echo layer > /note.txt"; docker rm d03-q5a >/dev/null; docker run --rm pybase:2 ls /note.txt 2>&1 | tail -1
# write to a named volume, remove the container, look again
docker volume create d03-q5vol >/dev/null; docker run --rm -v d03-q5vol:/data pybase:2 sh -c "echo kept > /data/note.txt"; docker run --rm -v d03-q5vol:/data pybase:2 cat /data/note.txt
# the volume and its place on the host
docker volume ls --filter name=d03-q5vol --format '{{.Driver}} {{.Name}}'; docker volume inspect d03-q5vol --format '{{.Mountpoint}}'
# clean up
docker volume rm d03-q5vol >/dev/null; echo cleaned
: <<'NOTES'
a file written to the container own disk is gone when the container is removed
a file written to a named volume is still there for the next container
docker volume ls and docker volume inspect show the volume and where it lives
the mountpoint is a folder on the docker host

try_it_out 1: write to the container layer, remove the container, look again
    command:
        docker run --name d03-q5a pybase:2 sh -c "echo layer > /note.txt"; docker rm d03-q5a >/dev/null; docker run --rm pybase:2 ls /note.txt 2>&1 | tail -1
    output:
        ls: cannot access '/note.txt': No such file or directory

try_it_out 2: write to a named volume, remove the container, look again
    command:
        docker volume create d03-q5vol >/dev/null; docker run --rm -v d03-q5vol:/data pybase:2 sh -c "echo kept > /data/note.txt"; docker run --rm -v d03-q5vol:/data pybase:2 cat /data/note.txt
    output:
        kept

try_it_out 3: the volume and its place on the host
    command:
        docker volume ls --filter name=d03-q5vol --format '{{.Driver}} {{.Name}}'; docker volume inspect d03-q5vol --format '{{.Mountpoint}}'
    output:
        local d03-q5vol
        /var/lib/docker/volumes/d03-q5vol/_data

try_it_out 4: clean up
    command:
        docker volume rm d03-q5vol >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#6. use a bind mount, then make it read-only and watch the write fail.
# a host folder with one file
rm -rf /tmp/d03-q6 && mkdir -p /tmp/d03-q6 && echo from-the-host > /tmp/d03-q6/host.txt && ls /tmp/d03-q6
# read it and write in it from a container
docker run --rm -v /tmp/d03-q6:/data pybase:2 sh -c "cat /data/host.txt; echo from-the-container > /data/container.txt"; ls /tmp/d03-q6
# the same mount, read-only
docker run --rm --mount type=bind,src=/tmp/d03-q6,dst=/data,readonly pybase:2 sh -c "echo x > /data/new.txt" 2>&1 | tail -1
# a missing folder with --mount
docker run --rm --mount type=bind,src=/tmp/d03-q6-missing,dst=/data pybase:2 true 2>&1 | head -1
# clean up
rm -rf /tmp/d03-q6; echo cleaned
: <<'NOTES'
a bind mount shows a folder of the host inside the container
a file made inside the container appears in the host folder
readonly on the mount makes the container unable to write
--mount refuses a host folder that does not exist, -v would create it

try_it_out 1: a host folder with one file
    command:
        rm -rf /tmp/d03-q6 && mkdir -p /tmp/d03-q6 && echo from-the-host > /tmp/d03-q6/host.txt && ls /tmp/d03-q6
    output:
        host.txt

try_it_out 2: read it and write in it from a container
    command:
        docker run --rm -v /tmp/d03-q6:/data pybase:2 sh -c "cat /data/host.txt; echo from-the-container > /data/container.txt"; ls /tmp/d03-q6
    output:
        from-the-host
        container.txt
        host.txt

try_it_out 3: the same mount, read-only
    command:
        docker run --rm --mount type=bind,src=/tmp/d03-q6,dst=/data,readonly pybase:2 sh -c "echo x > /data/new.txt" 2>&1 | tail -1
    output:
        sh: 1: cannot create /data/new.txt: Read-only file system

try_it_out 4: a missing folder with --mount
    command:
        docker run --rm --mount type=bind,src=/tmp/d03-q6-missing,dst=/data pybase:2 true 2>&1 | head -1
    output:
        docker: Error response from daemon: invalid mount config for type "bind": bind source path does not exist: /tmp/d03-q6-missing

try_it_out 5: clean up
    command:
        rm -rf /tmp/d03-q6; echo cleaned
    output:
        cleaned
NOTES

#7. show that tmpfs is memory only and empty after a restart.
# start a container with a tmpfs
docker run -d --name d03-q7 --tmpfs /scratch:rw,size=8m pybase:2 sleep 300 >/dev/null; docker exec d03-q7 sh -c "echo in-memory > /scratch/x; cat /scratch/x; mount | grep scratch"
# where docker lists it
docker inspect d03-q7 --format 'Mounts={{json .Mounts}} Tmpfs={{json .HostConfig.Tmpfs}}'
# restart and look again
docker restart d03-q7 >/dev/null; docker exec d03-q7 ls -a /scratch
# clean up
docker rm -f d03-q7 >/dev/null; echo cleaned
: <<'NOTES'
--tmpfs mounts a memory file system at a path
mount inside the container shows the type tmpfs and the size limit
docker inspect does not list it in Mounts, it is in HostConfig.Tmpfs
after docker restart the file is gone

try_it_out 1: start a container with a tmpfs
    command:
        docker run -d --name d03-q7 --tmpfs /scratch:rw,size=8m pybase:2 sleep 300 >/dev/null; docker exec d03-q7 sh -c "echo in-memory > /scratch/x; cat /scratch/x; mount | grep scratch"
    output:
        in-memory
        tmpfs on /scratch type tmpfs (rw,nosuid,nodev,noexec,relatime,size=8192k)

try_it_out 2: where docker lists it
    command:
        docker inspect d03-q7 --format 'Mounts={{json .Mounts}} Tmpfs={{json .HostConfig.Tmpfs}}'
    output:
        Mounts=[] Tmpfs={"/scratch":"rw,size=8m"}

try_it_out 3: restart and look again
    command:
        docker restart d03-q7 >/dev/null; docker exec d03-q7 ls -a /scratch
    output:
        .
        ..

try_it_out 4: clean up
    command:
        docker rm -f d03-q7 >/dev/null; echo cleaned
    output:
        cleaned
NOTES

#8. lose a database by replacing its container, then keep it with a named volume.
# a database with no volume, one table, then replace the container
P="-e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts"; docker run -d --name d03-q8a $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8a /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8a psql -U accounts -d accounts -c "create table notes (body text)" -c "insert into notes values ('row one')"; docker rm -f d03-q8a >/dev/null; docker run -d --name d03-q8b $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8b /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8b psql -U accounts -d accounts -c "select * from notes" 2>&1 | head -1; docker rm -f d03-q8b >/dev/null
# the same with a named volume
P="-e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts"; docker volume create d03-q8vol >/dev/null; docker run -d --name d03-q8c -v d03-q8vol:/var/lib/postgresql/data $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8c /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8c psql -U accounts -d accounts -c "create table notes (body text)" -c "insert into notes values ('row one')"; docker stop d03-q8c >/dev/null; docker rm d03-q8c >/dev/null; docker run -d --name d03-q8d -v d03-q8vol:/var/lib/postgresql/data $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8d /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8d psql -U accounts -d accounts -c "select * from notes"
# clean up
docker rm -f d03-q8d >/dev/null; docker volume rm d03-q8vol >/dev/null; echo cleaned
: <<'NOTES'
without a volume the data folder lives in the container layer and dies with it
the second container from the same image has no table
with a named volume a replacement container finds the table and the rows
the password is made up, the database user and name are both accounts
the wait loop asks pg_isready until the server accepts connections

try_it_out 1: a database with no volume, one table, then replace the container
    command:
        P="-e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts"; docker run -d --name d03-q8a $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8a /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8a psql -U accounts -d accounts -c "create table notes (body text)" -c "insert into notes values ('row one')"; docker rm -f d03-q8a >/dev/null; docker run -d --name d03-q8b $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8b /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8b psql -U accounts -d accounts -c "select * from notes" 2>&1 | head -1; docker rm -f d03-q8b >/dev/null
    output:
        CREATE TABLE
        INSERT 0 1
        ERROR:  relation "notes" does not exist

try_it_out 2: the same with a named volume
    command:
        P="-e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts"; docker volume create d03-q8vol >/dev/null; docker run -d --name d03-q8c -v d03-q8vol:/var/lib/postgresql/data $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8c /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8c psql -U accounts -d accounts -c "create table notes (body text)" -c "insert into notes values ('row one')"; docker stop d03-q8c >/dev/null; docker rm d03-q8c >/dev/null; docker run -d --name d03-q8d -v d03-q8vol:/var/lib/postgresql/data $P pgbase:1 >/dev/null; for i in $(seq 1 40); do docker exec d03-q8d /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts >/dev/null 2>&1 && break; sleep 1; done; sleep 2; docker exec d03-q8d psql -U accounts -d accounts -c "select * from notes"
    output:
        CREATE TABLE
        INSERT 0 1
          body   
        ---------
         row one
        (1 row)

try_it_out 3: clean up
    command:
        docker rm -f d03-q8d >/dev/null; docker volume rm d03-q8vol >/dev/null; echo cleaned
    output:
        cleaned
NOTES
