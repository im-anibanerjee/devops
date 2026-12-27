# doc 06 section observe: the same event as an unstructured line and as a structured line, and what a search can do with each
import json
import re

unstructured = [
    "Transfer 8282620468 from 1 to 2 of 25.00 completed in 59 ms",
    "transfer b39599b7ef failed: account 2 is frozen",
    "Transfer 77aa10 from 3 to 4 of 10.00 completed in 41 ms",
]
structured = [
    {"event": "transfer_state", "transfer_id": "8282620468", "state": "COMPLETED", "ms": 59, "cid": "ebfaa8c01214"},
    {"event": "transfer_state", "transfer_id": "b39599b7ef", "state": "COMPENSATED", "reason": "account_frozen", "cid": "d88d1902b4b3"},
    {"event": "transfer_state", "transfer_id": "77aa10", "state": "COMPLETED", "ms": 41, "cid": "9c0a13b2e771"},
]
print("question: how many transfers completed, and how long did they take?")
done = [l for l in unstructured if "completed" in l]
ms = [int(re.search(r"in (\d+) ms", l).group(1)) for l in done]
print("  unstructured text: needed a hand-written pattern per line shape ->", len(done), "completed, ms", ms)
done = [e for e in structured if e["state"] == "COMPLETED"]
print("  structured fields: filter on a field, read another               ->", len(done), "completed, ms", [e["ms"] for e in done])
print("question: why did b39599b7ef fail?")
print("  unstructured text:", [l for l in unstructured if "b39599b7ef" in l][0])
print("  structured fields:", json.dumps(next(e for e in structured if e["transfer_id"] == "b39599b7ef")))
