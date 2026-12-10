#!/usr/bin/env bash
# Run on the dedicated Linux GNS3 appliance with its WAN and LAN already attached.
set -euo pipefail
src=${1:?Supply the directory containing the generated router files}
lan=${2:-lan0}
[[ $EUID == 0 ]] || { echo "Run on the dedicated router as root" >&2; exit 1; }
ip link show dev "$lan" >/dev/null
[[ $lan =~ ^[a-zA-Z0-9_.-]+$ ]]
for file in aws.conf aws.secrets vitalstream-charon.conf links.sh bird.conf; do test -s "$src/$file"; done
work=$(mktemp -d)
trap 'rm -f "$work/bird.conf"; rmdir "$work"' EXIT
sed "s/\"lan0\"/\"$lan\"/" "$src/bird.conf" > "$work/bird.conf"
bird -p -c "$work/bird.conf"
install -d -m 700 /etc/vitalstream
for file in aws.conf aws.secrets links.sh; do install -m 600 "$src/$file" "/etc/vitalstream/$file"; done
install -m 644 "$src/vitalstream-charon.conf" /etc/strongswan.d/vitalstream.conf
for file in conf secrets; do
    line="include /etc/vitalstream/aws.$file"
    touch "/etc/ipsec.$file"
    grep -Fxq "$line" "/etc/ipsec.$file" || echo "$line" >> "/etc/ipsec.$file"
done
chmod 600 /etc/ipsec.secrets
test -f /etc/bird/bird.conf.vitalstream-original || cp -p /etc/bird/bird.conf /etc/bird/bird.conf.vitalstream-original
install -m 644 "$work/bird.conf" /etc/bird/bird.conf
cat > /etc/systemd/system/vitalstream-links.service <<EOF
[Unit]
Description=VitalStream hospital LAN and AWS tunnel interfaces
Wants=network-online.target
After=network-online.target
Before=strongswan-starter.service bird.service
[Service]
Type=oneshot
ExecStart=/usr/sbin/ip link set $lan up
ExecStart=/usr/sbin/ip addr replace 10.10.1.1/24 dev $lan
ExecStart=/bin/bash /etc/vitalstream/links.sh
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable vitalstream-links strongswan-starter bird
systemctl restart vitalstream-links strongswan-starter bird
