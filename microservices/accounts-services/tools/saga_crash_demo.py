# doc 07 section saga: the transfers service dies between the two steps of a transfer, then a restart finishes the job
import sys

import httpx

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from localstack import Stack

H = {"X-API-Key": "key-made-up-test-value"}


def balances(s):
    return {a["holder"]: a["balance_cents"] for a in httpx.get(s.url("gateway") + "/accounts", headers=H).json()}


with Stack() as s:
    g = s.url("gateway")
    httpx.post(g + "/accounts", json={"holder": "Asha", "balance_cents": 10000}, headers=H)
    httpx.post(g + "/accounts", json={"holder": "Ben", "balance_cents": 500}, headers=H)
    print("balances before            :", balances(s))
    print("--- restart transfers with CRASH_AFTER_DEBIT=1 (it will exit right after the debit) ---")
    s.stop("transfers")
    s.start("transfers", {"CRASH_AFTER_DEBIT": "1"})
    r = httpx.post(g + "/transfers", json={"from_account_id": 1, "to_account_id": 2, "amount_cents": 2500}, headers=H)
    print("POST /transfers answered   :", r.status_code, r.json())
    print("balances after the crash   :", balances(s), " <- 2500 cents are in nobody's account")
    s.procs["transfers"].wait(5)
    s.start("transfers")
    print("--- transfers restarted normally; its own database remembered the state ---")
    for t in httpx.get(g + "/transfers", headers=H).json():
        print("transfer record            :", t["id"], t["state"], t["amount_cents"])
    r = httpx.post(g + "/transfers/recover", headers=H)
    print("POST /transfers/recover    :", r.status_code, r.json())
    print("balances after recovery    :", balances(s))
    for t in httpx.get(g + "/transfers", headers=H).json():
        print("transfer record            :", t["id"], t["state"], t["reason"])
    print("--- running recover again changes nothing ---")
    print("POST /transfers/recover    :", httpx.post(g + "/transfers/recover", headers=H).json())
    print("balances                   :", balances(s))
    print("--- transfers log lines about the crash and the recovery ---")
    for line in s.log_lines("transfers"):
        if any(k in line for k in ("crash", "transfer_state")):
            print(line)
