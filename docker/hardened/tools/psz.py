# list processes with their state letter (Z means zombie) by reading /proc
import os

for pid in sorted(int(p) for p in os.listdir("/proc") if p.isdigit()):
    try:
        text = open(f"/proc/{pid}/stat").read()
    except OSError:
        continue
    name = text[text.index("(") + 1:text.rindex(")")]
    state, parent = text[text.rindex(")") + 2:].split()[:2]
    print(f"pid {pid:3} parent {parent:3} state {state}  {name}")
