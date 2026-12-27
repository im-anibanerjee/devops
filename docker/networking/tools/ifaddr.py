import socket, fcntl, struct
# list every network interface the process can see, with its address and its mac
for index, name in socket.if_nameindex():
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    packed = struct.pack("256s", name.encode()[:15])
    try:
        ip = socket.inet_ntoa(fcntl.ioctl(sock.fileno(), 0x8915, packed)[20:24])
    except OSError:
        ip = "-"
    mac = ":".join(f"{b:02x}" for b in fcntl.ioctl(sock.fileno(), 0x8927, packed)[18:24])
    # iflink is the index of the other end of a veth pair, as seen from the sysfs mounted here
    peer = open("/sys/class/net/" + name + "/iflink").read().strip()
    print(f"index={index} name={name} ip={ip} mac={mac} peer_index={peer}")
