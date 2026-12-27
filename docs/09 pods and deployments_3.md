# 09 — Pods, ReplicaSets and Deployments, part 3 of 6: rollouts and rollbacks

[Part 2](09%20pods%20and%20deployments_2.md) showed that a change to the Pod template makes the Deployment create a new ReplicaSet. This part is about **how the switch from the old ReplicaSet to the new one is paced**: `maxSurge` and `maxUnavailable`, worked out with numbers by hand and by a small program, the `Recreate` alternative, the **history** of a Deployment and how to go back. A rolling update is only as safe as the readiness probe that tells it "this new Pod is ready, move on"; the probes are the subject of [part 4](09%20pods%20and%20deployments_4.md).

**Common questions about this part, and where each one is answered:**

- What do `maxSurge` and `maxUnavailable` mean, and how many Pods exist at each step? → [section 6](#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)
- What happens with percentages, and what are the defaults? → [section 6](#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)
- What is `Recreate`, and when is a gap acceptable? → [section 6](#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)
- What happens when the new version is broken and never becomes ready? → [section 6](#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)
- How do I see the history of a Deployment and go back (`rollout undo`)? → [section 6](#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)
- Why does a file with `image: accounts-api:latest` not roll out a new version? → [section 6](#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)

---

## 6. Rollouts and rollbacks: maxSurge, maxUnavailable and history

### Simple version

A **rolling update** replaces the old Pods with new ones **a few at a time**. Two numbers set the pace. **`maxSurge`** says how many **extra** Pods you may have on top of the wanted number while the change is happening (room to start new Pods before removing old ones). **`maxUnavailable`** says how many Pods may be **missing** (not ready) at any moment. With two copies, `maxSurge: 1` and `maxUnavailable: 0` mean: start one new Pod (now three exist), wait until it is ready, remove one old one (two exist), and repeat. At no moment are fewer than two Pods serving. If the new version is broken and never becomes ready, the old Pods keep serving and the rollout simply waits.

### Real-life example

Changing the tyres of a car while it keeps driving is impossible, but changing the staff of a shop while it stays open is possible: hire one new person first (one extra on the floor: `maxSurge 1`), check they can work the till (ready), and only then let one old person go (`maxUnavailable 0`: the shop never has fewer than two people serving). **Recreate** is the opposite: close the shop, replace everybody, reopen.

### Real-world use case

Every release of the Accounts API is a rolling update: the pipeline ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) changes the image and runs `kubectl rollout status`; if the new Pods never become ready it runs `kubectl rollout undo`. The settings you choose decide the cost: `maxUnavailable: 0` needs spare room on the nodes for the extra Pod; a big percentage finishes faster but lets more Pods be missing. Interview questions: "explain a rolling update", "what does `maxUnavailable: 0` guarantee?", "how do you roll back?".

### Technical deep dive

![A rolling update with replicas 2, maxSurge 1, maxUnavailable 0](../diagrams/doc09_rolling_update.png)

**How to read this diagram:** five columns are five moments, left to right (a teaching simulation, not a cluster). **start:** two old Pods (grey, version 1.0), 2 ready. **1:** the Deployment creates **one new** Pod (amber, "starting"): total 3, ready still 2 (the new one is not ready yet). **2:** the new Pod passed its readiness probe (green), so **one old Pod is removed**: total 2, ready 2. **3:** create the second new Pod: total 3 again, ready 2. **4:** it is ready, so the **last old Pod is removed**: two new Pods, total 2, ready 2. The sentence at the bottom is the guarantee: never fewer than 2 ready (`maxUnavailable 0`) and never more than 3 in total (`maxSurge 1`).

**1. The two settings, defined.** Both live under `spec.strategy.rollingUpdate` and may be a **whole number** or a **percentage** of `replicas`. According to the Kubernetes Deployments page (https://kubernetes.io/docs/concepts/workloads/controllers/deployment/): `maxUnavailable` is the maximum number of Pods that can be unavailable during the update, with a percentage **rounded down**; `maxSurge` is the maximum number of Pods that can be created over the desired number, with a percentage **rounded up**; the **defaults are 25% for each**; and the two **cannot both be 0**, because then the rollout could never take a first step. Two limits follow, every moment of the update:

- **total Pods ≤ replicas + maxSurge**
- **ready Pods ≥ replicas − maxUnavailable**

**2. The worked arithmetic (by hand first).**

| replicas | maxSurge | maxUnavailable | at most in total | at least ready |
|---|---|---|---|---|
| 2 | 1 | 0 | 2 + 1 = **3** | 2 − 0 = **2** |
| 4 | 25% | 25% | 4 + ceil(1.0) = 4 + 1 = **5** | 4 − floor(1.0) = 4 − 1 = **3** |
| 10 | 25% | 25% | 10 + ceil(2.5) = 10 + 3 = **13** | 10 − floor(2.5) = 10 − 2 = **8** |
| 3 | 0 | 1 | 3 + 0 = **3** | 3 − 1 = **2** |
| 3 | 2 | 1 | 3 + 2 = **5** | 3 − 1 = **2** |
| 2 | 0 | 0 | not allowed: neither a new Pod may be added nor an old one removed | |

The table is the arithmetic of the rule above, worked by hand. The default of 25% on 10 replicas shows the two roundings: 25% of 10 is 2.5, which becomes **3** extra Pods allowed (rounded up) and **2** Pods allowed to be missing (rounded down), so the update is allowed to lean slightly towards "add Pods" rather than "remove Pods". The last row is `bad-both-zero.yaml` ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).

**3. The same arithmetic as a program (TEACHING SIMULATION).** `rollout_sim.py` plays the rounds. It is **not a cluster and not Kubernetes code**: the real controller works on events, scales the ReplicaSets proportionally and does not move in neat rounds. The program only applies the two documented limits and assumes each new Pod becomes ready in the next round.

```
 1  # TEACHING SIMULATION of the rolling update arithmetic of a Deployment. not a cluster, not kubernetes output.
 2  # it applies the documented limits: total pods <= replicas + maxSurge, ready pods >= replicas - maxUnavailable.
 3  # percentages: maxSurge rounds UP, maxUnavailable rounds DOWN (as the kubernetes documentation says).
 4  import math, sys
 5
 6  def limits(replicas, surge, unavail):
 7      s = math.ceil(replicas * int(surge[:-1]) / 100) if isinstance(surge, str) else surge
 8      u = math.floor(replicas * int(unavail[:-1]) / 100) if isinstance(unavail, str) else unavail
 9      if s == 0 and u == 0:
10          raise SystemExit("maxSurge and maxUnavailable cannot both be 0 (the api server rejects it)")
11      return s, u
12
13  def rolling(replicas, surge, unavail):
14      s, u = limits(replicas, surge, unavail)
15      print(f"replicas={replicas} maxSurge={surge} -> {s} extra pod(s) allowed; maxUnavailable={unavail} -> {u} pod(s) may be missing")
16      print(f"  so: at most {replicas + s} pods in total, at least {replicas - u} ready at every moment")
17      print(f"  {'round':<6}{'old':>4}{'new':>5}{'(of which ready)':>18}{'total':>7}{'ready':>7}   what happened")
18      old, new_ready, new_pending, rnd = replicas, 0, 0, 0
19      worst_ready, worst_total = replicas, replicas
20      while not (old == 0 and new_ready == replicas):
21          rnd += 1
22          new_total = new_ready + new_pending
23          create = max(0, min(replicas - new_total, replicas + s - (old + new_total)))
24          new_pending += create
25          ready = old + new_ready
26          remove = min(old, max(0, ready - (replicas - u)))
27          old -= remove
28          total, ready_now = old + new_ready + new_pending, old + new_ready
29          worst_ready, worst_total = min(worst_ready, ready_now), max(worst_total, total)
30          assert total <= replicas + s and ready_now >= replicas - u
31          print(f"  {rnd:<6}{old:>4}{new_ready + new_pending:>5}{new_ready:>18}{total:>7}{ready_now:>7}   create {create} new, remove {remove} old")
32          new_ready, new_pending = new_ready + new_pending, 0       # the new pods pass their readiness probe
33          if rnd > 50: raise SystemExit("did not finish")
34      print(f"  {rnd + 1:<6}{old:>4}{new_ready:>5}{new_ready:>18}{old + new_ready:>7}{old + new_ready:>7}   all new and ready, done")
35      print(f"  lowest number of ready pods during the rollout: {worst_ready}; highest total: {worst_total}\n")
36
37  def recreate(replicas):
38      print(f"strategy Recreate, replicas={replicas}")
39      print(f"  {'step':<6}{'old':>4}{'new':>5}{'ready':>7}   what happened")
40      print(f"  1     {replicas:>4}{0:>5}{replicas:>7}   before")
41      print(f"  2     {0:>4}{0:>5}{0:>7}   all old pods stopped first (the gap: nothing serves traffic)")
42      print(f"  3     {0:>4}{replicas:>5}{0:>7}   new pods created, not ready yet")
43      print(f"  4     {0:>4}{replicas:>5}{replicas:>7}   new pods ready, done\n")
44
45  print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
46  cases = [(2, 1, 0), (4, 1, 0), (4, "25%", "25%"), (10, "25%", "25%"), (3, 0, 1), (3, 2, 1)]
47  for r, s, u in cases:
48      rolling(r, s, u)
49  recreate(4)
```

**What each part does:**

- Lines 6 to 11: `limits` turns the two settings into numbers: a percentage is rounded up for `maxSurge` and down for `maxUnavailable`; both zero stops with a message.
- Lines 13 to 17: the header: the two limits and the table titles.
- Lines 18 to 29: one round. It creates as many new Pods as the total limit allows (line 23), then removes as many old Pods as the ready limit allows (lines 25 to 27).
- Line 30: an `assert` that fails if a round ever breaks either limit, so the table cannot lie about them.
- Lines 31 to 35: the row of the round is printed, the new Pods become ready for the next round (line 32), and when the loop ends the last row and a summary are printed (lines 34 and 35).
- Lines 37 to 43: `Recreate`, for comparison. Lines 45 to 49: the cases that were run.

```
TEACHING SIMULATION (python, not a cluster, not kubernetes output)

replicas=2 maxSurge=1 -> 1 extra pod(s) allowed; maxUnavailable=0 -> 0 pod(s) may be missing
  so: at most 3 pods in total, at least 2 ready at every moment
  round  old  new  (of which ready)  total  ready   what happened
  1        2    1                 0      3      2   create 1 new, remove 0 old
  2        1    1                 1      2      2   create 0 new, remove 1 old
  3        1    2                 1      3      2   create 1 new, remove 0 old
  4        0    2                 2      2      2   create 0 new, remove 1 old
  5        0    2                 2      2      2   all new and ready, done
  lowest number of ready pods during the rollout: 2; highest total: 3

replicas=4 maxSurge=1 -> 1 extra pod(s) allowed; maxUnavailable=0 -> 0 pod(s) may be missing
  so: at most 5 pods in total, at least 4 ready at every moment
  round  old  new  (of which ready)  total  ready   what happened
  1        4    1                 0      5      4   create 1 new, remove 0 old
  2        3    1                 1      4      4   create 0 new, remove 1 old
  3        3    2                 1      5      4   create 1 new, remove 0 old
  4        2    2                 2      4      4   create 0 new, remove 1 old
  5        2    3                 2      5      4   create 1 new, remove 0 old
  6        1    3                 3      4      4   create 0 new, remove 1 old
  7        1    4                 3      5      4   create 1 new, remove 0 old
  8        0    4                 4      4      4   create 0 new, remove 1 old
  9        0    4                 4      4      4   all new and ready, done
  lowest number of ready pods during the rollout: 4; highest total: 5

replicas=4 maxSurge=25% -> 1 extra pod(s) allowed; maxUnavailable=25% -> 1 pod(s) may be missing
  so: at most 5 pods in total, at least 3 ready at every moment
  round  old  new  (of which ready)  total  ready   what happened
  1        3    1                 0      4      3   create 1 new, remove 1 old
  2        2    2                 1      4      3   create 1 new, remove 1 old
  3        1    3                 2      4      3   create 1 new, remove 1 old
  4        0    4                 3      4      3   create 1 new, remove 1 old
  5        0    4                 4      4      4   all new and ready, done
  lowest number of ready pods during the rollout: 3; highest total: 4

replicas=10 maxSurge=25% -> 3 extra pod(s) allowed; maxUnavailable=25% -> 2 pod(s) may be missing
  so: at most 13 pods in total, at least 8 ready at every moment
  round  old  new  (of which ready)  total  ready   what happened
  1        8    3                 0     11      8   create 3 new, remove 2 old
  2        5    5                 3     10      8   create 2 new, remove 3 old
  3        3    8                 5     11      8   create 3 new, remove 2 old
  4        0   10                 8     10      8   create 2 new, remove 3 old
  5        0   10                10     10     10   all new and ready, done
  lowest number of ready pods during the rollout: 8; highest total: 11

replicas=3 maxSurge=0 -> 0 extra pod(s) allowed; maxUnavailable=1 -> 1 pod(s) may be missing
  so: at most 3 pods in total, at least 2 ready at every moment
  round  old  new  (of which ready)  total  ready   what happened
  1        2    0                 0      2      2   create 0 new, remove 1 old
  2        2    1                 0      3      2   create 1 new, remove 0 old
  3        1    1                 1      2      2   create 0 new, remove 1 old
  4        1    2                 1      3      2   create 1 new, remove 0 old
  5        0    2                 2      2      2   create 0 new, remove 1 old
  6        0    3                 2      3      2   create 1 new, remove 0 old
  7        0    3                 3      3      3   all new and ready, done
  lowest number of ready pods during the rollout: 2; highest total: 3

replicas=3 maxSurge=2 -> 2 extra pod(s) allowed; maxUnavailable=1 -> 1 pod(s) may be missing
  so: at most 5 pods in total, at least 2 ready at every moment
  round  old  new  (of which ready)  total  ready   what happened
  1        2    2                 0      4      2   create 2 new, remove 1 old
  2        0    3                 2      3      2   create 1 new, remove 2 old
  3        0    3                 3      3      3   all new and ready, done
  lowest number of ready pods during the rollout: 2; highest total: 4

strategy Recreate, replicas=4
  step   old  new  ready   what happened
  1        4    0      4   before
  2        0    0      0   all old pods stopped first (the gap: nothing serves traffic)
  3        0    4      0   new pods created, not ready yet
  4        0    4      4   new pods ready, done
```

**How to read this output (a simulation, not Kubernetes output):**

- **`replicas=2 maxSurge=1 maxUnavailable=0`:** the five rounds of the diagram. The columns are the number of old Pods, new Pods, how many of the new ones are ready, the total and the ready total. The summary line confirms the guarantee: **lowest ready 2, highest total 3**.
- **`replicas=4`, the same two settings:** nine rows (five rounds of "create one, then remove one") but the guarantee is the same: ready never below 4, total never above 5. More replicas means more rounds, not a different rule.
- **`replicas=4`, 25% and 25%:** both round to 1, so the controller creates one and removes one in the **same** round. The update takes 5 rounds instead of 9 and the ready count dips to **3**: faster, but a quarter of the capacity is missing for a while.
- **`replicas=10` with 25%:** the numbers 3 and 2 of the table: up to 13 in total, at least 8 ready, finished in 5 rounds.
- **`replicas=3 maxSurge=0 maxUnavailable=1`:** no spare capacity needed: the controller **removes an old Pod first**, then starts a new one. Total never above 3, ready never below 2. This is the choice when the nodes have no room for an extra Pod.
- **`replicas=3 maxSurge=2 maxUnavailable=1`:** the fastest: 3 rounds, up to 4 Pods in the first round, but at least 2 ready.
- **`Recreate`:** the last block: step 2 has **0 ready**: all old Pods are stopped first. That is the gap.

![Recreate against RollingUpdate](../diagrams/doc09_recreate_vs_rolling.png)

**How to read this diagram:** two columns, the same four moments. On the left, **Recreate** (red title): two old Pods serving, then **all old Pods stopped and nothing serves** (red box), then two new Pods start, then two new Pods serve. On the right, **RollingUpdate**, the default: two old Pods serving, then one new starts while two old still serve, then the new is ready and one old is removed, then two new serve; there is no red box. The grey lines say when to choose each: Recreate when two versions must **never run together** (for example a database schema change that breaks the old version, [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)); RollingUpdate for almost everything else, provided the readiness probe is honest ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).

**4. `Recreate`, the file.** `deployment-recreate.yaml` is the Accounts API image with only the strategy changed. It was validated like the others ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)):

```
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: accounts-api-recreate-demo
 5    namespace: accounts-dev
 6  spec:
 7    replicas: 2
 8    strategy:
 9      type: Recreate
10    selector:
11      matchLabels:
12        app.kubernetes.io/name: accounts-api-recreate-demo
13    template:
14      metadata:
15        labels:
16          app.kubernetes.io/name: accounts-api-recreate-demo
17      spec:
18        containers:
19          - name: accounts-api
20            image: accounts-api:1.0
```

**What each part does:**

- Lines 7 to 9: `replicas: 2` and `strategy: type: Recreate`. There is no `rollingUpdate` block: `maxSurge` and `maxUnavailable` apply only to `RollingUpdate`, and the API rejects them next to `Recreate`.
- Lines 10 to 20: a selector and a template with the same label, and one container. The name and labels end in `-recreate-demo` so that this demo can never mix with the real Deployment.

**5. Watching a rollout: a labelled documentation sample.** The commands to start and watch one (the image change is the usual trigger, `kubectl set image` or an edited file):

```
$ kubectl set image deployment/accounts-api accounts-api=accounts-api:1.1 -n accounts-dev
deployment.apps/accounts-api image updated

$ kubectl rollout status deployment/accounts-api -n accounts-dev
Waiting for deployment "accounts-api" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "accounts-api" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "accounts-api" rollout to finish: 1 old replicas are pending termination...
deployment "accounts-api" successfully rolled out
```

**How to read this output:** this is a **sample from the Kubernetes task page "Update a Deployment Without Downtime"** (https://kubernetes.io/docs/tasks/run-application/update-deployment-rolling/), **not run here**; the page shows these four lines for `nginx-deployment` and its own example image, and the Accounts API's names are substituted. `image updated` only confirms the template was stored (this is the change that creates the new ReplicaSet, [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)). `rollout status` **blocks and prints progress** until the rollout finishes: "1 out of 2 new replicas have been updated" is the first new Pod done, "1 old replicas are pending termination" is the last old Pod being removed, and the last line, with exit code 0, means every new Pod is ready. If the rollout cannot finish, the command waits and then fails after the progress deadline (`progressDeadlineSeconds`, default 600 seconds); a pipeline uses that exit code to decide whether to go back ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).

**6. A broken release: why `maxUnavailable: 0` and an honest readiness probe belong together.** Suppose the new image starts but its readiness probe never passes. With `maxSurge 1`, `maxUnavailable 0` the controller has created one new Pod and **must not remove** an old one until a new one is ready, so it stops: two old Pods keep serving, the new Pod stays `0/1`, and after the deadline the Deployment's `Progressing` condition becomes `False` with reason `ProgressDeadlineExceeded` (the Deployments page lists this reason). Users notice nothing; the engineer sees a stuck rollout ([doc 12](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe)) and runs `rollout undo`. With a readiness probe that always says "ready", the new broken Pods would be counted as ready and the old ones removed: the probe is what makes the pacing safe.

**7. History and rollback.** Every template change makes a new ReplicaSet and a new **revision**. The old ReplicaSets stay at `replicas: 0` for rollback, up to `revisionHistoryLimit` (default 10; the Accounts API manifest sets 5).

![Revision history and rollback](../diagrams/doc09_rollout_history.png)

**How to read this diagram:** on the left, after three applies, the Deployment keeps three revisions (grey and green): image 1.0, 1.1 and 1.2; the green one, revision 3, is the live one. In the middle, the command `kubectl rollout undo deployment/accounts-api --to-revision=1` (amber). On the right, the result: revision 1 is **not** a fourth copy: its ReplicaSet was scaled up again and **renumbered as revision 4** (green, image 1.0), and revision 1 is gone from the list. The notes say how many revisions are kept and that a rollback is a normal rolling update, so `maxSurge` and `maxUnavailable` apply to it too.

The commands and their documented outputs, as a **sample from the Deployments page** (https://kubernetes.io/docs/concepts/workloads/controllers/deployment/), **not run here**:

```
$ kubectl rollout history deployment/accounts-api -n accounts-dev
deployment.apps/accounts-api
REVISION  CHANGE-CAUSE
1         <none>
2         <none>

$ kubectl rollout undo deployment/accounts-api -n accounts-dev
deployment.apps/accounts-api rolled back

$ kubectl rollout undo deployment/accounts-api --to-revision=1 -n accounts-dev
```

**How to read this output:** `REVISION` is the revision number; `CHANGE-CAUSE` is empty (`<none>`) unless the Deployment has the annotation `kubernetes.io/change-cause` (a short text you set, for example the image tag or a pipeline build number). `rollout undo` with no option goes back **one** revision, to the previous one; `--to-revision=N` goes to a chosen one, and `kubectl rollout history deployment/accounts-api --revision=2` shows the Pod template of revision 2 so you can check what you are going back to. The reply `rolled back` means the template was restored; the Pods then change by the normal rolling update, which you watch with `rollout status`.

**8. Other rollout commands, and one trap.** `kubectl rollout restart deployment/accounts-api` restarts all Pods by changing an annotation of the Pod template; by the rule of [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) that makes a new ReplicaSet, so it is a normal rolling update. `kubectl rollout pause` and `resume` stop and continue a rollout, so that several edits can be made as one. The trap: **a file with `image: accounts-api:latest`** never changes when a new image is pushed under the same tag, so the template stays the same and **no rollout starts**; use a new tag per build ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)), as the pipeline in [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) does (`44-1dcebe6`).

### Connecting back

The simple version said two numbers set the pace: extra Pods allowed and missing Pods allowed. The table works them out with the two roundings, the simulation plays the rounds under the two limits (and an `assert` proves it never leaves them), and the diagram draws the five moments. The shop holds: hire first, check the till, then let one go. Recreate is closing the shop. Rollback is the previous manager's schedule taken out of the drawer.
