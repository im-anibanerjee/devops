# run the database image twice on a fresh volume that already holds a lost+found folder (what a real disk looks like)
# 1) data directory = the mount point itself  2) data directory = a sub-folder (what accounts-db-statefulset.yaml does with PGDATA)
for mode in mountpoint subfolder; do
  rm -rf /tmp/d11-vol && mkdir -p /tmp/d11-vol/lost+found && chmod 777 /tmp/d11-vol
  if [ $mode = subfolder ]; then P="-e PGDATA=/var/lib/postgresql/data/pgdata"; else P=""; fi
  echo "--- data directory in the $mode"
  docker run -d --name d11-pg $P -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -v /tmp/d11-vol:/var/lib/postgresql/data pgbase:1 >/dev/null
  sleep 8
  docker inspect -f 'status={{.State.Status}} exit={{.State.ExitCode}}' d11-pg
  docker logs d11-pg 2>&1 | grep -E "initdb: error|initdb: detail|initdb: hint|ready to accept" | cut -c1-160
  if [ $mode = subfolder ]; then
    docker top d11-pg -o user,pid,args | head -3 | cut -c1-110
    docker exec d11-pg id -u postgres
    ls -ld /tmp/d11-vol /tmp/d11-vol/pgdata | awk '{print $1, $3, $4, $NF}'
  fi
  docker rm -f d11-pg >/dev/null
done
rm -rf /tmp/d11-vol
