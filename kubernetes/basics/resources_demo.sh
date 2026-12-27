set -u
WORK='import time
t = time.time(); c = time.process_time()
n = 0
for i in range(12_000_000):
    n += i
print("busy loop: wall clock", round(time.time() - t, 2), "s, cpu time used", round(time.process_time() - c, 2), "s")'
echo '--- 1. memory: the app under a limit (what kubelet and the runtime set for resources.limits.memory) ---'
echo '$ docker run -d --name d09-mem --memory 256m accounts-api:1.0'
docker run -d --name d09-mem --memory 256m accounts-api:1.0 >/dev/null
sleep 8
echo '$ docker exec d09-mem cat /sys/fs/cgroup/memory/memory.limit_in_bytes     (the limit as the kernel sees it)'
docker exec d09-mem cat /sys/fs/cgroup/memory/memory.limit_in_bytes
echo '$ docker stats --no-stream --format "{{.Name}} memory={{.MemUsage}} cpu={{.CPUPerc}}" d09-mem'
docker stats --no-stream --format "{{.Name}} memory={{.MemUsage}} cpu={{.CPUPerc}}" d09-mem
docker rm -f d09-mem >/dev/null
echo
echo '--- 2. memory: the same app at a limit that is too small ---'
for m in 48m 64m 96m; do
  docker run -d --name d09-mem$m --memory $m --memory-swap $m accounts-api:1.0 >/dev/null
  sleep 9
  echo "\$ docker inspect -f ... d09-mem$m      (limit $m)"
  docker inspect -f "  status={{.State.Status}} exit={{.State.ExitCode}} OOMKilled={{.State.OOMKilled}} restarts={{.RestartCount}}" d09-mem$m
  docker rm -f d09-mem$m >/dev/null
done
echo
echo '--- 3. memory: a program that asks for more than its limit ---'
echo '$ docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print(\"allocated\")"'
docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print('allocated')"
echo "shell exit code: $?"
echo '$ docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom'
docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom
docker rm -f d09-oom >/dev/null
echo
echo '--- 4. cpu: the same busy loop with no limit and with a quarter of a core ---'
echo '$ docker run --rm pybase:2 python3 -c "<busy loop>"'
docker run --rm pybase:2 python3 -c "$WORK"
echo '$ docker run --rm --cpus 0.25 pybase:2 python3 -c "<busy loop>; print the cpu.stat counters>"'
docker run --rm --cpus 0.25 pybase:2 python3 -c "$WORK
print(open('/sys/fs/cgroup/cpu/cpu.stat').read().strip())"
echo
echo '--- 5. the arithmetic kubernetes uses to turn requests into cpu weights (cgroup v1 shares = millicores * 1024 / 1000) ---'
python3 -c "
for m in (100, 250, 500, 1000):
    print(f'request {m:>4}m  ->  cpu.shares {max(2, m*1024//1000)}')"
