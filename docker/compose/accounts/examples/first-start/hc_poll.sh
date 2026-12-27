docker run -d --name d04-hc-db -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1 >/dev/null
s=$(date +%s.%N); last=""
for i in $(seq 1 120); do
  t=$(echo "$(date +%s.%N) - $s" | bc)
  a=$(docker exec d04-hc-db /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts 2>&1 | sed 's/.*- //')
  b=$(docker exec d04-hc-db /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts 2>&1 | sed 's/.*- //')
  cur="socket: $a | network: $b"
  if [ "$cur" != "$last" ]; then printf "%5.1fs  %s\n" $t "$cur"; last="$cur"; fi
  if [ "$a" = "accepting connections" ] && [ "$b" = "accepting connections" ]; then n=$((n+1)); [ "${n:-0}" -ge 3 ] && break; fi
done
docker rm -f d04-hc-db >/dev/null
