# run a container that exits with the given code after one second, under a restart policy, and report every 3 seconds
# usage: restarts.sh NAME POLICY EXIT_CODE
name=$1; policy=$2; code=$3
docker run -d --name "$name" --restart "$policy" accounts-api:1.0 sh -c "sleep 1; exit $code" >/dev/null
for t in 3 6 9 12; do
  sleep 3
  docker inspect "$name" --format "  after ${t}s: status={{.State.Status}} restarts={{.RestartCount}}"
done
docker rm -f "$name" >/dev/null
