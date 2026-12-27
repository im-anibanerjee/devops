# docker health checks on the accounts-api image: the same /docs check as the probes of the manifest, and a wrong path.
# docker only MARKS a container unhealthy; it does not restart it (a Kubernetes liveness probe does).
for name_path in good:/docs bad:/health; do
  n=${name_path%%:*}; p=${name_path#*:}
  echo "\$ docker run -d --name d09-hc-$n --health-cmd 'python3 -c \"...urlopen(http://127.0.0.1:8000$p)...\"' --health-interval 3s --health-retries 3 --health-timeout 3s accounts-api:1.0"
  docker run -d --name d09-hc-$n --health-cmd "python3 -c 'import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000$p\", timeout=2)'" --health-interval 3s --health-retries 3 --health-timeout 3s --health-start-period 0s accounts-api:1.0 >/dev/null
done
sleep 20
echo '$ docker inspect -f "{{.Name}} health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc-good d09-hc-bad'
docker inspect -f "{{.Name}} health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc-good d09-hc-bad
echo '$ docker inspect -f "{{range .State.Health.Log}}{{.ExitCode}} {{end}}" d09-hc-bad     (exit code of each recent check)'
docker inspect -f "{{range .State.Health.Log}}{{.ExitCode}} {{end}}" d09-hc-bad
docker rm -f d09-hc-good d09-hc-bad >/dev/null
