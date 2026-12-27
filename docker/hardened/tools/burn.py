# do a fixed amount of work and print how long it took, then show how often the kernel paused the container
import pathlib
import time

start = time.perf_counter()
cpu_start = time.process_time()
total = 0
for number in range(12_000_000):
    total += number * number % 7
elapsed = time.perf_counter() - start
cpu_used = time.process_time() - cpu_start
print(f"wall clock {elapsed:.1f} s, cpu time used {cpu_used:.1f} s")
for line in pathlib.Path("/sys/fs/cgroup/cpu/cpu.stat").read_text().splitlines():
    if line.split()[0] in ("nr_periods", "nr_throttled"):
        print(line)
