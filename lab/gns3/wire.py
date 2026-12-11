"""Connect four Linux TAPs to four GNS3 UDP NIOs through a framed local pipe."""
import argparse
import os
import re
import socket
import struct
import subprocess
import sys
import threading

HEADER = struct.Struct("!BH")
PORT = 36100


def read_exact(stream, size):
    data = bytearray()
    while len(data) < size:
        chunk = stream.read(size - len(data))
        if not chunk:
            raise EOFError
        data.extend(chunk)
    return bytes(data)


def forward(readers, writers, stream_in, stream_out):
    lock = threading.Lock()

    def emit(index):
        while True:
            data = readers[index]()
            with lock:
                stream_out.write(HEADER.pack(index, len(data)) + data)
                stream_out.flush()

    for i in range(len(readers)):
        threading.Thread(target=emit, args=(i,), daemon=True).start()
    try:
        while True:
            index, size = HEADER.unpack(read_exact(stream_in, HEADER.size))
            if index >= len(writers):
                raise ValueError("Unknown lab port")
            writers[index](read_exact(stream_in, size))
    except EOFError:
        return


def guest(namespaces):
    import ctypes
    import fcntl
    libc = ctypes.CDLL(None, use_errno=True)
    taps = []
    if len(namespaces) != 2:
        raise ValueError("Expected the hospital and cloud namespace names")
    match = re.fullmatch(r"vs-h-([1-9][0-9]{0,9})", namespaces[0])
    if not match:
        raise ValueError("Invalid hospital namespace")
    pid = int(match[1])
    if namespaces[1] != f"vs-c-{pid}":
        raise ValueError("Expected the cloud namespace of the same lab run")
    for role in ("h", "c"):
        fd = os.open(f"/run/netns/vs-{role}-{pid}", os.O_RDONLY | os.O_NOFOLLOW)
        try:
            if libc.setns(fd, 0) != 0:
                raise OSError(ctypes.get_errno(), "setns")
        finally:
            os.close(fd)
        for name in (b"wan1", b"wan2"):
            fd = os.open("/dev/net/tun", os.O_RDWR)
            fcntl.ioctl(fd, 0x400454CA, struct.pack("16sH", name, 0x1002))
            taps.append(fd)
    forward([lambda fd=fd: os.read(fd, 65535) for fd in taps],
            [lambda data, fd=fd: os.write(fd, data) for fd in taps],
            sys.stdin.buffer, sys.stdout.buffer)


def host(command):
    sockets = []
    for index in range(4):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.bind(("127.0.0.1", PORT + index))
        sock.connect(("127.0.0.1", PORT + 10 + index))
        sockets.append(sock)
    proc = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        forward([lambda s=s: s.recv(65535) for s in sockets],
                [s.send for s in sockets], proc.stdout, proc.stdin)
    finally:
        proc.stdin.close()
        proc.wait(timeout=10)
        for sock in sockets:
            sock.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("host", "guest"))
    parser.add_argument("args", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if args.mode == "guest":
        guest(args.args)
    else:
        host(args.args)
