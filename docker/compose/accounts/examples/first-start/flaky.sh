# run from the folder that holds compose.naive.yaml: eight first starts of the naive stack, each from nothing
for i in 1 2 3 4 5 6 7 8; do
  docker compose -p d04-naive -f compose.naive.yaml down -v >/dev/null 2>&1
  docker compose -p d04-naive -f compose.naive.yaml up -d >/dev/null 2>&1
  sleep 5
  echo "first start $i: init says -> $(docker compose -p d04-naive -f compose.naive.yaml ps -a --format '{{.Status}}' init)"
done
