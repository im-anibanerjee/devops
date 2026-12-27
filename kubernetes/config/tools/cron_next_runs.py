# REAL: the croniter package (from pip) computes the next run times of the schedule written in the real CronJob manifest.
# the clock "now" is fixed so the output can be checked by hand. usage: python3 cron_next_runs.py cronjob-recurring-bills.yaml
import sys, yaml, datetime
from croniter import croniter
cj = yaml.safe_load(open(sys.argv[1]))
sched = cj["spec"]["schedule"]
start = datetime.datetime(2026, 12, 27, 7, 30, tzinfo=datetime.timezone.utc)
print("schedule from the manifest:", repr(sched), " timeZone:", cj["spec"].get("timeZone"))
fields = ["minute", "hour", "day of month", "month", "day of week"]
for f, v in zip(fields, sched.split()):
    print(f"  {f:13} = {v}")
it = croniter(sched, start)
print("pretend now is", start.strftime("%Y-%m-%d %H:%M UTC"), "- the next five runs:")
for _ in range(5):
    print("  ", it.get_next(datetime.datetime).strftime("%a %Y-%m-%d %H:%M UTC"))
for other in ["*/15 * * * *", "0 0 1 * *", "30 6 * * 1-5"]:
    it = croniter(other, start)
    print(f"{other!r:16} next two:", [it.get_next(datetime.datetime).strftime("%a %m-%d %H:%M") for _ in range(2)])
