"""Carry a lab Ethernet segment inside the UDP flow protected by strongSwan."""
import fcntl
import os
import select
import socket
import struct
import sys

device, side = sys.argv[1:]
networks = {"primary": ("172.29.1.1", "172.29.1.2"), "backup": ("172.29.2.1", "172.29.2.2")}
hospital, cloud = networks[device]
local, remote = {"hospital": (hospital, cloud), "cloud": (cloud, hospital)}[side]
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
