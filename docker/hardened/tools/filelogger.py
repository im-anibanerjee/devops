# a program that logs the wrong way (to a file inside the container) and the right way (to stdout)
import sys
import time

with open("/tmp/app.log", "a") as handle:
    for number in range(3):
        handle.write(f"to the file: line {number}\n")
        handle.flush()
        print(f"to stdout: line {number}", flush=True)
        time.sleep(0.2)
