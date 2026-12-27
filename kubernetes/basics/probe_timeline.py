# TEACHING SIMULATION of probe timing. not a cluster, not kubernetes output.
# it works out WHEN a kubelet that follows the documented rules would act, for a container that is started at t=0,
# whose app answers /docs only from second "up_at" and stops answering at second "hang_at" (None = never).
# rules used: the first probe runs initialDelaySeconds after start, then every periodSeconds;
# failureThreshold failures IN A ROW trigger the action; one success resets the count;
# a liveness or readiness probe does not start until the startup probe has succeeded.
# a probe that takes longer than timeoutSeconds counts as a failure (here the app either answers at once or not at all).

def run(title, up_at, hang_at, startup=None, readiness=None, liveness=None, horizon=200):
    print(f"--- {title}")
    print(f"    app answers from t={up_at}s" + (f", hangs at t={hang_at}s" if hang_at else ""))
    answering = lambda t: t >= up_at and (hang_at is None or t < hang_at)
    gate_open_at = 0
    events = []
    def probes(name, cfg, start_t, action):
        fails, ok_since, t, state = 0, None, start_t + cfg["initialDelaySeconds"], None
        while t < horizon:
            if answering(t):
                fails = 0
                if state != "ok":
                    state = "ok"; events.append((t, f"{name} probe succeeds -> {action['ok']}"))
                    if name == "startup": return t
            else:
                fails += 1
                events.append((t, f"{name} probe fails ({fails} of {cfg['failureThreshold']})"))
                if fails >= cfg["failureThreshold"]:
                    events.append((t, f"{name} threshold reached -> {action['fail']}"))
                    return -t
            t += cfg["periodSeconds"]
        return None
    if startup:
        r = probes("startup", startup, 0, {"ok": "startup done, liveness and readiness may begin", "fail": "container is killed and restarted"})
        if r is None or r < 0:
            for t, e in events: print(f"    t={t:>4}s  {e}")
            print(); return
        gate_open_at = r
    if readiness:
        probes("readiness", readiness, gate_open_at, {"ok": "Pod is READY, added to the Service endpoints", "fail": "Pod is NOT READY, removed from the Service endpoints (container keeps running)"})
    if liveness:
        probes("liveness", liveness, gate_open_at, {"ok": "(nothing to do)", "fail": "container is KILLED and restarted"})
    for t, e in sorted(events, key=lambda x: x[0]): print(f"    t={t:>4}s  {e}")
    print()

print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
R = dict(initialDelaySeconds=0, periodSeconds=5, failureThreshold=3)
L = dict(initialDelaySeconds=0, periodSeconds=10, failureThreshold=3)
run("A. readiness probe only, the app needs 6 seconds to start", up_at=6, hang_at=None, readiness=R, horizon=30)
run("B. readiness probe only, the app hangs at t=105", up_at=6, hang_at=105, readiness=R, horizon=140)
run("C. liveness probe only, the app hangs at t=105", up_at=6, hang_at=105, liveness=L, horizon=140)
run("D. a too eager liveness probe (period 2, threshold 3, no startup probe), the app needs 6 seconds to start",
    up_at=6, hang_at=None, liveness=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=3), horizon=30)
run("E. the same eager liveness probe protected by a startup probe (period 2, threshold 30 = 60 s allowed)",
    up_at=6, hang_at=None, startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=30),
    liveness=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=3), readiness=R, horizon=30)
run("F. a startup probe that is too short (period 2, threshold 2 = 4 s allowed) for an app that needs 6 s",
    up_at=6, hang_at=None, startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=2), horizon=30)
run("G. the three probes of accounts-api-deployment.yaml (startup 2 s x 30, readiness 5 s x 3, liveness 10 s x 3), the app needs 6 s and hangs at t=105",
    up_at=6, hang_at=105,
    startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=30),
    readiness=dict(initialDelaySeconds=0, periodSeconds=5, failureThreshold=3),
    liveness=dict(initialDelaySeconds=0, periodSeconds=10, failureThreshold=3), horizon=140)
