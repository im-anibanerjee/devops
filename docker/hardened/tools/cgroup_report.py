# print the cgroup (version 1) numbers a container can read about itself
import pathlib

base = pathlib.Path("/sys/fs/cgroup")
rows = [
    ("memory limit (bytes)", "memory/memory.limit_in_bytes"),
    ("memory soft limit (bytes)", "memory/memory.soft_limit_in_bytes"),
    ("memory in use now (bytes)", "memory/memory.usage_in_bytes"),
    ("memory highest so far (bytes)", "memory/memory.max_usage_in_bytes"),
    ("times the limit was hit", "memory/memory.failcnt"),
    ("process limit", "pids/pids.max"),
    ("processes now", "pids/pids.current"),
]
for label, name in rows:
    print(f"{label:32} {(base / name).read_text().strip()}")
