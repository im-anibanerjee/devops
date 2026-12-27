# write 300 numbered log lines of about 100 characters to stdout
for number in range(300):
    print(f"line {number:04d} " + "x" * 90, flush=True)
