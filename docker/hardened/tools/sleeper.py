# a program with no signal handler that just waits
import os
import time

print("sleeper started as process", os.getpid(), flush=True)
time.sleep(600)
