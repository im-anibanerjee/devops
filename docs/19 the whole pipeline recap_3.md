# 19 — The whole pipeline recapped, with interview questions across all five tools, part 3 of 6: the Docker questions and the microservices questions

Parts 1 and 2 ([part 1](19%20the%20whole%20pipeline%20recap_1.md), [part 2](19%20the%20whole%20pipeline%20recap_2.md)) drew the path and traced one change. From here the doc is a question bank. Every question has the same four lines: **in plain words** (what you would say to a friend who knows nothing), **with the terms** (the answer an interviewer wants to hear, with the technical words), **taught in** (the exact section of [docs 01](01%20docker%20fundamentals_1.md) to [18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) that proves it, as a link), and **if they push** (the usual follow-up and a pointer). The answers repeat what the docs showed, with the same numbers; where a doc only sampled something from official documentation, the line says so.

This part has the Docker questions ([section 5](#5-interview-questions-docker)) and the microservices questions ([section 6](#6-interview-questions-microservices)).

**Common questions about this part, and where each one is answered:**

- What is the difference between a container and a virtual machine, an image and a container, a tag and a digest? → [section 5](#5-interview-questions-docker)
- What do `CMD`, `ENTRYPOINT`, `COPY`, `ENV`, `ARG` and `EXPOSE` do, and why does the order of Dockerfile lines matter? → [section 5](#5-interview-questions-docker)
- How do containers reach each other and the outside, and what happens to data? → [section 5](#5-interview-questions-docker)
- How do I make a container safer? → [section 5](#5-interview-questions-docker)
- Monolith or microservices, and how do I cut services? → [section 6](#6-interview-questions-microservices)
- What do timeouts, retries, circuit breakers, idempotency keys and sagas protect against? → [section 6](#6-interview-questions-microservices)
- How do I debug one request that crosses four services? → [section 6](#6-interview-questions-microservices)

---

## 5. Interview questions: Docker

### Simple version

Fifteen Docker questions, the ones that come up in nearly every interview for a role that lists Docker on the resume. For each one there is an answer you could say to a child, the same answer with the technical words, and a link to the place in [docs 01](01%20docker%20fundamentals_1.md) to [05](05%20docker%20security%20and%20production_1.md) where it was shown with a real command.

### Real-life example

A driving test. The examiner does not ask you to recite the highway code; he asks "what do you do at a roundabout?" You answer in your own words first, then name the rule. This section trains both: the plain answer first, then the rule with its name, so that if the examiner asks "why?" you have the next sentence ready.

### Real-world use case

The Docker questions of an interview usually go in this order: what it is, how it differs from a virtual machine, how an image is built, how containers talk and keep data, and how you make it safe for production. The fifteen questions below follow that order, and each answer is tied to the Accounts API so that you can say "in my project" with something specific.

### Technical deep dive

**1. What backs these answers.** Everything in this section was run for real on Docker 29.10.2 in [docs 01](01%20docker%20fundamentals_1.md) to [05](05%20docker%20security%20and%20production_1.md), with two stand-in images in place of `python:3.13-slim` and `postgres:16` (called `pybase:2` and `pgbase:1`) because Docker Hub was not reachable ([doc 02 section 11](02%20dockerfiles%20and%20images_4.md#11-how-the-output-in-this-doc-was-actually-captured), [doc 05 section 11](05%20docker%20security%20and%20production_4.md#11-how-the-output-in-this-doc-was-actually-captured)). Where an answer says "the run showed", it points at a real output. The Dockerfile that uses the real base image was written and explained but not built ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)).

**2. The questions.**

**Q1. What is Docker, and what problem does it solve?**

- In plain words: it packs a program together with everything it needs into one box, so the program runs the same way on every computer. It ends "it works on my machine".
- With the terms: Docker builds an **image** (the program, its runtime, its libraries and files as read-only layers) and runs it as a **container** (an isolated process) on any host with the Docker engine. The same Accounts API image ran in the Compose stack, in the tests and in the smoke test of the pipeline.
- Taught in: [doc 01 section 2](01%20docker%20fundamentals_1.md#2-the-problem-containers-solve-it-works-on-my-machine).
- If they push: "Is Docker the same as a virtual machine?" Go to Q2.

**Q2. What is the difference between a container and a virtual machine?**

- In plain words: a virtual machine is a whole second computer inside the first one, with its own operating system. A container is just a program with walls around it, using the operating system of the computer it sits on.
- With the terms: a VM carries a guest kernel on a hypervisor; a container is a process on the host kernel limited by **namespaces** (what it can see: process ids, network, mounts, hostname) and **cgroups** (what it can use: memory, processor, process count). Containers start in seconds and are megabytes; the isolation is weaker because the kernel is shared. The run showed one web server as process 28668 on the host and process 1 inside.
- Taught in: [doc 01 section 3](01%20docker%20fundamentals_1.md#3-a-container-is-not-a-small-virtual-machine), [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget).
- If they push: "Can a container run a different kernel?" No: it shares the host kernel, so a Linux container needs a Linux kernel under it.

**Q3. What is the difference between an image and a container, and what is a layer?**

- In plain words: an image is the frozen recipe-plus-ingredients; a container is a dish being cooked from it right now. A layer is one change written on top of the last.
- With the terms: an image is a stack of read-only layers (one per Dockerfile instruction that changes files); a container adds a thin writable layer on top. Layers are shared by images with the same base and cached across builds. Data written in the writable layer is lost when the container is removed.
- Taught in: [doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of).
- If they push: "Where does the data go then?" Into a volume (Q12).

**Q4. What is the difference between a tag and a digest, and why not use `latest`?**

- In plain words: a tag is a sticky note on the image that you can move to another image tomorrow. A digest is the fingerprint of the exact contents and never changes.
- With the terms: a tag such as `python:3.13-slim` is a movable pointer; a digest `sha256:...` is the hash of the image **manifest**. `latest` is only a tag; it does not mean newest. For reproducible builds pin a digest or a unique tag; the run of [doc 05](05%20docker%20security%20and%20production_1.md) printed release 1 and then release 2 under one tag. The pipeline of this series tags `44-1dcebe6` and never `latest`.
- Taught in: [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared), [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests), [doc 16 section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install).
- If they push: "How would you stop `pip` from installing a changed package?" Put `--hash=sha256:...` beside each pin and install with `--require-hashes` ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)).

**Q5. A container keeps exiting with code 137. What does it mean?**

- In plain words: something killed it hard. Most often it ate more memory than it was allowed.
- With the terms: 137 is 128 plus 9, the signal `SIGKILL`. The usual causes are the memory limit (`docker inspect` shows `OOMKilled=true`, the log stops with no error) and a `docker stop` where the program ignored `SIGTERM` for ten seconds and was then killed. A CPU limit never kills; it slows the process.
- Taught in: [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does), [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count).
- If they push: "Why did `docker stop` take ten seconds?" The program was process 1 with no `SIGTERM` handler, or was started in shell form so the shell swallowed the signal; the exec form or `--init` fixes it ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters), [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)).

**Q6. What is the difference between `CMD` and `ENTRYPOINT`, and between shell form and exec form?**

- In plain words: `ENTRYPOINT` is the program that always runs; `CMD` is its default arguments, which you can replace when you start the container. Writing the command as a list (exec form) lets Docker talk to your program directly; writing it as a string puts a shell in between.
- With the terms: `RUN` executes at build time and its changes become a layer; `CMD` and `ENTRYPOINT` are recorded and used at start. Words after the image name replace `CMD` but are added after `ENTRYPOINT`; only `--entrypoint` replaces it. Exec form makes your program process 1, so it receives `SIGTERM` and `docker stop` is quick; shell form puts `/bin/sh` first, which does not forward the signal, so the stop waits ten seconds and ends in exit 137.
- Taught in: [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters).
- If they push: "What does your Accounts API image run?" A single `CMD` in exec form that starts `python3 -m uvicorn app.main:app` on port 8000, plus a `HEALTHCHECK` on `/docs` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)).

**Q7. What is the difference between `COPY` and `ADD`, and between `ENV` and `ARG`?**

- In plain words: `COPY` just copies files in; `ADD` can also unpack an archive or fetch a web address, so use `COPY` unless you need that. `ENV` is a setting the running program can see; `ARG` is a setting only the builder sees.
- With the terms: `ARG` exists only during the build (`--build-arg`); `ENV` is stored in the image and visible to the container, and `-e` overrides it at run time. Both are written into the image history, so neither is a place for a secret.
- Taught in: [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run), [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck).
- If they push: "Does `EXPOSE 8000` open the port?" No. It records the number; `-p` publishes it (Q10).

**Q8. Why do you copy `requirements.txt` before the code?**

- In plain words: so that Docker can reuse the slow "install the packages" step when only your code changed.
- With the terms: the **build cache** reuses a layer when its inputs and everything above it are unchanged. Packages change rarely and code often; with the package files in an early layer, a code change reuses the install. The measurement: 0.4 s against 7.8 s. In the bad order a code change invalidates the install layer and it runs again. `.dockerignore` keeps `.env` and junk out of `COPY . .`.
- Taught in: [doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes), [doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build).
- If they push: "How do you see that the cache worked?" The build output marks a reused step `CACHED`, and the second build takes a fraction of the time ([doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)).

**Q9. What is a multi-stage build, and why does deleting a file in a later `RUN` not make an image smaller?**

- In plain words: you build in a messy workshop and carry only the finished product into a clean room. Deleting a file later does not help because the earlier layer still holds it, like a sticker over a hole.
- With the terms: several `FROM` lines; `COPY --from=builder` carries only the result into the final stage. Layers only add: the run showed 253 MB with and without the deletion. Clean up inside the same `RUN`, or use a multi-stage build. The Accounts API image is two-stage.
- Taught in: [doc 02 section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image), [doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image), [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line).
- If they push: "How big should an image be?" As small as the app needs; `slim` bases are smaller than full ones, and fewer packages mean fewer vulnerabilities ([doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image), [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)).

**Q10. What does `-p 8000:8000` do, and why can another machine not reach my published port?**

- In plain words: it makes a door in the computer's wall that leads to the container's door. The left number is the computer's door, the right number is the container's.
- With the terms: `-p HOST:CONTAINER` creates a NAT rule (and a `docker-proxy` process) from the host port to the container. If it was published as `127.0.0.1:...` it is reachable only from that machine; if the program inside listens on `127.0.0.1` and not `0.0.0.0`, `-p` cannot reach it; a firewall may also block the host port. `EXPOSE` publishes nothing.
- Taught in: [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does).
- If they push: "How does a container see the client address?" Through the docker bridge it sees `172.17.0.1`, not the real client ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)).

**Q11. How do two containers find each other, and why does `localhost` not reach the database?**

- In plain words: on a network you create yourself, Docker keeps a phone book of container names. `localhost` means "this container", so asking it for the database asks the app about itself.
- With the terms: a **user-defined bridge** has an embedded DNS server (`127.0.0.11`) that resolves container names and aliases; the default bridge has no name lookup. The Accounts API connects with `DATABASE_URL` whose host is the database container's name (`...@d03-db:5432/accounts` in the run); `localhost` gave `ConnectionRefused`, and a different network gave a name-resolution error with HTTP 500 on `/accounts` while `/docs` still answered 200. Only the API is published.
- Taught in: [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name), [doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name), [doc 03 section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks).
- If they push: "What is the Kubernetes version?" A Service gives a stable name ([doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)).

**Q12. What is the difference between a volume, a bind mount and `tmpfs`, and what happens to database data when the container is removed?**

- In plain words: a volume is a locker managed by Docker that outlives the container; a bind mount is a folder of your own computer shown inside; `tmpfs` is a whiteboard that is wiped when the container stops.
- With the terms: a volume survives `docker rm`; a bind mount is a named host path; `tmpfs` is memory only. Without a volume the database is lost with the container; with an anonymous volume the bytes remain but are orphaned; a named volume is found again by the next container. A changed `POSTGRES_PASSWORD` is ignored when the data folder already holds a database, because `initdb` runs once.
- Taught in: [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data), [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix), [doc 03 section 9](03%20docker%20networking%20and%20volumes_4.md#9-backing-up-and-restoring-a-volume-with-a-throwaway-container).
- If they push: "Permission denied on a mounted folder?" Ownership is a number; the program's uid must match the folder's owner ([doc 03 section 10](03%20docker%20networking%20and%20volumes_5.md#10-who-owns-the-data-users-permissions-and-volumes)).

**Q13. Why use Compose, and does `depends_on` wait until the database is ready?**

- In plain words: Compose writes down in one file what you would otherwise type as many commands. `depends_on` alone only orders the starts; it does not wait for the database to be ready.
- With the terms: a `compose.yaml` describes services, networks and volumes. Use `depends_on` with `condition: service_healthy` and a database health check (`pg_isready -h 127.0.0.1`), and `service_completed_successfully` for the one-shot `init` job that creates the tables. In the run, plain ordering raced in some first starts; the health conditions never did. `down` keeps named volumes, `down -v` deletes them.
- Taught in: [doc 04 section 2](04%20docker%20compose_1.md#2-why-compose-one-file-instead-of-a-page-of-docker-run-commands), [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem), [doc 04 section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time).
- If they push: "The container is healthy but every request is 500?" The health check opened `/docs`, which does not use the database; check `logs api` and whether the init job ran ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)).

**Q14. Is an environment variable a safe place for a password?**

- In plain words: no. Anyone who can ask Docker about the container can read it. A file that Docker mounts in is better, though the program can still read it.
- With the terms: `docker inspect` and `docker compose config` print environment values; `ENV` and `ARG` stay in `docker history`; a file deleted in a later layer is still in the earlier layer. A compose secret mounts a file at `/run/secrets/NAME` and keeps the value out of `inspect`; it is not encrypted. For builds use a BuildKit secret mount. Real teams use an external secret store.
- Taught in: [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do), [doc 04 section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets).
- If they push: "How do you know what is vulnerable in the image?" A scanner such as Trivy or Grype (or `pip-audit` for Python packages) compares installed versions with a database; read severity and the fixed version, and fail the pipeline on fixable high findings ([doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report); the Trivy output in the doc is a sample).

**Q15. How would you make the Accounts API container safer for production?**

- In plain words: give it a small key instead of the master key, make the building read-only except one corner, take away powers it never uses, and put a ceiling on what it may eat.
- With the terms: run as a normal user with fixed numbers (`USER 10001:10001`); `--read-only` with a `--tmpfs /tmp`; `--cap-drop ALL`; `--security-opt no-new-privileges`; `--memory 256m`, `--cpus 1.0`, `--pids-limit 100`; `--init`; logs to stdout with rotation; a restart policy. The run showed the unchanged image still answering `/docs` with all of these. Kubernetes has the same names in `securityContext` (`runAsUser`, `readOnlyRootFilesystem`, `capabilities.drop`, `allowPrivilegeEscalation: false`).
- Taught in: [doc 05 section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges), [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count), [doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file), [doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api).
- If they push: "Does Docker restart an unhealthy container?" No, it only marks it; the Kubernetes liveness probe restarts ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies), [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).

**3. How to use the questions.** Cover the "with the terms" lines and answer each question aloud from the plain line, then check. If a number slips, follow the link: every number above is printed in the linked section. Questions Q5, Q8 and Q11 are the ones where interviewers ask for a number or a symptom, so learn those from the run.

### Connecting back

The simple version promised fifteen questions with a plain answer, a technical answer and a link. The list goes from what Docker is (Q1 to Q3), through naming and exit codes (Q4, Q5), the Dockerfile (Q6 to Q9), networks and data (Q10 to Q12), Compose (Q13), to secrets and hardening (Q14, Q15). The driving-test example maps to the two layers of each answer: the plain line is "what you do at the roundabout", the terms line is "the rule it comes from", and the link is the page of the highway code.

---

## 6. Interview questions: microservices

### Simple version

Fourteen questions about microservices: what they are, when not to use them, how they talk, what goes wrong when they talk, and how you keep money and logs sensible across them. Microservices is not a program you install; it is a way of cutting an application into small pieces that each do one job. The answers come from [docs 06](06%20microservices%20fundamentals_1.md) and [07](07%20microservices%20in%20practice_1.md), where small Python programs were run for real.

### Real-life example

A restaurant. One cook doing everything is a monolith: simple, fast to change, and everything stops if the cook is ill. Splitting into a grill, a salad bar and a dessert counter lets each be improved on its own, but now orders travel between counters, a lost ticket is possible, and the manager needs a way to follow one order through all three. The questions are about those new problems.

### Real-world use case

Interviewers ask microservices questions to see whether you know the **costs**, not only the vocabulary. A candidate who says "I would start with a modular monolith and split where the team or the load forces it" sounds more senior than one who lists the benefits. The Accounts API was cut into a gateway and three services in [doc 07](07%20microservices%20in%20practice_1.md) precisely to run into the costs and measure them.

### Technical deep dive

**1. What backs these answers.** [Docs 06](06%20microservices%20fundamentals_1.md) and [07](07%20microservices%20in%20practice_1.md) ran small Python programs (FastAPI, `httpx`, SQLite) as plain processes and as containers with Compose: a flaky service, a gateway, a transfers service with a saga, a correlation id. The numbers below are printed in those docs. Not run: a message broker, an API gateway product, Prometheus, a tracing system, and Kubernetes ([doc 06 section 12](06%20microservices%20fundamentals_4.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 07 section 10](07%20microservices%20in%20practice_5.md#10-how-the-output-in-this-doc-was-actually-captured)). The Compose services run as root and are not hardened ([doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)).

**2. The questions.**

**M1. What is a microservice, and how is it different from a monolith?**

- In plain words: a monolith is one big program; a microservice is a small program that does one job and keeps its own data, and you run several of them that talk over the network.
- With the terms: a microservice owns one business capability and its database, is deployed on its own and is reached over the network; a monolith is deployed as one unit. When not to use them: a small team, unclear boundaries, modest load, a need for transactions across parts, or no platform to run many things. Start with a modular monolith.
- Taught in: [doc 06 section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right).
- If they push: "How much slower is a network call?" Thousands of times slower than a function call on one machine (microseconds against milliseconds in the run), so every call needs a timeout.

**M2. What is a distributed monolith, and how do you decide where one service ends?**

- In plain words: it is the worst of both: many programs that cannot be changed or started separately. You draw the line so that each service has one job you can say in one sentence.
- With the terms: services that must be deployed together, call each other in long chains or share one database. Boundaries: one job in one sentence, things that change together stay together, every table has exactly one owner, ask what happens when it is down. The run showed a column rename breaking billing when the database was shared, and going unnoticed when billing used the API.
- Taught in: [doc 06 section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database), [doc 07 section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway).
- If they push: "Why one database per service?" So the owner can change its storage without breaking others; others depend only on the HTTP answer.

**M3. Synchronous call or queue: how do you choose, and why does a chain of calls hurt?**

- In plain words: ask and wait when you need the answer to carry on; drop a note in a box when you only need to announce something. A long chain is as weak as its weakest link, and the delays add up.
- With the terms: synchronous when the caller needs the result; a queue or event when the work can wait, at the cost of certainty (the sender does not know the result and messages can repeat). In a chain the times add and the availabilities multiply: 99.9 percent three times is 99.70 percent.
- Taught in: [doc 06 section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks).
- If they push: "Webhooks?" An event sent over HTTP to a URL the receiver gave; verify its signature ([doc 16 section 8](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)).

**M4. What does an API gateway do, and what should it not do?**

- In plain words: it is the one front door. It checks who you are, knows which room you want and sends you there.
- With the terms: routing, authentication at the edge, rate limiting, TLS, the correlation id, timeouts and clean error answers. It must hold no business rules and must not become a single point of failure. In [doc 07](07%20microservices%20in%20practice_1.md) only the gateway is published; checking the key once keeps the services small, but it does not replace network policies, because anything inside the network can still call a service.
- Taught in: [doc 06 section 5](06%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door), [doc 07 section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id), [doc 10 section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which).
- If they push: "502, 503, 504?" Next question.

**M5. What do 502, 503 and 504 mean from a gateway?**

- In plain words: 502 means "I could not reach them", 503 means "I am not even trying for now", 504 means "I tried and they did not answer in time".
- With the terms: 502 the upstream could not be reached or crashed; 503 the gateway refuses because its breaker is open; 504 the upstream did not answer in time, so the work may or may not have happened. That last point matters for money (M8).
- Taught in: [doc 07 section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id).
- If they push: "What does a caller see with no timeout?" Nothing, for as long as it is willing to wait: 6 seconds in the run, and the gateway kept waiting after the caller left; with a 1 second timeout the answer was a 504 after 1.01 s ([doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)).

**M6. Do retries always help?**

- In plain words: no. Trying again helps when the failure was a hiccup. If the other side is stuck, more tries only pile on more work.
- With the terms: retries help short, passing failures. Against a hung service three attempts took 3.06 s instead of 1.01 s and tripled the load. Retry only reads, or writes with an idempotency key, and add backoff and jitter.
- Taught in: [doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), [doc 06 section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads).
- If they push: "Why jitter?" Next question.

**M7. What are exponential backoff, jitter and a circuit breaker?**

- In plain words: backoff means waiting a bit longer after each failure; jitter means every client waits a slightly different time so they do not all knock together; the breaker is a fuse that stops sending requests to something that is clearly broken.
- With the terms: backoff gives a struggling service room (0.2, 0.4, 0.8 s); jitter spreads the clients (20 of 20 returned together without it, at most 5 with it). The breaker has three states: closed (calls go, failures are counted), open (calls are refused at once for a pause; 0.00 s per request in the run), half open (one trial call decides). Cost: after the service is healthy again, requests are still refused until the pause ends and the trial works.
- Taught in: [doc 06 section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker).
- If they push: "Where is the breaker in your project?" In the gateway's calls to the three services ([doc 07 section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)).

**M8. How do you avoid charging a customer twice?**

- In plain words: give every purchase a number once, and send the same number on every retry. The shop remembers the number and does not charge again.
- With the terms: an **idempotency key**, made once per business action and sent on every retry; the receiver stores the key with the result and returns the stored result on a repeat. The run: three charges without a key, one with. In [doc 07](07%20microservices%20in%20practice_1.md) the transfers service stores the key (unique); the accounts service uses `(transfer_id, kind)` as a unique key; two `POST`s with `Idempotency-Key: order-1001` moved the money once.
- Taught in: [doc 06 section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one), [doc 07 section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file).
- If they push: "A 504 came back. Did it charge?" You cannot tell; that is exactly why the key exists.

**M9. What is eventual consistency, and what is a saga?**

- In plain words: after a change, other services learn about it a moment later, not at once. A saga is a plan with an "undo" for every step, so a half-finished action can be put back.
- With the terms: copies of data in different services agree after a short delay (the report showed 0 orders and then 1); a lost event leaves them different until it is sent again. A saga splits an action into local steps with compensations; if a step fails, the undos of earlier steps run in reverse. It gives no isolation: the middle state is visible. Orchestration uses one leader; choreography uses events. In [doc 07](07%20microservices%20in%20practice_1.md) a refused credit was compensated by a refund, and a crash between steps left 2500 cents "nowhere" until the `recover` call completed it.
- Taught in: [doc 06 section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga), [doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one).
- If they push: "Why not a database transaction across services?" They are different databases; a distributed transaction would couple the services again.

**M10. How do you debug one request across several services?**

- In plain words: give the request a ticket number at the front door and write the number on every line of every log. Then one search shows the whole journey.
- With the terms: a **correlation id** made at the gateway, passed in a header (`X-Correlation-ID`), stored in a context variable by a middleware and printed on every log line. One `grep` returned 15 lines from four services for one transfer. Logs, metrics and traces answer different questions; tracing adds timing trees.
- Taught in: [doc 06 section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id), [doc 07 section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line).
- If they push: "What did you not run?" A log collector, Prometheus and a tracing system ([doc 06 section 12](06%20microservices%20fundamentals_4.md#12-how-the-output-in-this-doc-was-actually-captured)).

**M11. How does one service find another?**

- In plain words: by name. Nobody remembers the address because the address changes.
- With the terms: DNS or a registry. Docker's DNS resolved an alias to two containers; in Compose the services call `http://accounts:8000`, with the address in an environment variable; in Kubernetes the names are Service names with a stable virtual address.
- Taught in: [doc 06 section 8](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery), [doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name), [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal).
- If they push: "Does `depends_on` protect you at run time?" No, it only delays the start; a dependency can fail later, so timeouts and breakers stay ([doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)).

**M12. What are the twelve-factor rules that matter most for containers, and what gets harder with microservices?**

- In plain words: keep settings outside the program, keep the program free of private memory, write logs to the screen, start fast and stop politely. What gets harder is everything that used to be inside one program and is now between several.
- With the terms: config in the environment, stateless processes, logs to standard output, fast start and graceful stop. Harder: network failure, data in several places, repeated messages, debugging, finding services, versions, testing, running cost and a larger security surface.
- Taught in: [doc 06 section 10](06%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder).
- If they push: "Where do the settings of the Accounts API come from?" Environment variables only ([doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name), [doc 11 section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)).

**M13. How can a slow dependency make your own health check fail?**

- In plain words: if every worker is stuck waiting for the slow friend, nobody is free to answer "are you alive?"
- With the terms: worker threads wait for the dependency, so even `/healthz` has no thread; the run showed no answer in 4 seconds with 60 waiters, and 200 in 0.40 s with a timeout. A **bulkhead** limits how many calls to one dependency may run at once: fast calls took 0.05 s instead of 4.09 s, at the price of refusing some slow calls. A liveness probe on such a route could restart a healthy Pod.
- Taught in: [doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), [doc 06 section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup).
- If they push: "So what should a probe check?" Something cheap that tells the truth about this process.

**M14. What would you add before running the split services in production?**

- In plain words: lock the doors, use real passwords, make the databases real, and let a pipeline build the four images.
- With the terms: run as non-root and read-only, real secrets, PostgreSQL per service, a scheduled `recover` for `PENDING` transfers, an outbox for events, per-user authentication and rate limits at the gateway, a log collector and traces, network policies, and a pipeline that builds, tests and pushes the four images. Data survives `down` on named volumes and is deleted by `down -v` (the next start answered `[]`).
- Taught in: [doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one), [doc 05 section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), [doc 16 section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line).
- If they push: "Did you run this on Kubernetes?" No: the services ran as processes and with Compose; [doc 07](07%20microservices%20in%20practice_1.md) gives a Compose-to-Kubernetes table and the Kubernetes parts are checked in [docs 09](09%20pods%20and%20deployments_1.md) to [13](13%20kubernetes%20for%20the%20fastapi%20app_1.md) on the single Accounts API image ([doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)).

**3. How to use the questions.** M5, M6, M7 and M8 are a set: timeout, retry, breaker and idempotency key protect against different things, and an interviewer will often ask them as a chain ("what if the call is slow? so you retry? and then the customer is charged twice?"). Practise saying them as one story: the timeout stops the waiting, the retry tries again, the breaker stops hammering a dead service, and the key makes the retry safe.

### Connecting back

The simple version promised fourteen questions about cutting an application. M1 and M2 are about whether and where to cut; M3 to M5 about how the pieces talk and what the front door does; M6 to M8 about what goes wrong in a call and how to protect money; M9 about data; M10 and M11 about finding things and following a request; M12 and M13 about the new costs; M14 about what is missing before production. The restaurant example maps to all of it: the grill, salad bar and dessert counter are the services, the order ticket is the correlation id, and the manager who follows one order through the kitchen is the person doing M10.

---
