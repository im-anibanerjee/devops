# doc 06 section comm: a request that does slow work itself, against one that hands the work to a queue
# the queue here is queue.Queue inside one python process. it is an ILLUSTRATION of the idea, not a message broker:
# a real broker (RabbitMQ, Kafka, SQS) is a separate program on the network that keeps messages safe when programs stop
import queue
import threading
import time

SEND_SECONDS = 0.3
t0 = time.perf_counter()


def stamp() -> str:
    return f"[{time.perf_counter() - t0:4.1f}s]"


def send_email(to: str) -> None:
    time.sleep(SEND_SECONDS)
    print(f"{stamp()}   email sent to {to}")


print("--- A. synchronous: the transfer request sends the 3 emails itself, then answers ---")
t0 = time.perf_counter()
start = time.perf_counter()
for who in ("asha", "ben", "chitra"):
    send_email(who)
print(f"{stamp()} answer to the user after {time.perf_counter() - start:.2f}s")

print("--- B. with a queue: the request drops 3 messages in the queue and answers at once ---")
q: queue.Queue = queue.Queue()


def worker():
    while True:
        who = q.get()
        if who is None:
            return
        send_email(who)


t0 = time.perf_counter()
w = threading.Thread(target=worker)
w.start()
start = time.perf_counter()
for who in ("asha", "ben", "chitra"):
    q.put(who)
print(f"{stamp()} answer to the user after {time.perf_counter() - start:.4f}s (the emails are not sent yet)")
q.put(None)
w.join()
print(f"{stamp()} the worker has finished all the emails")

print("--- C. what the queue does not give you: a message that lives in a program's memory dies with the program ---")
import subprocess
import sys

writer = "import queue; q = queue.Queue(); [q.put(m) for m in ('asha', 'ben', 'chitra')]; print('process 1 put', q.qsize(), 'messages in its queue, then it exits')"
reader = "import queue; q = queue.Queue(); print('process 2 starts and finds', q.qsize(), 'messages')"
for code in (writer, reader):
    print(subprocess.run([sys.executable, "-c", code], capture_output=True, text=True).stdout.strip())
print("a real broker keeps the messages outside the programs (in memory of its own, usually also on disk) until a consumer confirms it processed one")
