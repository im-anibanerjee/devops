#!/usr/bin/env bash
# the long way to run the Accounts API with its database, using only docker commands
# doc 04 does the same job with one compose file
set -euo pipefail

# every name can be overridden from outside, the defaults are for a machine with internet
NET=${NET:-accounts-net}
DB=${DB:-accounts-db}
API=${API:-accounts-api}
VOL=${VOL:-accounts-pgdata}
DB_IMAGE=${DB_IMAGE:-postgres:16}
API_IMAGE=${API_IMAGE:-accounts-api:1.0}
PORT=${PORT:-8000}
PW=${PW:-testpw-not-real}
PG_ISREADY=${PG_ISREADY:-pg_isready}
INIT_DB=${INIT_DB:-./init_db.py}
URL="postgresql+asyncpg://accounts:$PW@$DB:5432/accounts"

case "${1:-up}" in
  up)
    docker network create "$NET"
    docker volume create "$VOL"
    docker run -d --name "$DB" --network "$NET" \
      -v "$VOL":/var/lib/postgresql/data \
      -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD="$PW" -e POSTGRES_DB=accounts \
      "$DB_IMAGE"
    # wait until the database accepts connections
    until docker exec "$DB" "$PG_ISREADY" -U accounts -d accounts >/dev/null 2>&1; do sleep 1; done
    # create the tables once, from a throwaway container on the same network
    docker run --rm --network "$NET" -e DATABASE_URL="$URL" \
      -v "$(realpath "$INIT_DB")":/code/init_db.py:ro \
      "$API_IMAGE" python3 init_db.py --wait 30
    docker run -d --name "$API" --network "$NET" \
      -p 127.0.0.1:"$PORT":8000 -e DATABASE_URL="$URL" \
      "$API_IMAGE"
    ;;
  down)
    docker rm -f "$API" "$DB"
    docker network rm "$NET"
    ;;
  wipe)
    docker volume rm "$VOL"
    ;;
  *)
    echo "usage: $0 up | down | wipe" >&2
    exit 1
    ;;
esac
