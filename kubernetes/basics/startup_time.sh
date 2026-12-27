# measures how long the accounts-api image needs from "container started" to "GET /docs answers 200"
for run in 1 2 3; do
  docker rm -f d09-start >/dev/null 2>&1
  t0=$(date +%s.%N)
  docker run -d --name d09-start -p 127.0.0.1:20903:8000 accounts-api:1.0 >/dev/null
  while ! curl -s -o /dev/null -f --max-time 1 http://127.0.0.1:20903/docs; do sleep 0.1; done
  t1=$(date +%s.%N)
  echo "run $run: first answer 200 on /docs after $(python3 -c "print(round($t1 - $t0, 2))") seconds"
done
docker rm -f d09-start >/dev/null
