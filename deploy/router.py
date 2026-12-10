"""Render strongSwan starter, Linux VTI and BIRD 2 files for a dedicated GNS3 router."""
import ipaddress
import os
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def render(xml, directory):
    tunnels = ET.parse(xml).findall(".//ipsec_tunnel")
    if len(tunnels) != 2:
        raise ValueError("Expected two AWS VPN tunnels")
    conf = ["config setup", "    uniqueids=no"]
    secrets = []
    bird = [
        "router id 10.10.1.1;", "protocol device {}",
        'protocol direct { ipv4; interface "lan0"; }',
        "protocol kernel { ipv4 { import none; export where source = RTS_BGP; }; }",
    ]
    links = ["#!/usr/bin/env bash", "set -euo pipefail",
             "sysctl -qw net.ipv4.ip_forward=1",
             "sysctl -qw net.ipv4.conf.all.rp_filter=0"]
    for index, tunnel in enumerate(tunnels, 1):
        def addr(path):
            return str(ipaddress.IPv4Address(tunnel.findtext(path)))
        left, right = "customer_gateway/", "vpn_gateway/"
        peer = addr(right + "tunnel_outside_address/ip_address")
        public = addr(left + "tunnel_outside_address/ip_address")
        inside = addr(left + "tunnel_inside_address/ip_address")
        neighbor = addr(right + "tunnel_inside_address/ip_address")
        prefix = int(tunnel.findtext(left + "tunnel_inside_address/network_cidr"))
        local_as = int(tunnel.findtext(left + "bgp/asn"))
        remote_as = int(tunnel.findtext(right + "bgp/asn"))
        key = tunnel.findtext("ike/pre_shared_key", "")
        if not re.fullmatch(r"[A-Za-z0-9._]+", key):
            raise ValueError("Unexpected pre-shared key format")
        secrets.append(f'{public} {peer} : PSK "{key}"')
        conf.extend([f"conn aws{index}", "    keyexchange=ikev2", "    authby=psk",
                     "    left=%defaultroute", f"    leftid={public}", f"    right={peer}",
                     "    leftsubnet=0.0.0.0/0", "    rightsubnet=0.0.0.0/0",
                     "    ike=aes256-sha256-modp2048!", "    esp=aes256-sha256-modp2048!",
                     f"    mark={index}", "    dpdaction=restart", "    keyingtries=%forever",
                     "    mobike=no", "    auto=start"])
        dev = f"vsaws{index}"
        links.extend([f"local=$(ip -4 route get {peer} | awk '{{for(i=1;i<=NF;i++) if($i==\"src\") print $(i+1)}}')",
                      f'ip tunnel change {dev} mode vti local "$local" remote {peer} key {index} 2>/dev/null || ip tunnel add {dev} mode vti local "$local" remote {peer} key {index}',
                      f"ip addr replace {inside}/{prefix} dev {dev}", f"ip link set {dev} mtu 1400 up",
                      f"sysctl -qw net.ipv4.conf.{dev}.disable_policy=1 net.ipv4.conf.{dev}.rp_filter=0"])
        bird.extend([f"protocol bgp aws{index} {{", f" local {inside} as {local_as};",
                     f" neighbor {neighbor} as {remote_as};",
                     f" ipv4 {{ import filter {{ if net = 10.20.0.0/16 then {{ bgp_local_pref = {110-index}; accept; }} reject; }};",
                     " export where net = 10.10.1.0/24; };", "}"])
    files = {"aws.conf": conf, "aws.secrets": secrets, "links.sh": links, "bird.conf": bird,
             "vitalstream-charon.conf": ["charon {", "    install_routes = no", "}"]}
    for name, lines in files.items():
        (directory / name).write_bytes(("\n".join(lines) + "\n").encode())


if __name__ == "__main__":
    os.umask(0o077)
    render(sys.argv[1], Path(sys.argv[2]))
