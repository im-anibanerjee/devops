set -u
echo '--- a Pod, imitated with plain docker: one container holds the network, the others join it (EMULATION, not a Kubernetes Pod) ---'
echo '$ docker volume create d09-shared'
docker volume create d09-shared
echo '$ docker run -d --name d09-pause -v d09-shared:/shared pybase:2 python3 -c "import time; time.sleep(3600)"'
docker run -d --name d09-pause -v d09-shared:/shared pybase:2 python3 -c "import time; time.sleep(3600)" >/dev/null
echo '$ docker run -d --name d09-api --network container:d09-pause -v d09-shared:/shared accounts-api:1.0'
docker run -d --name d09-api --network container:d09-pause -v d09-shared:/shared accounts-api:1.0 >/dev/null
sleep 1
echo
echo '--- one second after the start: the app is still starting, so a call to localhost:8000 is refused (the reason startup probes exist) ---'
echo '$ docker run --rm --network container:d09-pause pybase:2 python3 -c "...urlopen(\"http://127.0.0.1:8000/docs\")..."   (only the last line of the error is kept)'
docker run --rm --network container:d09-pause pybase:2 python3 -c "
import urllib.request
urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=3)" 2>&1 | tail -1
sleep 9
echo
echo '--- ten seconds later, the "sidecar": a second container with no port of its own, calling localhost:8000 ---'
echo '$ docker run --rm --network container:d09-pause pybase:2 python3 -c "...urlopen(\"http://127.0.0.1:8000/docs\")..."'
docker run --rm --network container:d09-pause pybase:2 python3 -c "
import urllib.request
r = urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=3)
print('sidecar got HTTP', r.status, 'from 127.0.0.1:8000')"
echo
echo '--- the same host name and IP address inside both containers ---'
echo '$ docker exec d09-pause hostname ; docker exec d09-api hostname'
docker exec d09-pause hostname; docker exec d09-api hostname
echo '$ docker exec d09-pause python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"  (and the same in d09-api)'
docker exec d09-pause python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"
docker exec d09-api python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"
echo '$ docker inspect -f "{{.Name}} network mode: {{.HostConfig.NetworkMode}}" d09-pause d09-api'
docker inspect -f "{{.Name}} network mode: {{.HostConfig.NetworkMode}}" d09-pause d09-api | cut -c1-90
echo
echo '--- a shared volume: one container writes, the other reads ---'
echo '$ docker exec d09-pause python3 -c "open(\"/shared/note.txt\",\"w\").write(\"written by container one\")"'
docker exec d09-pause python3 -c "open('/shared/note.txt','w').write('written by container one')"
echo '$ docker exec d09-api python3 -c "print(open(\"/shared/note.txt\").read())"'
docker exec d09-api python3 -c "print(open('/shared/note.txt').read())"
echo
echo '--- an "init container": runs to the end first, and only then does the app start ---'
docker rm -f d09-api >/dev/null
echo '$ docker run --rm -v d09-shared:/shared pybase:2 python3 -c "...write /shared/ready.txt, print init done..."'
docker run --rm -v d09-shared:/shared pybase:2 python3 -c "
open('/shared/ready.txt','w').write('schema is ready')
print('init container: wrote /shared/ready.txt, now exiting with code 0')"
echo '$ docker run --rm -v d09-shared:/shared pybase:2 python3 -c "print(open(\"/shared/ready.txt\").read())"   (the main container, started afterwards)'
docker run --rm -v d09-shared:/shared pybase:2 python3 -c "print('main container sees:', open('/shared/ready.txt').read())"
echo
echo '--- a limit of the imitation: remove the holder and see what happens to the joined container ---'
echo '$ docker run -d --name d09-api2 --network container:d09-pause accounts-api:1.0 ; docker rm -f d09-pause ; docker ps -a --filter name=^d09- ...'
docker run -d --name d09-api2 --network container:d09-pause accounts-api:1.0 >/dev/null
sleep 3
docker rm -f d09-pause >/dev/null
sleep 1
docker ps -a --filter name=^d09- --format "table {{.Names}}\t{{.Status}}"
docker rm -f d09-api d09-api2 d09-pause >/dev/null 2>&1; docker volume rm d09-shared >/dev/null
