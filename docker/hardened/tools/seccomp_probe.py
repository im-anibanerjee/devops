# call three system calls directly, and print what the kernel answers
import ctypes
import errno
import os

libc = ctypes.CDLL(None, use_errno=True)
SYS_KEYCTL, SYS_ADD_KEY, SYS_REBOOT = 250, 248, 169


def call(label, number, *args):
    ctypes.set_errno(0)
    result = libc.syscall(number, *args)
    code = ctypes.get_errno()
    answer = "no error" if result != -1 else f"error {code} {errno.errorcode.get(code, '?')} ({os.strerror(code)})"
    print(f"{label}: {answer}")


# keyctl(KEYCTL_GET_KEYRING_ID, KEY_SPEC_SESSION_KEYRING): asks for the id of the session keyring
call("keyctl  (kernel key store)", SYS_KEYCTL, 0, ctypes.c_long(-3), 0)
# add_key with an empty type: a harmless call that is rejected for a different reason when it is allowed to run
call("add_key (kernel key store)", SYS_ADD_KEY, 0, 0, 0, 0, 0)
# reboot with a zero magic number: the kernel refuses it for lack of the SYS_BOOT capability, with or without seccomp
call("reboot  (needs SYS_BOOT)  ", SYS_REBOOT, 0, 0, 0, 0)
