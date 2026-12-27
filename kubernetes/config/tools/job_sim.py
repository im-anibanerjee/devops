# TEACHING SIMULATION, not a cluster, not Kubernetes output.
# an attempt is a new pod with restartPolicy Never, and a container restart inside the same pod with OnFailure; the counting idea is the same.
# the numbers (completions, parallelism, backoffLimit, concurrencyPolicy) are read from the REAL manifests;
# the pod outcomes are scripted. usage: python3 job_sim.py jobs/job-toy.yaml jobs/cronjob-recurring-bills.yaml
import sys, yaml
job = yaml.safe_load(open(sys.argv[1])); cj = yaml.safe_load(open(sys.argv[2]))
s = job["spec"]; comp, par, limit = s["completions"], s["parallelism"], s["backoffLimit"]
print(f"job {job['metadata']['name']}: completions={comp} parallelism={par} backoffLimit={limit} restartPolicy={s['template']['spec']['restartPolicy']}")

def run_job(outcomes):
    done = failed = 0; script = list(outcomes); n = 0
    while done < comp:
        wave = min(par, comp - done)
        for _ in range(wave):
            n += 1; ok = script.pop(0) if script else True
            print(f"  attempt {n}: {'Succeeded' if ok else 'Failed'}")
            if ok: done += 1
            else:
                failed += 1
                if failed > limit:
                    print(f"  failures {failed} > backoffLimit {limit}: the Job is marked Failed, no more attempts"); return
    print(f"  {done} of {comp} completions reached: the Job is Complete (failed attempts along the way: {failed})")

print("run 1: every pod succeeds");  run_job([])
print("run 2: pod 2 fails once");    run_job([True, False])
print("run 3: every pod fails");     run_job([False] * 9)

pol = cj["spec"]["concurrencyPolicy"]
print(f"\ncronjob {cj['metadata']['name']}: schedule {cj['spec']['schedule']!r} concurrencyPolicy={pol}")
print("a run is still going (a slow day) when the next tick arrives:")
for p in ["Allow", "Forbid", "Replace"]:
    what = {"Allow": "start the new Job too: two run at once",
            "Forbid": "skip the new tick: the old Job keeps going",
            "Replace": "cancel the old Job and start the new one"}[p]
    print(f"  {p:8} -> {what}" + ("   <- the manifest's choice" if p == pol else ""))
