"""Carry a lab Ethernet segment inside the UDP flow protected by strongSwan."""
import fcntl
from ipaddress import IPv4Interface
import os
import select
import socket
import struct
import sys

device, side = sys.argv[1:]
wan = {"primary": b"wan1", "backup": b"wan2"}[device]
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as control:
    interface = struct.pack("256s", wan)
    local = socket.inet_ntoa(fcntl.ioctl(control, 0x8915, interface)[20:24])
    mask = socket.inet_ntoa(fcntl.ioctl(control, 0x891b, interface)[20:24])
network = IPv4Interface(f"{local}/{mask}").network
if network.prefixlen != 30 or not network.is_private:
    raise ValueError("Expected a private point-to-point /30")
hospital, cloud = map(str, network.hosts())
expected, remote = {"hospital": (hospital, cloud), "cloud": (cloud, hospital)}[side]
if local != expected:
    raise ValueError("WAN address does not match the router role")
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
