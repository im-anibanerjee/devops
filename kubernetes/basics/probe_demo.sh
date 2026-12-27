set -u
D=$(cd "$(dirname "$0")" && pwd)
P=$D/probe_http.py
echo '$ docker run -d --name d09-api -p 127.0.0.1:20901:8000 accounts-api:1.0'
docker run -d --name d09-api -p 127.0.0.1:20901:8000 accounts-api:1.0 >/dev/null
sleep 6
echo '$ python3 probe_http.py http://127.0.0.1:20901/docs        (the path the manifest probes)'
python3 $P http://127.0.0.1:20901/docs
echo '$ python3 probe_http.py http://127.0.0.1:20901/health      (a path the app does not have)'
python3 $P http://127.0.0.1:20901/health
echo '$ python3 probe_http.py http://127.0.0.1:20999/docs        (nothing listens on that port)'
python3 $P http://127.0.0.1:20999/docs
echo '$ python3 slow_server.py &      (answers after 3 seconds)'
python3 $D/slow_server.py & SP=$!
sleep 1
echo '$ python3 probe_http.py http://127.0.0.1:20902/ 1           (probe timeout 1 second)'
python3 $P http://127.0.0.1:20902/ 1
echo '$ python3 probe_http.py http://127.0.0.1:20902/ 5           (probe timeout 5 seconds)'
python3 $P http://127.0.0.1:20902/ 5
kill $SP
echo
echo '--- a hung application: freeze the container with docker pause, probe again, unfreeze ---'
echo '$ docker pause d09-api'
docker pause d09-api
echo '$ python3 probe_http.py http://127.0.0.1:20901/docs'
python3 $P http://127.0.0.1:20901/docs
echo '$ docker unpause d09-api'
docker unpause d09-api
python3 $P http://127.0.0.1:20901/docs
echo
echo '$ docker logs d09-api 2>&1 | tail -4'
docker logs d09-api 2>&1 | tail -4
docker rm -f d09-api >/dev/null
