import socket, sys
# ask the resolver for every address of every name given on the command line
for name in sys.argv[1:]:
    try:
        found = sorted({item[4][0] for item in socket.getaddrinfo(name, None, socket.AF_INET)})
        print(f"{name} -> {' '.join(found)}")
    except socket.gaierror as err:
        print(f"{name} -> FAILED ({err})")
