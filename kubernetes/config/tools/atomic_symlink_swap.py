# imitates the technique the kubelet uses to update a mounted ConfigMap: a new timestamped folder, then ONE atomic symlink swap.
# this is a TEACHING IMITATION built with real files and real symlinks; it is not kubelet code.
import os, sys, tempfile, time

root = tempfile.mkdtemp(prefix="d11-cm-")
def write_version(stamp, text):
    d = os.path.join(root, f"..{stamp}")
    os.makedirs(d)
    open(os.path.join(d, "app.conf"), "w").write(text)
    return d

def publish(stamp):
    # step 1: make the new symlink ..data_tmp -> ..STAMP ; step 2: rename it over ..data (rename is atomic)
    tmp = os.path.join(root, "..data_tmp")
    os.symlink(f"..{stamp}", tmp)
    os.rename(tmp, os.path.join(root, "..data"))
    link = os.path.join(root, "app.conf")
    if not os.path.islink(link):
        os.symlink(os.path.join("..data", "app.conf"), link)   # the visible file points through ..data

def show(title):
    print(f"--- {title}")
    for name in sorted(os.listdir(root)):
        p = os.path.join(root, name)
        print(f"  {name:22} {'-> ' + os.readlink(p) if os.path.islink(p) else '(folder)'}")
    print("  reading app.conf :", repr(open(os.path.join(root, "app.conf")).read()))

write_version("2026_12_27_10", "color=blue\n"); publish("2026_12_27_10")
show("first version published")
held = open(os.path.join(root, "app.conf"))        # a program that keeps the file open
write_version("2026_12_27_11", "color=green\n"); publish("2026_12_27_11")
show("after the swap (new version published)")
print("  the program that kept the OLD file open still reads:", repr(held.read()))
