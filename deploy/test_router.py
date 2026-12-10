import tempfile
import subprocess
from pathlib import Path
from router import render
from xml.etree.ElementTree import Element, SubElement, ElementTree

with tempfile.TemporaryDirectory() as tmp:
    dest = Path(tmp)
    doc = Element("vpn_connection")
    for index in (1, 2):
        tunnel = SubElement(doc, "ipsec_tunnel")
        for name, host, asn in (("customer_gateway", 1, 65010), ("vpn_gateway", 2, 64512)):
            side = SubElement(tunnel, name)
            outside = SubElement(side, "tunnel_outside_address")
            SubElement(outside, "ip_address").text = "192.0.2.1" if host == 1 else f"198.51.100.{index}"
            inside = SubElement(side, "tunnel_inside_address")
            SubElement(inside, "ip_address").text = f"169.254.{index}.{host}"
            SubElement(inside, "network_cidr").text = "30"
            SubElement(SubElement(side, "bgp"), "asn").text = str(asn)
        SubElement(SubElement(tunnel, "ike"), "pre_shared_key").text = "OfflineFixtureOnly"
    xml = dest / "vpn.xml"
    ElementTree(doc).write(xml)
    render(xml, dest)
    assert (dest / "aws.conf").read_text().count("conn aws") == 2
    subprocess.run(["bash", "-n", dest / "links.sh"], check=True)
    subprocess.run(["bird", "-p", "-c", dest / "bird.conf"], check=True)
    print("Both tunnel configurations rendered; BIRD and shell syntax verified.")
