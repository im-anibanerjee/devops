"""
init_db.py: create the Accounts API tables in the database named by DATABASE_URL.

why this file exists:
  the app does not create its own tables, and it has no migrations (no alembic).
  the tests create them with Base.metadata.create_all, and this script does the same job
  for a real database in a container.

how to run it (inside a container made from accounts-api, the app code is in /code):
  python3 init_db.py                 try once, fail if the database is not ready
  python3 init_db.py --wait 30       keep trying for up to 30 seconds, then fail

it is safe to run again and again: create_all only creates tables that do not exist yet.
it reads DATABASE_URL from the environment, like the app does.
"""
import argparse
import asyncio
import sys
import time

from sqlalchemy.ext.asyncio import create_async_engine

from app.config import settings
from app.models import Base


async def create_tables(url: str) -> list[str]:
    engine = create_async_engine(url)
    try:
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
    finally:
        await engine.dispose()
    return sorted(Base.metadata.tables)


def main() -> int:
    parser = argparse.ArgumentParser(description="create the Accounts API tables (idempotent)")
    parser.add_argument("--wait", type=float, default=0, help="seconds to keep retrying while the database is not ready")
    args = parser.parse_args()

    deadline = time.monotonic() + args.wait
    attempt = 0
    while True:
        attempt += 1
        try:
            tables = asyncio.run(create_tables(settings.database_url))
            print(f"init_db: tables ready after {attempt} attempt(s): {', '.join(tables)}")
            return 0
        except (OSError, ConnectionError) as exc:
            # the database is not accepting connections yet
            if time.monotonic() >= deadline:
                print(f"init_db: database not reachable after {attempt} attempt(s): {exc!r}", file=sys.stderr)
                return 1
            print(f"init_db: attempt {attempt} failed ({type(exc).__name__}), retrying in 1 second", flush=True)
            time.sleep(1)


if __name__ == "__main__":
    sys.exit(main())
