import os
open("/run/secrets/db_password", "w").write("testpw-not-real")
for line in open("/proc/mounts"):
    if "/run/secrets" in line or line.split()[1] == "/":
        print(line.strip()[:110])
print("file:", open("/run/secrets/db_password").read())
