# the docker flags that become the securityContext of the manifest, run on the unchanged accounts-api:1.0 image
echo '$ docker run -d --name d09-sec --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true -p 127.0.0.1:20904:8000 accounts-api:1.0'
docker run -d --name d09-sec --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true -p 127.0.0.1:20904:8000 accounts-api:1.0 >/dev/null
sleep 8
echo '$ curl -s -o /dev/null -w "GET /docs -> %{http_code}\n" http://127.0.0.1:20904/docs'
curl -s -o /dev/null -w "GET /docs -> %{http_code}\n" http://127.0.0.1:20904/docs
echo '$ docker exec d09-sec id'
docker exec d09-sec id
echo '$ docker inspect -f "user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}}" d09-sec'
docker inspect -f "user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}}" d09-sec
echo '$ docker exec d09-sec python3 -c "open(\"/code/x.txt\",\"w\")"     (writing to the root filesystem)'
docker exec d09-sec python3 -c "open('/code/x.txt','w')" 2>&1 | tail -1
echo '$ docker exec d09-sec python3 -c "open(\"/tmp/x.txt\",\"w\").write(\"ok\"); print(\"wrote /tmp/x.txt\")"     (writing to the tmpfs)'
docker exec d09-sec python3 -c "open('/tmp/x.txt','w').write('ok'); print('wrote /tmp/x.txt')"
docker rm -f d09-sec >/dev/null
