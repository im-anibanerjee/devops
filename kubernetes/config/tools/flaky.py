import os, sys
p = "/state/count"
n = int(open(p).read()) + 1 if os.path.exists(p) else 1
open(p, "w").write(str(n))
if n < int(sys.argv[1]):
    print(f"attempt {n}: failing on purpose"); sys.exit(1)
print(f"attempt {n}: the work is done"); sys.exit(0)
