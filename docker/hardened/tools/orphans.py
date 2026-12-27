# make grandchildren that are left without a parent, the way shell scripts and some tools do
import os
import time

print("my pid is", os.getpid(), flush=True)
for number in range(3):
    child = os.fork()
    if child == 0:
        grandchild = os.fork()
        if grandchild == 0:
            time.sleep(1)      # the grandchild lives one second, then ends
            os._exit(0)
        os._exit(0)            # the child ends at once, so the grandchild is an orphan
    os.waitpid(child, 0)       # this program waits for its own children only
time.sleep(30)
