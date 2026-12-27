# try five things that need a capability, and print ok or the error
import os
import socket
import time


def attempt(label, fn):
    try:
        fn()
        print(f"{label}: ok")
    except OSError as exc:
        print(f"{label}: {type(exc).__name__}: {exc.strerror}")


attempt("chown a file to uid 1234 (CHOWN)", lambda: os.chown("/etc/passwd", 1234, 1234))
attempt("open a raw network socket (NET_RAW)", lambda: socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_ICMP))
attempt("create a device file (MKNOD)", lambda: os.mknod("/tmp/null2", 0o600 | 0o020000, os.makedev(1, 3)))
attempt("set the system clock (SYS_TIME)", lambda: time.clock_settime(time.CLOCK_REALTIME, time.time()))
# chroot last: it changes what the path /tmp means for every later line
attempt("change the root folder with chroot (SYS_CHROOT)", lambda: os.chroot("/tmp"))
