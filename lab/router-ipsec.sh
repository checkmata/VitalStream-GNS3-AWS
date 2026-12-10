#!/usr/bin/env bash
# Configure the two tunnel interfaces and generate swanctl configuration.
set -euo pipefail
side=$1
runtime=$2
if [[ $side == hospital ]]; then local_id=1; peer=2; else local_id=2; peer=1; fi
key=$(cat "$runtime/key")
umask 077
config="$runtime/$side.swanctl"
printf 'connections {\n' >"$config"
for index in 1 2; do
    if ((index == 1)); then overlay=primary; else overlay=backup; fi
    wan="wan$index"
    ip addr add "172.29.$index.$local_id/30" dev "$wan"
    ip link set "$wan" up
    ip tuntap add "$overlay" mode tap
    ip address add "172.30.$index.$local_id/30" dev "$overlay"
    ip link set "$overlay" mtu 1400 up
    cat >>"$config" <<EOF
  tunnel$index {
    version = 2
    local_addrs = 172.29.$index.$local_id
    remote_addrs = 172.29.$index.$peer
    proposals = aes256-sha256-modp2048
    local {
      id = $side.vitalstream
      auth = psk
    }
    remote {
      id = $([ "$side" = hospital ] && echo cloud || echo hospital).vitalstream
      auth = psk
    }
    children {
      path$index {
        mode = transport
        local_ts = 172.29.$index.$local_id/32[udp/5555]
        remote_ts = 172.29.$index.$peer/32[udp/5555]
        esp_proposals = aes256gcm16
      }
    }
  }
EOF
done
printf '}\nsecrets {\n  ike-lab {\n    secret = "%s"\n  }\n}\n' "$key" >>"$config"
