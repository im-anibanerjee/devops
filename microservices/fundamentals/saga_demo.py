# doc 06 section data: the saga pattern in its smallest form, plain python, no network
# a saga is a list of steps, each with an "undo". if step n fails, the undo of steps n-1 down to 1 runs, in reverse order
# the real version of this, over http between real services, is doc 07 section saga
class StepFailed(Exception):
    pass


def run_saga(steps, show=print):
    done = []
    for name, do, undo in steps:
        try:
            show(f"do   {name}")
            do()
            done.append((name, undo))
        except StepFailed as exc:
            show(f"FAIL {name}: {exc}")
            for done_name, done_undo in reversed(done):
                show(f"undo {done_name}")
                done_undo()
            return "rolled back by compensation"
    return "completed"


def transfer(amount, target_frozen):
    balances = {"asha": 10000, "ben": 500}

    def debit():
        balances["asha"] -= amount

    def undo_debit():
        balances["asha"] += amount

    def credit():
        if target_frozen:
            raise StepFailed("account of ben is frozen")
        balances["ben"] += amount

    def undo_credit():
        balances["ben"] -= amount

    print(f"start: {balances}")
    steps = [("debit asha", debit, undo_debit), ("credit ben", credit, undo_credit)]
    result = run_saga(steps)
    print(f"{result}: {balances}")


print("--- a transfer that works ---")
transfer(2500, target_frozen=False)
print("--- a transfer whose second step fails ---")
transfer(2500, target_frozen=True)
print("--- note: between 'do debit asha' and 'undo debit asha' the money really was missing from asha's account ---")
print("--- a saga is not a database transaction: other readers can see the half-finished state ---")
