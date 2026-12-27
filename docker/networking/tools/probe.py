import socket, sys
# try to open a tcp connection to HOST PORT and say what happened
host, port = sys.argv[1], int(sys.argv[2])
try:
    with socket.create_connection((host, port), timeout=3):
        print(f"connect to {host}:{port} -> OK")
except OSError as err:
    print(f"connect to {host}:{port} -> FAILED ({err})")
