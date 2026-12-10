#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/sensor.env
for path in "$ROOT_CA" "$DEVICE_CERT" "$DEVICE_KEY"; do test -r "$path" || { echo "Cannot read $path" >&2; exit 2; }; done
python3 - "$IOT_HOST" <<'PY'
import ipaddress
import socket
import sys
answers = {entry[4][0] for entry in socket.getaddrinfo(sys.argv[1], 8883, socket.AF_INET)}
if not answers or any(ipaddress.ip_address(ip) not in ipaddress.ip_network("10.20.0.0/16") for ip in answers):
    sys.exit("IoT hostname must resolve to the private VitalStream VPC endpoint")
PY
exec python3 telemetry/sensor.py --host "$IOT_HOST" --ca "$ROOT_CA" --cert "$DEVICE_CERT" --key "$DEVICE_KEY"
