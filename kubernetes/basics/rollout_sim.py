# TEACHING SIMULATION of the rolling update arithmetic of a Deployment. not a cluster, not kubernetes output.
# it applies the documented limits: total pods <= replicas + maxSurge, ready pods >= replicas - maxUnavailable.
# percentages: maxSurge rounds UP, maxUnavailable rounds DOWN (as the kubernetes documentation says).
import math, sys

def limits(replicas, surge, unavail):
    s = math.ceil(replicas * int(surge[:-1]) / 100) if isinstance(surge, str) else surge
    u = math.floor(replicas * int(unavail[:-1]) / 100) if isinstance(unavail, str) else unavail
    if s == 0 and u == 0:
        raise SystemExit("maxSurge and maxUnavailable cannot both be 0 (the api server rejects it)")
    return s, u

def rolling(replicas, surge, unavail):
    s, u = limits(replicas, surge, unavail)
    print(f"replicas={replicas} maxSurge={surge} -> {s} extra pod(s) allowed; maxUnavailable={unavail} -> {u} pod(s) may be missing")
    print(f"  so: at most {replicas + s} pods in total, at least {replicas - u} ready at every moment")
    print(f"  {'round':<6}{'old':>4}{'new':>5}{'(of which ready)':>18}{'total':>7}{'ready':>7}   what happened")
    old, new_ready, new_pending, rnd = replicas, 0, 0, 0
    worst_ready, worst_total = replicas, replicas
    while not (old == 0 and new_ready == replicas):
        rnd += 1
        new_total = new_ready + new_pending
        create = max(0, min(replicas - new_total, replicas + s - (old + new_total)))
        new_pending += create
        ready = old + new_ready
        remove = min(old, max(0, ready - (replicas - u)))
        old -= remove
        total, ready_now = old + new_ready + new_pending, old + new_ready
        worst_ready, worst_total = min(worst_ready, ready_now), max(worst_total, total)
        assert total <= replicas + s and ready_now >= replicas - u
        print(f"  {rnd:<6}{old:>4}{new_ready + new_pending:>5}{new_ready:>18}{total:>7}{ready_now:>7}   create {create} new, remove {remove} old")
        new_ready, new_pending = new_ready + new_pending, 0       # the new pods pass their readiness probe
        if rnd > 50: raise SystemExit("did not finish")
    print(f"  {rnd + 1:<6}{old:>4}{new_ready:>5}{new_ready:>18}{old + new_ready:>7}{old + new_ready:>7}   all new and ready, done")
    print(f"  lowest number of ready pods during the rollout: {worst_ready}; highest total: {worst_total}\n")

def recreate(replicas):
    print(f"strategy Recreate, replicas={replicas}")
    print(f"  {'step':<6}{'old':>4}{'new':>5}{'ready':>7}   what happened")
    print(f"  1     {replicas:>4}{0:>5}{replicas:>7}   before")
    print(f"  2     {0:>4}{0:>5}{0:>7}   all old pods stopped first (the gap: nothing serves traffic)")
    print(f"  3     {0:>4}{replicas:>5}{0:>7}   new pods created, not ready yet")
    print(f"  4     {0:>4}{replicas:>5}{replicas:>7}   new pods ready, done\n")

print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
cases = [(2, 1, 0), (4, 1, 0), (4, "25%", "25%"), (10, "25%", "25%"), (3, 0, 1), (3, 2, 1)]
for r, s, u in cases:
    rolling(r, s, u)
recreate(4)
