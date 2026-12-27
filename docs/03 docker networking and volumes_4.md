# 03 — Docker networking and volumes, part 4 of 5: the data-loss demonstration, the fix, and backups

Part 3 ([part 3](03%20docker%20networking%20and%20volumes_3.md)) showed the three places a container can keep data. This part uses them on a real database: a PostgreSQL container loses every row when it is replaced ([section 8](#8-the-data-loss-demonstration-and-the-fix)), the same database keeps them with a named volume, and the volume is backed up and restored with a throwaway container ([section 9](#9-backing-up-and-restoring-a-volume-with-a-throwaway-container)). Everything was run for real on the shared engine with the stand-in `pgbase:1` of doc 02 (the real equivalent is `postgres:16`); the database password `testpw-not-real` is made up. Part 5 ([part 5](03%20docker%20networking%20and%20volumes_5.md)) continues with who owns the files in a volume.

**Common questions about this part, and where each one is answered:**

- Does my database lose its data when the container is removed? → [section 8](#8-the-data-loss-demonstration-and-the-fix)
- Why did the ids in my table jump after I removed the container? → [section 8](#8-the-data-loss-demonstration-and-the-fix)
- Why does PostgreSQL ignore a new `POSTGRES_PASSWORD`? → [section 8](#8-the-data-loss-demonstration-and-the-fix)
- How do I back up and restore a volume? Which backup kinds exist? → [section 9](#9-backing-up-and-restoring-a-volume-with-a-throwaway-container)

---

## 8. The data-loss demonstration and the fix

### Simple version

A database keeps its tables in files. If those files are inside the container's own disk, replacing the container **destroys the database**. Put the files on a volume, and a new container finds them and carries on. This section does both for real, with real rows.

### Real-life example

Writing an essay on a whiteboard in a rented room, against writing it in a notebook you keep in the luggage store. When the room is cleaned (the container replaced), the whiteboard is wiped; the notebook is still there for the next room.

### Real-world use case

Every deployment replaces containers: a new image version, a crashed host, a scheduled restart. If the database container is replaced without a volume, production loses all its data. This is the most expensive mistake in the Docker part of the series, and the reason a database in Kubernetes is a StatefulSet with a PersistentVolumeClaim ([doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)) and not an ordinary Deployment.

### Technical deep dive — proven for real

![The same database replaced twice, without and with a named volume](../diagrams/doc03_data_loss.png)

**How to read this diagram:** two columns of the same three steps. On the left (no volume): a container is started and two rows are inserted; the container is removed (red: its layer is deleted); a new container from the same image is started and the table does not exist. On the right (volume `d03-pgdata`): the same first step, then removing the container (amber: the container is gone and the volume stays), then a new container on the same volume that shows both rows and accepts a third.

**1. A database with no volume.** The stand-in `pgbase:1` declares no volume. A container is started, a table is made, two rows are inserted, and the container is removed. A new container is started from the same image with the same settings:

```
$ docker run -d --name d03-pg1 -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
e9ec8a8885b017800112af03528b2642108fa03ce670b077e7318f89dc47c591
$ docker inspect d03-pg1 --format 'mounts: {{json .Mounts}}'
mounts: []
$ docker exec d03-pg1 psql -U accounts -d accounts -c "create table notes (id serial primary key, body text)" -c "insert into notes (body) values ('first row'), ('second row')" -c 'select * from notes'
CREATE TABLE
INSERT 0 2
 id |    body    
----+------------
  1 | first row
  2 | second row
(2 rows)

$ docker rm -f d03-pg1
d03-pg1
$ docker run -d --name d03-pg2 -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
9daedbba052a39f92e7d0b76ab3c4c8db5fa2ddc2880372d4e2ea95ae0b94bff
$ docker exec d03-pg2 psql -U accounts -d accounts -c 'select * from notes'
ERROR:  relation "notes" does not exist
LINE 1: select * from notes
                      ^
$ docker rm -f d03-pg2
d03-pg2
```

**How to read this output, step by step:**

- `docker inspect ... .Mounts` prints `mounts: []`: nothing is mounted; PostgreSQL's data folder is inside the container's own layer.
- `create table`, `insert` and `select` work and print the two rows.
- After `docker rm -f` and a brand-new container, `select * from notes` fails with `ERROR:  relation "notes" does not exist`. The database server started, accepted the login, and had never heard of the table. **All the data is gone**, with no warning at any point.

**2. What the real `postgres` image does differently, and why it is no better.** The real `postgres:16` image declares its data folder as a volume (read from the image's Dockerfile on GitHub, https://github.com/docker-library/postgres/blob/master/16/bookworm/Dockerfile; not run here). The stand-in does not, so a one-line image was built to imitate that declaration, `FROM pgbase:1` plus `VOLUME /var/lib/postgresql/data`:

```
$ cat /tmp/d03-pgv/Dockerfile
FROM pgbase:1
# the official postgres image declares its data folder as a volume, this line copies that
VOLUME /var/lib/postgresql/data
$ docker build -q -t d03-pgv:1 /tmp/d03-pgv
sha256:c45c9ea8153fac79891a90d0e1c3fdfad0e71ce073689ad2c568bcf1a6f3189c
$ docker run -d --name d03-pg3 -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts d03-pgv:1
61ec1b9e0b53cbe93c8ebe92228d2ed2f3b61e6e03859a9b1d048955000c6f9c
$ docker inspect d03-pg3 --format '{{range .Mounts}}{{.Type}} {{.Name}} -> {{.Destination}}{{end}}'
volume a15479934f5c78e5ba995dd9d38b2c4124cdb4b16dd15f9cf1f1de5188f1ebcf -> /var/lib/postgresql/data
$ docker exec d03-pg3 psql -U accounts -d accounts -c "create table notes (id serial primary key, body text)" -c "insert into notes (body) values ('row in an anonymous volume')"
CREATE TABLE
INSERT 0 1
$ docker rm -f d03-pg3
d03-pg3
$ docker volume ls --filter name=a15479934f5c78e5ba995dd9d38b2c4124cdb4b16dd15f9cf1f1de5188f1ebcf --format '{{.Name}} still exists'
a15479934f5c78e5ba995dd9d38b2c4124cdb4b16dd15f9cf1f1de5188f1ebcf still exists
$ docker run -d --name d03-pg4 -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts d03-pgv:1
3487756fc53272eb249497e5f15458a9665d132637caee089a464b56fe350d01
$ docker exec d03-pg4 psql -U accounts -d accounts -c 'select * from notes' 2>&1
ERROR:  relation "notes" does not exist
LINE 1: select * from notes
                      ^
$ docker inspect d03-pg4 --format '{{range .Mounts}}{{.Name}}{{end}}' | grep -c a15479934f5c78e5ba995dd9d38b2c4124cdb4b16dd15f9cf1f1de5188f1ebcf
0
$ docker rm -fv d03-pg4
d03-pg4
$ docker run --rm -v a15479934f5c78e5ba995dd9d38b2c4124cdb4b16dd15f9cf1f1de5188f1ebcf:/old d03-tools:1 python3 -c "import os; print(sorted(os.listdir('/old'))[:6])"
['PG_VERSION', 'base', 'global', 'pg_commit_ts', 'pg_dynshmem', 'pg_hba.conf']
```

**How to read this output, step by step:**

- The Dockerfile has one new line, `VOLUME ...`, which says "this folder is a volume". The comment line states that it copies what the real image does.
- A container from it gets an **anonymous volume** (`volume a1547993... -> /var/lib/postgresql/data`). A table and a row are written into it.
- After `docker rm -f` the volume **still exists**: the data is physically safe. But a new container from the same image gets a **new** anonymous volume (a grep of its mounts for the old name counts `0`), and `select * from notes` fails again: `relation "notes" does not exist`.
- The old volume holds the real cluster: the last command mounts it in a throwaway container and lists `PG_VERSION`, `base`, `global`, ... The data is not lost; it is orphaned: nobody asks for it, nobody remembers its random name. **An anonymous volume saves the bytes, and loses the database in practice.** The fix is a volume with a name you choose.

**3. The fix: a named volume.** The same steps, with `-v d03-pgdata:/var/lib/postgresql/data`:

```
$ docker volume create d03-pgdata
d03-pgdata
$ docker run -d --name d03-pg5 -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
3c76f58b4abd9db5742e0b1a1584f9810aec7b8d929c288fb42dc857b33fb2fa
$ docker exec d03-pg5 psql -U accounts -d accounts -c "create table notes (id serial primary key, body text)" -c "insert into notes (body) values ('first row'), ('second row')" -c 'select * from notes'
CREATE TABLE
INSERT 0 2
 id |    body    
----+------------
  1 | first row
  2 | second row
(2 rows)

$ docker rm -f d03-pg5
d03-pg5
$ docker volume ls --filter name=^d03-pgdata --format '{{.Name}} still exists'
d03-pgdata still exists
$ docker run -d --name d03-pg6 -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
b7f4b7774e7c614cf76f187e1cbdb3c3b6d8d103e864d83e41dc68beb8dc4698
$ docker exec d03-pg6 psql -U accounts -d accounts -c "insert into notes (body) values ('third row, after the replacement')" -c 'select * from notes'
INSERT 0 1
 id |               body               
----+----------------------------------
  1 | first row
  2 | second row
 34 | third row, after the replacement
(3 rows)

$ docker logs d03-pg6 2>&1 | head -5
2026-12-27 12:10:34.141 UTC [1] LOG:  starting PostgreSQL 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1) on x86_64-pc-linux-gnu, compiled by gcc (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0, 64-bit
2026-12-27 12:10:34.146 UTC [1] LOG:  listening on IPv4 address "0.0.0.0", port 5432
2026-12-27 12:10:34.146 UTC [1] LOG:  could not create IPv6 socket for address "::": Address family not supported by protocol
2026-12-27 12:10:34.152 UTC [1] LOG:  listening on Unix socket "/var/run/postgresql/.s.PGSQL.5432"
2026-12-27 12:10:34.154 UTC [16] LOG:  database system was interrupted; last known up at 2026-12-27 12:10:32 UTC
$ docker rm -f d03-pg6
d03-pg6
```

**How to read this output, step by step:**

- `docker volume create d03-pgdata`, then a container that mounts it at PostgreSQL's data folder, with the same three settings as before. Two rows are inserted.
- After `docker rm -f` the volume **still exists**. A new container (`d03-pg6`) started on the same volume finds the table: it prints the two old rows, and a third row inserted just now. **The database survived the replacement of its container.**
- A real surprise: the third row has the id **34**, not 3. The log below it explains the start: `database system was interrupted; last known up at ...`. `docker rm -f` kills the container with SIGKILL, so PostgreSQL did not shut down cleanly, and on the next start it recovered by replaying its write-ahead log. No row was lost, but the counter behind `serial` ids was moved forward by 32. That jump is a known PostgreSQL behaviour (it reserves counter values in groups ahead of time); this run shows the gap of 32 and the crash-recovery message, and it does not prove the reservation mechanism itself.

**4. `docker stop` against `docker rm -f`.** The same volume, now with a graceful stop:

```
$ docker run -d -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts --name d03-pg8 pgbase:1
ffdae41e271a8775207a9e661827af18a849dd6f85b37158f31d667223ffeaa2
$ docker exec d03-pg8 psql -U accounts -d accounts -c "insert into notes (body) values ('before a clean stop')" -c 'select max(id) from notes'
INSERT 0 1
 max 
-----
  67
(1 row)

$ docker stop d03-pg8
d03-pg8
$ docker logs d03-pg8 2>&1 | grep -E 'shutting down|shut down|received'
2026-12-27 12:10:38.993 UTC [14] LOG:  database system was not properly shut down; automatic recovery in progress
2026-12-27 12:10:40.415 UTC [1] LOG:  received fast shutdown request
2026-12-27 12:10:40.427 UTC [12] LOG:  shutting down
2026-12-27 12:10:40.445 UTC [1] LOG:  database system is shut down
$ docker run -d -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts --name d03-pg9 pgbase:1
a0d360b679592520b10302724367d138cf3160fae57274e0abcfd426fb17d288
$ docker exec d03-pg9 psql -U accounts -d accounts -c "insert into notes (body) values ('after a clean stop')" -c 'select id, body from notes order by id'
INSERT 0 1
 id |               body               
----+----------------------------------
  1 | first row
  2 | second row
 34 | third row, after the replacement
 67 | before a clean stop
 68 | after a clean stop
(5 rows)

$ docker logs d03-pg9 2>&1 | grep -E 'interrupted|shut down|recovery'
2026-12-27 12:10:41.017 UTC [15] LOG:  database system was shut down at 2026-12-27 12:10:40 UTC
```

**How to read this output, step by step:**

- The first container (`d03-pg8`) on the volume logs `database system was not properly shut down; automatic recovery in progress`: the previous container had been killed (point 3). Its insert gets id **67**: another jump of 32 (34, plus 1, plus 32).
- `docker stop` sends the image's **stop signal**, which the image sets to SIGINT ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters) and [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) explain stop signals). The log shows `received fast shutdown request`, `shutting down`, `database system is shut down`: a clean stop.
- The next container (`d03-pg9`) logs `database system was shut down at ...` (no recovery), and its insert gets id **68**, one after 67: **no gap**. The table lists all five rows.
- Lesson: `docker stop` (or Compose's `down`) lets the database finish and flush; `docker rm -f` is the emergency tool. Both keep the data on a volume, and only the clean one keeps it tidy. The grace period before `docker stop` gives up and kills is ten seconds by default, and a big database may need more (`--stop-timeout`, not run here).

**5. The password setting is read only once.** A container was started on the existing volume with a **different** `POSTGRES_PASSWORD`:

```
$ docker run -d --name d03-pg7 -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=a-different-made-up-password -e POSTGRES_DB=accounts pgbase:1
6266102aac3199da702020de497beae3a14072bc0dbf7a2e2d2b6feb3bad57da
$ docker exec -e PGPASSWORD=testpw-not-real d03-pg7 psql -h 127.0.0.1 -U accounts -d accounts -c 'select count(*) from notes'
 count 
-------
     3
(1 row)

$ docker exec -e PGPASSWORD=a-different-made-up-password d03-pg7 psql -h 127.0.0.1 -U accounts -d accounts -c 'select count(*) from notes' 2>&1
psql: error: connection to server at "127.0.0.1", port 5432 failed: FATAL:  password authentication failed for user "accounts"
```

**How to read this output, step by step:**

- The container starts. A query with the **old** password (`testpw-not-real`) works and counts 3 rows.
- A query with the **new** password fails: `password authentication failed for user "accounts"`. The setting `POSTGRES_PASSWORD` is used only when the data folder is empty and the cluster is created (the stand-in's entrypoint checks for `PG_VERSION`; the real image works the same way). With an existing volume it is ignored. To change a password, change it inside PostgreSQL, and to start from scratch, remove the volume on purpose. [Doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) covers how to pass secrets properly. (The two `psql` calls use `-h 127.0.0.1` to force password checking over TCP; over the local socket this server accepts the login without a password, which is how the first demos in part 2 ran.)

**6. Rules that follow.** (a) A database container always gets a named volume. (b) Never share one data folder between two **running** PostgreSQL servers (not run here; the server refuses with a lock file, and two servers on one folder is how a cluster is destroyed). (c) The volume outlives the Compose project, so `docker compose down` keeps data and `down -v` deletes it ([doc 04 section 8](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)). (d) In Kubernetes the same job is done by a PersistentVolumeClaim ([doc 11 section 5](11%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)).

### Connecting back

The simple version said the files must be on a volume, or replacing the container destroys the database. The first run did exactly that (relation does not exist), the second showed that an anonymous volume keeps the bytes and loses the database, and the third kept the rows across a replacement. The whiteboard-and-notebook example matches: the whiteboard is the container layer, the notebook is `d03-pgdata`. The id jump and the ignored password are the two things the volume also taught: the data has a history of its own, and it was written by the first container, not the last one.

---

## 9. Backing up and restoring a volume with a throwaway container

### Simple version

A volume is only a folder that Docker looks after. To back it up, start a small **helper container** that has the volume in one hand and a folder of your computer in the other, and let it pack the volume into one archive file. To restore, make a new empty volume and unpack the archive into it. The helper is thrown away when it is done.

### Real-life example

Photocopying the contents of the luggage store. You send a clerk (the throwaway container) with a photocopier, they copy the bag's contents into a folder at the front desk (your host folder) and go home. To restore, a clerk takes the copy and fills a new empty bag in a new locker.

### Real-world use case

Backups of volumes are part of running any database. The same pattern is used for moving data to another machine, for making a copy for testing, and for taking a safety copy before an upgrade. In Kubernetes the equivalents are a CronJob that runs a dump ([doc 11 section 7](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)) and storage snapshots (not run here).

### Technical deep dive — proven for real

**1. Two kinds of backup.** A **file-level backup** copies the database's data folder; it is simple and fast, and is only safe when the database is **stopped** (a copy of files that are changing can be unusable; the general rule, not run here). A **logical backup** (`pg_dump`) asks the running server for a text description of its tables and rows; it is safe while the database runs, and it works across PostgreSQL versions. Both are shown.

**2. A file-level backup with a throwaway container.** The database container was stopped (the end of the previous section). A helper container mounts the volume **read-only** at `/source` and a host folder at `/backup`, and writes one compressed archive. The stand-in image has no `tar` command, so Python's `tarfile` module does the job; on a normal image the command would be `tar czf /backup/pgdata.tar.gz -C /source .`:

```
$ mkdir -p /tmp/d03-backup && cd /tmp/d03-backup && rm -f pgdata.tar.gz
$ docker run --rm -v d03-pgdata:/source:ro -v /tmp/d03-backup:/backup d03-tools:1 python3 -c 'import tarfile; t = tarfile.open("/backup/pgdata.tar.gz", "w:gz"); t.add("/source", arcname="."); t.close(); print("backup written")'
backup written
$ ls -l /tmp/d03-backup
total 6412
-rw-r--r-- 1 root root 6565342 Dec 27 12:10 pgdata.tar.gz
$ python3 -c "import tarfile; t = tarfile.open('/tmp/d03-backup/pgdata.tar.gz'); m = t.getmembers(); print(len(m), 'entries; first three:', [x.name for x in m[:3]], 'uid, gid and mode of PG_VERSION:', [(x.uid, x.gid, oct(x.mode)) for x in m if x.name == './PG_VERSION'])"
1301 entries; first three: ['.', './PG_VERSION', './base'] uid, gid and mode of PG_VERSION: [(999, 999, '0o600')]
$ docker volume create d03-pgdata-copy
d03-pgdata-copy
$ docker run --rm -v d03-pgdata-copy:/restore -v /tmp/d03-backup:/backup:ro d03-tools:1 python3 -c 'import tarfile; t = tarfile.open("/backup/pgdata.tar.gz"); t.extractall("/restore", filter="fully_trusted"); print("restored")'
restored
$ docker run --rm -v d03-pgdata-copy:/restore d03-tools:1 python3 -c "import os; print(sorted(os.listdir('/restore')))"
['PG_VERSION', 'base', 'global', 'pg_commit_ts', 'pg_dynshmem', 'pg_hba.conf', 'pg_ident.conf', 'pg_logical', 'pg_multixact', 'pg_notify', 'pg_replslot', 'pg_serial', 'pg_snapshots', 'pg_stat', 'pg_stat_tmp', 'pg_subtrans', 'pg_tblspc', 'pg_twophase', 'pg_wal', 'pg_xact', 'postgresql.auto.conf', 'postgresql.conf', 'postmaster.opts']
$ docker run --rm -v d03-pgdata-copy:/restore d03-tools:1 python3 -c "import os; print(sorted(os.listdir('/restore'))[:5], os.stat('/restore/PG_VERSION').st_uid)"
['PG_VERSION', 'base', 'global', 'pg_commit_ts', 'pg_dynshmem'] 999
$ docker run -d --name d03-pg10 -v d03-pgdata-copy:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
5c268d002785cfdb5600df51f10379956275c93ad00bda2e86a9de2d774ae194
$ docker exec d03-pg10 psql -U accounts -d accounts -c 'select count(*) as rows_in_the_copy from notes'
 rows_in_the_copy 
------------------
                5
(1 row)
```

**How to read this output, step by step:**

- The helper prints `backup written` and is removed (`--rm`). The archive is `pgdata.tar.gz` of about 6.5 MB on the host. The volume is mounted `:ro`: a backup tool should not be able to change what it copies.
- Listing the archive from the host shows 1301 entries, starting with `.`, `./PG_VERSION`, `./base`. The archive records the owner of each file: `PG_VERSION` is uid 999, gid 999, mode `0o600` (read and write for the owner only). That detail matters for the restore, and [section 10](03%20docker%20networking%20and%20volumes_5.md#10-who-owns-the-data-users-permissions-and-volumes) explains it.
- `docker volume create d03-pgdata-copy` makes the new empty volume, and a second helper unpacks the archive into it (`filter="fully_trusted"` is a setting of Python's `tarfile` that says "keep owners and permissions as recorded"; it is acceptable here because the archive was made a moment ago by the first helper, and not for archives from strangers).
- The next lines list the restored volume: the files of a PostgreSQL cluster, and `os.stat(...).st_uid` prints `999`: **the owner survived the round trip**, because the helper ran as root.
- A database container started on the restored volume answers `rows_in_the_copy 5`: all five rows of the original. **The restore was tested by really using it**, which is the only kind of backup test that counts.

**3. A logical backup over the network.** A throwaway container on `d03-net` (the network of [section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name)) runs `pg_dump` against the database **by name**, while the database is running, and writes the dump to a host file. The tool is the one in the database image, started with `--entrypoint` to skip the image's own start-up script, and the made-up password is passed with `PGPASSWORD`:

```
$ docker network create d03-net 2>&1 | head -1
Error response from daemon: network with name d03-net already exists
$ docker run -d -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts --network d03-net --name d03-db pgbase:1
3761eb34690b1848b01313caa424658c2ffa662f09b40e615626bc3f0bbbf4e5
$ docker run --rm --network d03-net -e PGPASSWORD=testpw-not-real --entrypoint /usr/lib/postgresql/16/bin/pg_dump pgbase:1 -h d03-db -U accounts -d accounts --table=notes > /tmp/d03-backup/notes.sql; wc -l /tmp/d03-backup/notes.sql; grep -E '^(CREATE TABLE|COPY)' /tmp/d03-backup/notes.sql; sed -n '/^COPY/,/^\\./p' /tmp/d03-backup/notes.sql
99 /tmp/d03-backup/notes.sql
CREATE TABLE public.notes (
COPY public.notes (id, body) FROM stdin;
COPY public.notes (id, body) FROM stdin;
1	first row
2	second row
34	third row, after the replacement
67	before a clean stop
68	after a clean stop
\.
```

**How to read this output, step by step:**

- The network already existed, so `docker network create` says so (the line is harmless). The database container is started on the volume and `d03-net`, and a throwaway container runs `pg_dump -h d03-db ...` with its output redirected to `/tmp/d03-backup/notes.sql` on the host.
- `wc -l` says the dump has 99 lines. The `grep` lines show the two statements that matter: `CREATE TABLE public.notes (` and `COPY public.notes (id, body) FROM stdin;` (the second printed twice, because the `sed` range after it starts at the same line).
- The `sed` range prints the data: five rows, tab-separated, ending with `\.`. Ids 1, 2, 34, 67, 68 are exactly the ones of [section 8](#8-the-data-loss-demonstration-and-the-fix). **A logical backup is plain text you can read.** Restoring it is `psql ... < notes.sql` into an empty database (not run here).

**4. What to keep in mind.**

| | file-level (archive of the folder) | logical (`pg_dump`) |
|---|---|---|
| database must be stopped | yes | no |
| across PostgreSQL versions | no, same major version | yes |
| readable | no | yes, SQL text |
| size for a big database | smaller and faster to restore | larger, slower to restore |
| run here | yes, with a restore tested | yes, restore not run |

Keep backups **off** the machine that holds the volume, make them on a schedule, and test the restore. This doc made one backup by hand, which is not a backup policy.

**5. A warning for shared machines.** `docker volume prune` can delete data volumes ([section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data) point 7), and `docker volume rm` deletes for good with no trash can. The demo volumes of this doc are named `d03-...` and were removed one by one by name, because other people's volumes live on the same engine.

### Connecting back

The simple version said a helper container carries the volume's content to a host folder and back. The `ac` run did that with a `tarfile` helper and proved it by starting a database on the restored volume, and the dump run showed the other kind, a text copy made over the network by the name `d03-db`. The photocopy example is the archive (a copy that can be put into a new bag), and the owner and mode recorded in it lead into the next part, which is about who owns the files in a volume.
