# start child processes until the kernel says no, then report how many it allowed
import os
import time

children = []
try:
    for number in range(1, 200):
        pid = os.fork()
        if pid == 0:
            time.sleep(3)
            os._exit(0)
        children.append(pid)
except BlockingIOError as exc:
    print(f"fork number {number} was refused: {exc.strerror} (errno {exc.errno})")
print(f"children started before the refusal: {len(children)}")
for pid in children:
    os.waitpid(pid, 0)
