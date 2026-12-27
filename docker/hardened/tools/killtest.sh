# start a container that would run for ten minutes, end it in the given way, and report after 5 seconds
# usage: killtest.sh POLICY WAY      (WAY is: dockerkill, dockerstop or hostkill)
policy=$1; way=$2
docker run -d --name d05-kt --restart "$policy" accounts-api:1.0 sleep 600 >/dev/null
sleep 12
case $way in
  dockerkill) docker kill d05-kt >/dev/null ;;
  dockerstop) docker stop d05-kt >/dev/null ;;
  hostkill) kill -9 $(docker inspect -f '{{.State.Pid}}' d05-kt) ;;
esac
sleep 5
docker inspect d05-kt --format "policy=$policy way=$way -> status={{.State.Status}} restarts={{.RestartCount}}"
docker rm -f d05-kt >/dev/null
