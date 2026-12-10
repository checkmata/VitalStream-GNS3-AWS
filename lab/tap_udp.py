"""Carry a lab Ethernet segment inside the UDP flow protected by strongSwan."""
import fcntl
import os
import select
import socket
import struct
import sys

device, local, remote = sys.argv[1:]
tap = os.open("/dev/net/tun", os.O_RDWR)
fcntl.ioctl(tap, 0x400454CA, struct.pack("16sH", device.encode(), 0x1002))
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
    sock.bind((local, 5555))
    sock.connect((remote, 5555))
    while True:
        ready, _, _ = select.select([tap, sock], [], [])
        if tap in ready:
            sock.send(os.read(tap, 65535))
        if sock in ready:
            try:
                os.write(tap, sock.recv(65535))
            except ConnectionRefusedError:
                continue
            except OSError as exc:
                if exc.errno != 5:
                    raise
