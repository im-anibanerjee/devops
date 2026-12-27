# doc 06 section discovery: names inside a docker network (needs docker and pybase:2, or python:3.13-slim on your own machine)
docker network create d06-net
docker run -d --name d06-web1 --network d06-net --network-alias web pybase:2 python3 -m http.server 8000
docker run -d --name d06-web2 --network d06-net --network-alias web pybase:2 python3 -m http.server 8000
sleep 2
docker inspect -f '{{.Name}} {{(index .NetworkSettings.Networks "d06-net").IPAddress}}' d06-web1 d06-web2
docker run --rm --network d06-net pybase:2 python3 -c "
import socket, urllib.request
for name in ('d06-web1', 'web', 'nothing-here'):
    try:
        addrs = sorted({a[4][0] for a in socket.getaddrinfo(name, 8000, socket.AF_INET)})
        print(name, '->', addrs)
    except socket.gaierror as e:
        print(name, '-> lookup failed:', e)
print('GET http://web:8000/ ->', urllib.request.urlopen('http://web:8000/', timeout=3).status)
"
docker rm -f d06-web1 d06-web2 >/dev/null
docker network rm d06-net
