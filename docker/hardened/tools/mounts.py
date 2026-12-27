# print the file system type and the plain flags (without the long path options) of two mount points
for line in open("/proc/mounts"):
    device, point, kind, options = line.split()[:4]
    if point in ("/", "/tmp"):
        flags = [o for o in options.split(",") if "=" not in o]
        print(point, kind, ",".join(flags))
