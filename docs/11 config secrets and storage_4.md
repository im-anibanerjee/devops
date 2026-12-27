# 11 — ConfigMaps, Secrets, volumes and StatefulSets, part 4 of 5: Jobs and CronJobs

[Part 3](11%20config%20secrets%20and%20storage_3.md) covered programs that run forever and remember things. This part covers the other kind of workload, the one that is **meant to finish**: a **Job** runs a task until it succeeds (create the database tables, send a report), and a **CronJob** starts Jobs on a timetable. The section follows the method of the rest of the doc: the manifests are validated offline, the retry idea is run with Docker for real, a teaching simulation applies the documented counting rules to the real files, a real library computes the schedule, and what needs a cluster is said not to have run. The schema Job of the Accounts API is owned by [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version); this part gives its vocabulary.

**Common questions about this part, and where each one is answered:**

- What is a Job, and what do `completions`, `backoffLimit` and `restartPolicy` mean? → [section 7](#7-jobs-and-cronjobs)
- What is a CronJob, and what does `concurrencyPolicy` decide? → [section 7](#7-jobs-and-cronjobs)
- What does `0 6 * * *` mean, and what are the next run times? → [section 7](#7-jobs-and-cronjobs)
- How is the database schema created in Kubernetes? → [section 7](#7-jobs-and-cronjobs)
- Where is every helper file of this doc shown in full, line by line? → [section 8](#8-every-helper-file-of-this-doc-in-full)

---

## 7. Jobs and CronJobs

### Simple version

A Deployment keeps programs **running forever**. A **Job** runs a program **until it finishes successfully** and then stops: create the database tables, send a report, convert a file. You say how many times it must succeed (`completions`), how many may run at once (`parallelism`), and how many failures you will accept before giving up (`backoffLimit`). A **CronJob** is a Job on a **timetable**: it creates a new Job every day at 06:00, or every 15 minutes. Both need a Pod that ends: its `restartPolicy` must be `OnFailure` or `Never`, never `Always`.

### Real-life example

A Job is a **work order**: "paint the fence, done when painted"; the painter may come back if the paint runs out (a retry), and the manager gives up after a few failed visits (`backoffLimit`). A CronJob is the **standing order** on the office wall: "every morning at 06:00, someone prints the day's invoices"; and if yesterday's printing is still running, the rule says what to do (wait, skip, or stop the old one).

### Real-world use case

The Accounts API needs its tables before it can answer: the app does **not** create them by itself ([doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)). In Compose a one-shot `init` service runs `init_db.py` and exits. In Kubernetes the same step is a **Job** that runs the same script inside the Accounts API image; [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) owns that Job and the real-world pattern around it (migration tools such as Alembic, ordering against the database). The toy CronJob of this doc, `recurring-bills`, is the shape of the Shared Wallet project's "create recurring bills every morning" task; it is **not** part of the Accounts API.

### Technical deep dive — validated manifests, a real retry run, a simulation and a real schedule calculation

![CronJob makes Jobs, a Job makes Pods until the work is done](../diagrams/doc11_jobs_cron.png)

**How to read this diagram:** from left to right. The purple **CronJob** `recurring-bills` (schedule `0 6 * * *`, policy `Forbid`) creates, at **06:00 each day**, the amber **Job** (`completions: 1`, `backoffLimit: 2`). The Job creates Pods until the work succeeds: **Pod 1** and **Pod 2** are red (failed, exit 1) and **Pod 3** is green (succeeded), after which the Job on the right turns green: **Complete**. The first note says a failed Pod counts against `backoffLimit`: with a limit of 2, one more failure would have made the Job **Failed**. The second note names the three values of `concurrencyPolicy`. (With `restartPolicy: OnFailure` the retry happens as a **container restart inside the same Pod**; with `Never` each retry is a **new Pod**, as drawn. The counting idea is the same.)

**1. The Job manifest** (`kubernetes/config/jobs/job-toy.yaml`, a toy that prints one line):

```
 1  apiVersion: batch/v1
 2  kind: Job
 3  metadata:
 4    name: toy-batch
 5    namespace: accounts-dev
 6  spec:
 7    completions: 3
 8    parallelism: 1
 9    backoffLimit: 4
10    activeDeadlineSeconds: 300
11    ttlSecondsAfterFinished: 600
12    template:
13      spec:
14        restartPolicy: OnFailure
15        containers:
16          - name: worker
17            image: python:3.13-slim
18            command: ["python", "-c", "print('one unit of work done')"]
```

**What each line does:**

- Lines 1 and 2: a `Job` from the group `batch/v1`; lines 3 to 5 name it and set its namespace.
- Line 7, `completions: 3`: the Job is **Complete** after three successful Pods. The default is 1.
- Line 8, `parallelism: 1`: at most one Pod at a time, so the three run one after another.
- Line 9, `backoffLimit: 4`: after more than four failures the Job is marked **Failed**. The documented default is 6; the API server also waits longer between retries each time (an exponential back-off).
- Line 10, `activeDeadlineSeconds: 300`: a **hard time limit** for the whole Job; past it, the Job is stopped and marked Failed whatever `backoffLimit` says.
- Line 11, `ttlSecondsAfterFinished: 600`: delete the finished Job and its Pods 10 minutes after it ends, so they do not pile up.
- Lines 12 to 18, `template`: an ordinary Pod template. Line 14, `restartPolicy: OnFailure`: restart the container in the same Pod if it fails. A Job's Pod may use only `OnFailure` or `Never`; the documentation says `Always` is not allowed.
- Lines 16 to 18: the container and its command, which prints `one unit of work done`.

The file passes the strict check, and part 1 ([section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)) showed two of its broken copies: `backoffLimit` misspelled as `backofLimit` is rejected, and, a real finding, **`restartPolicy: Always` passes the schema check**, because the schema only knows that the field is a string; the API server of a real cluster would reject it when you apply the file.

**2. The retry rule with Docker, run for real.** Docker's `--restart on-failure:N` restarts a container that exits with an error, at most N times: the same idea as `restartPolicy: OnFailure` with a retry budget. A small script (`flaky.py`) counts its attempts in a file on a volume and fails until it reaches the attempt number given on the command line:

```
1  import os, sys
2  p = "/state/count"
3  n = int(open(p).read()) + 1 if os.path.exists(p) else 1
4  open(p, "w").write(str(n))
5  if n < int(sys.argv[1]):
6      print(f"attempt {n}: failing on purpose"); sys.exit(1)
7  print(f"attempt {n}: the work is done"); sys.exit(0)
```

**What each line does:**

- Line 2: the counter file, on a volume, so it survives container restarts (a restart gives the container a fresh file system).
- Lines 3 and 4: read the count (or start at 0), add one, write it back.
- Lines 5 and 6: if this attempt is below the wanted number, print "failing on purpose" and exit with code 1 (an error).
- Line 7: otherwise print that the work is done and exit with code 0 (success).

```
--- succeeds on the 3rd attempt, retry budget 3 (like backoffLimit with restartPolicy OnFailure)
$ docker run -d --name d11-job --restart on-failure:3 -v d11-state:/state d11-flaky:1 3
$ docker logs d11-job
attempt 1: failing on purpose
attempt 2: failing on purpose
attempt 3: the work is done
$ docker inspect -f "status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}" d11-job
status=exited exit=0 restarts=2

--- would need 9 attempts but the budget is 3 retries (like backoffLimit exhausted: the Job is Failed)
$ docker run -d --name d11-job --restart on-failure:3 -v d11-state:/state d11-flaky:1 9
$ docker logs d11-job
attempt 1: failing on purpose
attempt 2: failing on purpose
attempt 3: failing on purpose
attempt 4: failing on purpose
$ docker inspect -f "status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}" d11-job
status=exited exit=1 restarts=3
```

**How to read this output:** the first container is told to succeed on attempt 3 and has a budget of 3 retries: attempts 1 and 2 fail, attempt 3 succeeds, and `docker inspect` says `status=exited exit=0 restarts=2` (two restarts, ended well). The second needs 9 attempts but has the same budget: **four attempts** happened (the first run plus three retries), the last one still failed, and the container stays down with `exit=1 restarts=3`: the budget is spent. That is a Job reaching its limit and being marked **Failed**: with `backoffLimit: N` the Job allows **N retries, so N + 1 attempts** in total. (Kubernetes adds a growing wait between retries; Docker's restart policy has its own delay; neither delay is measured here.)

**3. The counting rules on the real file: a simulation.** The numbers are read from the real Job and CronJob; the Pod outcomes are scripted. **TEACHING SIMULATION, not a cluster, not Kubernetes output**:

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # an attempt is a new pod with restartPolicy Never, and a container restart inside the same pod with OnFailure; the counting idea is the same.
 3  # the numbers (completions, parallelism, backoffLimit, concurrencyPolicy) are read from the REAL manifests;
 4  # the pod outcomes are scripted. usage: python3 job_sim.py jobs/job-toy.yaml jobs/cronjob-recurring-bills.yaml
 5  import sys, yaml
 6  job = yaml.safe_load(open(sys.argv[1])); cj = yaml.safe_load(open(sys.argv[2]))
 7  s = job["spec"]; comp, par, limit = s["completions"], s["parallelism"], s["backoffLimit"]
 8  print(f"job {job['metadata']['name']}: completions={comp} parallelism={par} backoffLimit={limit} restartPolicy={s['template']['spec']['restartPolicy']}")
 9
10  def run_job(outcomes):
11      done = failed = 0; script = list(outcomes); n = 0
12      while done < comp:
13          wave = min(par, comp - done)
14          for _ in range(wave):
15              n += 1; ok = script.pop(0) if script else True
16              print(f"  attempt {n}: {'Succeeded' if ok else 'Failed'}")
17              if ok: done += 1
18              else:
19                  failed += 1
20                  if failed > limit:
21                      print(f"  failures {failed} > backoffLimit {limit}: the Job is marked Failed, no more attempts"); return
22      print(f"  {done} of {comp} completions reached: the Job is Complete (failed attempts along the way: {failed})")
23
24  print("run 1: every pod succeeds");  run_job([])
25  print("run 2: pod 2 fails once");    run_job([True, False])
26  print("run 3: every pod fails");     run_job([False] * 9)
27
28  pol = cj["spec"]["concurrencyPolicy"]
29  print(f"\ncronjob {cj['metadata']['name']}: schedule {cj['spec']['schedule']!r} concurrencyPolicy={pol}")
30  print("a run is still going (a slow day) when the next tick arrives:")
31  for p in ["Allow", "Forbid", "Replace"]:
32      what = {"Allow": "start the new Job too: two run at once",
33              "Forbid": "skip the new tick: the old Job keeps going",
34              "Replace": "cancel the old Job and start the new one"}[p]
35      print(f"  {p:8} -> {what}" + ("   <- the manifest's choice" if p == pol else ""))
```

**What each part does:**

- Lines 6 to 8: read the two real files and print the Job's numbers.
- Lines 10 to 22, `run_job`: keep running attempts, `parallelism` at a time, until `completions` successes; count each failure; line 20 is the rule: **more failures than `backoffLimit` means Failed**; line 22 is success.
- Lines 24 to 26: three scripted runs: all succeed; the second attempt fails once; every attempt fails.
- Lines 28 to 35: print what each `concurrencyPolicy` does when the previous Job is still running, and mark the policy of the real manifest.

```
job toy-batch: completions=3 parallelism=1 backoffLimit=4 restartPolicy=OnFailure
run 1: every pod succeeds
  attempt 1: Succeeded
  attempt 2: Succeeded
  attempt 3: Succeeded
  3 of 3 completions reached: the Job is Complete (failed attempts along the way: 0)
run 2: pod 2 fails once
  attempt 1: Succeeded
  attempt 2: Failed
  attempt 3: Succeeded
  attempt 4: Succeeded
  3 of 3 completions reached: the Job is Complete (failed attempts along the way: 1)
run 3: every pod fails
  attempt 1: Failed
  attempt 2: Failed
  attempt 3: Failed
  attempt 4: Failed
  attempt 5: Failed
  failures 5 > backoffLimit 4: the Job is marked Failed, no more attempts

cronjob recurring-bills: schedule '0 6 * * *' concurrencyPolicy=Forbid
a run is still going (a slow day) when the next tick arrives:
  Allow    -> start the new Job too: two run at once
  Forbid   -> skip the new tick: the old Job keeps going   <- the manifest's choice
  Replace  -> cancel the old Job and start the new one
```

**How to read this output:** with `completions=3 parallelism=1 backoffLimit=4`, **run 1** needs three attempts and all succeed. In **run 2** attempt 2 fails: the Job still reaches 3 completions, at the cost of a fourth attempt, and reports one failure. In **run 3** every attempt fails: after the **fifth** failure (more than 4) the Job is marked **Failed** with no more attempts: the same N + 1 arithmetic as the Docker run. The last block lists the three policies for a slow day, and marks `Forbid` as the manifest's choice.

**4. The CronJob manifest** (`kubernetes/config/jobs/cronjob-recurring-bills.yaml`):

```
 1  apiVersion: batch/v1
 2  kind: CronJob
 3  metadata:
 4    name: recurring-bills
 5    namespace: accounts-dev
 6  spec:
 7    schedule: "0 6 * * *"
 8    timeZone: "Etc/UTC"
 9    concurrencyPolicy: Forbid
10    startingDeadlineSeconds: 600
11    successfulJobsHistoryLimit: 3
12    failedJobsHistoryLimit: 1
13    jobTemplate:
14      spec:
15        backoffLimit: 2
16        template:
17          spec:
18            restartPolicy: OnFailure
19            containers:
20              - name: create-bills
21                image: python:3.13-slim
22                command: ["python", "-c", "print('create the bills that are due today')"]
```

**What each line does:**

- Lines 1 to 5: a `CronJob` (`batch/v1`) named `recurring-bills`.
- Line 7, `schedule: "0 6 * * *"`: five fields, **minute, hour, day of month, month, day of week**: minute 0 of hour 6 of every day. Quotes keep YAML from reading the asterisks as something else.
- Line 8, `timeZone: "Etc/UTC"`: the zone the schedule is read in; without it the zone of the cluster's controller is used, which surprises people.
- Line 9, `concurrencyPolicy: Forbid`: if the previous Job is still running when the next tick arrives, **skip** the new one. `Allow` (the default) starts it too; `Replace` cancels the old Job and starts a new one. For a job that creates bills, running two at once could create double bills, so `Forbid` is the safe choice.
- Line 10, `startingDeadlineSeconds: 600`: a Job that could not start within 10 minutes of its time (the controller was down) is counted as **missed** and skipped, not started late.
- Lines 11 and 12: keep the last 3 successful Jobs and 1 failed Job (the documented default for failed Jobs is 1) so you can read their logs, and delete older ones.
- Lines 13 to 22, `jobTemplate`: the Job to create: `backoffLimit: 2` (line 15) and a Pod template with `restartPolicy: OnFailure` (line 18) and one container (lines 19 to 22) that prints a line. The documentation also describes `suspend: true`, which pauses a CronJob without deleting it; it is not in this file.

The file passes the strict check for both versions.

**5. What "0 6 * * *" means: real schedule maths.** The real `croniter` package (installed with pip) computes the next run times of the schedule **in the real file**, from a fixed "now" so the result can be checked by hand:

```
 1  # REAL: the croniter package (from pip) computes the next run times of the schedule written in the real CronJob manifest.
 2  # the clock "now" is fixed so the output can be checked by hand. usage: python3 cron_next_runs.py cronjob-recurring-bills.yaml
 3  import sys, yaml, datetime
 4  from croniter import croniter
 5  cj = yaml.safe_load(open(sys.argv[1]))
 6  sched = cj["spec"]["schedule"]
 7  start = datetime.datetime(2026, 12, 27, 7, 30, tzinfo=datetime.timezone.utc)
 8  print("schedule from the manifest:", repr(sched), " timeZone:", cj["spec"].get("timeZone"))
 9  fields = ["minute", "hour", "day of month", "month", "day of week"]
10  for f, v in zip(fields, sched.split()):
11      print(f"  {f:13} = {v}")
12  it = croniter(sched, start)
13  print("pretend now is", start.strftime("%Y-%m-%d %H:%M UTC"), "- the next five runs:")
14  for _ in range(5):
15      print("  ", it.get_next(datetime.datetime).strftime("%a %Y-%m-%d %H:%M UTC"))
16  for other in ["*/15 * * * *", "0 0 1 * *", "30 6 * * 1-5"]:
17      it = croniter(other, start)
18      print(f"{other!r:16} next two:", [it.get_next(datetime.datetime).strftime("%a %m-%d %H:%M") for _ in range(2)])
```

**What each part does:**

- Lines 3 to 6: the imports (`croniter` is the real library) and the reading of the real CronJob's `schedule`.
- Lines 7 and 8: a fixed "now" (Sunday 27 December 2026, 07:30 UTC) and the print of the schedule and `timeZone`.
- Lines 9 to 11: print each of the five fields with its name.
- Lines 12 to 15: print the next five run times.
- Lines 16 to 18: three other schedules, to show the notation: every 15 minutes, midnight on the 1st of each month, 06:30 on weekdays.

```
schedule from the manifest: '0 6 * * *'  timeZone: Etc/UTC
  minute        = 0
  hour          = 6
  day of month  = *
  month         = *
  day of week   = *
pretend now is 2026-12-27 07:30 UTC - the next five runs:
   Mon 2026-12-28 06:00 UTC
   Tue 2026-12-29 06:00 UTC
   Wed 2026-12-30 06:00 UTC
   Thu 2026-12-31 06:00 UTC
   Fri 2027-01-01 06:00 UTC
'*/15 * * * *'   next two: ['Sun 12-27 07:45', 'Sun 12-27 08:00']
'0 0 1 * *'      next two: ['Fri 01-01 00:00', 'Mon 02-01 00:00']
'30 6 * * 1-5'   next two: ['Mon 12-28 06:30', 'Tue 12-29 06:30']
```

**How to read this output:** the fields are minute 0, hour 6 and stars for the rest. Since it is already 07:30 on the 27th, today's 06:00 has passed, so the next runs are **28 December 06:00** and then each following morning; 28 December 2026 is a Monday, as printed. `*/15 * * * *` gives 07:45 and 08:00; `0 0 1 * *` gives the first of each month at midnight (1 January 2027 is a Friday); `30 6 * * 1-5` skips the weekend, so after Monday 28 comes Tuesday 29. This is a real calculation with a real library, **not** the CronJob controller: the controller applies the same notation, but whether it starts a Job at that moment depends on a running cluster, which is not available here.

**6. The database schema as a Job: where it is explained.** The init script is `init_db.py` in `shared/accounts-ctx/` ([doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) publishes it): run as `python3 init_db.py [--wait SECONDS]` from the app folder, it creates the tables `accounts` and `users` with `Base.metadata.create_all`, can be run again without harm (idempotent), prints `init_db: tables ready after 1 attempt(s): accounts, users`, and exits with code 1 and `database not reachable` if the database refuses connections and `--wait` runs out. That shape fits a Job exactly: **run once, retry a few times if the database is not ready yet, then stop**. The Job manifest, the chart template and the question of **when** it runs relative to the Deployment belong to [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version), which links back here for the vocabulary. The Shared Wallet project of the FastAPI series uses **Alembic** migrations instead of `create_all`; the Accounts API does not have any.

**7. What was not shown.** No `kubectl get jobs` or `kubectl get cronjob` listing is printed in this doc. The fetch tool returned only navigation for the documentation pages of Jobs and CronJobs, and the search excerpts gave the manifest and the field descriptions but not a listing I could copy with confidence, so none is shown rather than invented. What is documented and was used here: the field meanings (`concurrencyPolicy` values and the `Allow` default, `failedJobsHistoryLimit` default 1, `backoffLimit` default 6, `suspend`), from the Kubernetes pages "Jobs", "CronJob" and the CronJob API reference (https://kubernetes.io/docs/concepts/workloads/controllers/job/, https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/).

### Connecting back

The simple version said a Job runs a program until it finishes, with a number of successes to reach, a number of failures to accept and a restart rule, and that a CronJob is a Job on a timetable with a rule for overlaps. The manifest set each of those numbers; the Docker run showed the retry budget (N retries, N + 1 attempts, then the container stays failed); the simulation applied the counting rule and listed the three overlap policies; the schedule maths showed what the five fields mean on a calendar; and the schema Job was handed to doc 13 with the facts of the script. The work order and the standing order on the wall are the Job and the CronJob.

---

## 8. Every helper file of this doc, in full

### Simple version

Two small helper files of `kubernetes/config/tools/` were used for Docker experiments that stand in for a cluster and were not shown in full: a shell script that starts the database twice on a disk that already holds a `lost+found` folder (`pgdata_demo.sh`), and a five-line Python file that writes a "secret" file into a memory-backed folder and shows how that folder is mounted (`tmpfs_check.py`). This section shows both complete and explains every line. The other files of the folder are shown in full in the sections that use them.

### Real-life example

The first script is a parking test: park the same car once exactly on the line of the space (where an old marker is painted on the ground and the inspector refuses), and once inside a marked box one step in (where the inspector accepts it). The second is a note pinned to a whiteboard instead of a notebook: written fast, visible to the room, and gone when the power goes.

### Real-world use case

The first situation is real: a cloud disk mounted at a path often has a `lost+found` folder, and a database refuses to start in a folder that is not empty, so real StatefulSet files for PostgreSQL set `PGDATA` to a sub-folder. The second is how Kubernetes mounts a Secret as files: in a memory-backed folder (`tmpfs`), so the secret does not touch the node's disk.

### Technical deep dive

Items 1 and 2 are in `kubernetes/config/tools/` and item 3, the database ConfigMap, is in `kubernetes/config/`. The folders are shown in [section 1](11%20config%20secrets%20and%20storage_1.md#1-what-doc-11-adds-and-where-it-lives-the-folder-after-doc-11). Items 1 and 2 run with Docker on the shared engine, with the stand-in database image `pgbase:1` (real equivalent `postgres:16`) and the stand-in `pybase:2` (real equivalent `python:3.13-slim`); nothing ran on a cluster. Lines are counted from 1 at the top of each file.

**1. `kubernetes/config/tools/pgdata_demo.sh` runs the database image twice on a fresh volume that already holds a `lost+found` folder.** Used in [section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment): in the first run the data directory is the mount point itself and the container exits with an error; in the second, `PGDATA` points at a sub-folder (what `accounts-db-statefulset.yaml` does) and the database starts. The password is a made-up test value. It is run with `sh` on a machine with Docker, and it removes everything it makes.

```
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
```

**What each line does:**

- Lines 1 and 2 are comments: the volume is made to look like a real disk, and the two modes are the data directory at the mount point and in a sub-folder.
- Line 3 loops over the two modes, `mountpoint` and `subfolder`.
- Line 4 deletes any old test folder, creates a new one with a `lost+found` folder inside, and makes it writable by everyone (a throwaway test folder).
- Line 5 sets `P` to `-e PGDATA=/var/lib/postgresql/data/pgdata` in the second mode and to nothing in the first.
- Line 6 prints which mode is running.
- Line 7 starts the database container with that setting, a made-up password, the user and database name `accounts`, and the test folder mounted at `/var/lib/postgresql/data`, the image's data folder.
- Line 8 waits 8 seconds for the start-up to finish or fail.
- Line 9 prints the container's status and exit code.
- Line 10 prints only the lines of the container's log that matter: the `initdb` error, detail and hint lines (`initdb` is the program that makes a new database folder) and the line `ready to accept connections`, each cut to 160 characters.
- Lines 11 to 15 run only in the sub-folder mode: line 12 lists the processes of the container with their user, number and command; line 13 prints the user number of `postgres` inside the container; line 14 lists the owner, group and path of the volume folder and of the `pgdata` folder, keeping only the mode, owner, group and path.
- Line 16 removes the container. Line 17 ends the loop. Line 18 removes the test folder.

**2. `kubernetes/config/tools/tmpfs_check.py` writes a secret file into a memory-backed folder and shows how it is mounted.** Used in [section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), where it is run with `--tmpfs /run/secrets:size=1m,mode=0700` to imitate what Kubernetes does with a mounted Secret. The value written is a made-up test value.

```
import os
open("/run/secrets/db_password", "w").write("testpw-not-real")
for line in open("/proc/mounts"):
    if "/run/secrets" in line or line.split()[1] == "/":
        print(line.strip()[:110])
print("file:", open("/run/secrets/db_password").read())
```

**What each line does:**

- Line 1 imports `os` (not used further in this file).
- Line 2 writes the text `testpw-not-real` into the file `/run/secrets/db_password`. The file can only be written because the folder was mounted as a writable `tmpfs`.
- Line 3 goes through the kernel's list of mounts, `/proc/mounts`.
- Lines 4 and 5 print the mount lines (cut to 110 characters) for the folder `/run/secrets` and for the root `/`, so that the two can be compared: the root is the container's layered file system on disk, the secrets folder is `tmpfs`, in memory.
- Line 6 reads the file back and prints it, to show the content is there.

**3. `kubernetes/config/accounts-db-configmap.yaml` is the ConfigMap that gives the database container its user name and database name.** Used in [section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) (the StatefulSet reads it with `envFrom`) and explained in [section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files). It is shown in full here so the doc can be followed without any other file.

```
apiVersion: v1
kind: ConfigMap
metadata:
  name: accounts-db-config
  namespace: accounts-dev
  labels:
    app.kubernetes.io/name: accounts-db
    app.kubernetes.io/part-of: accounts
data:
  POSTGRES_USER: "accounts"
  POSTGRES_DB: "accounts"
```

**What each line does:**

- Line 1 says this object uses the core API group, version `v1`.
- Line 2 says its kind is a ConfigMap, a named bag of plain settings.
- Lines 3 to 8 are the metadata: line 4 names it `accounts-db-config`, line 5 puts it in the namespace `accounts-dev`, and lines 6 to 8 are two labels (`app.kubernetes.io/name: accounts-db` and `app.kubernetes.io/part-of: accounts`) that tag it as belonging to the database of the accounts system.
- Line 9 starts the `data` block, the settings themselves.
- Line 10 sets `POSTGRES_USER` to `accounts`, the user name the PostgreSQL image creates on first start.
- Line 11 sets `POSTGRES_DB` to `accounts`, the name of the database it creates. The password is not here, because a password belongs in a Secret (`accounts-db-credentials`), not in a ConfigMap.

### Connecting back

The simple version compared the first script to a parking test and the second to a note on a whiteboard. In the first, the data directory on the line of the space is refused because of the `lost+found` folder, and the sub-folder is accepted: this is why the StatefulSet sets `PGDATA`. In the second, the secret is a file in a mount whose type is `tmpfs`, so it lives in memory. Both files are on the page in full; the outputs are in [section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) and [section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted).
