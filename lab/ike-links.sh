#!/usr/bin/env bash
# Sourced by bgp-failover.sh after creating the isolated namespaces.
openssl rand -hex 32 > "$runtime/key"
chmod 600 "$runtime/key"
router_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [[ ${VITALSTREAM_GNS3:-0} == 1 ]]; then
    for ns in "$hospital" "$cloud"; do
        for index in 1 2; do ip netns exec "$ns" ip tuntap add "wan$index" mode tap; done
    done
    printf '%s %s\n' "$hospital" "$cloud" > "$evidence/namespaces.tmp"
    mv "$evidence/namespaces.tmp" "$evidence/namespaces"
    for ((i=0; i<90; i++)); do
        [[ -f "$evidence/ready" ]] && break
        sleep 1
    done
    [[ -f "$evidence/ready" ]]
else
    for index in 1 2; do
        ip -n "$hospital" link add "wan$index" type veth peer name "wan$index" netns "$cloud"
    done
fi
for side in hospital cloud; do
    if [[ $side == hospital ]]; then ns=$hospital; else ns=$cloud; fi
    ip netns exec "$ns" bash "$router_dir/router-ipsec.sh" "$side" "$runtime"
    cat >"$runtime/$side.strongswan" <<EOF
charon {
  load = aes sha1 sha2 random nonce gmp hmac kdf kernel-netlink socket-default vici
  threads = 16
  install_routes = no
  plugins {
    vici {
      socket = unix://$runtime/$side.vici
    }
  }
}
EOF
    # A private /run gives each charon process its own PID file and control sockets.
    ip netns exec "$ns" unshare --mount --propagation private sh -c '
        mount -t tmpfs tmpfs /run
        export STRONGSWAN_CONF="$1"
        exec /usr/lib/ipsec/charon
    ' sh "$runtime/$side.strongswan" >"$evidence/$side-ike.log" 2>&1 &
    pids+=("$!")
    for ((i=0; i<100; i++)); do
        [[ -S "$runtime/$side.vici" ]] && break
        sleep 0.1
    done
    timeout 20 swanctl --load-creds --file "$runtime/$side.swanctl" --uri "unix://$runtime/$side.vici"
    timeout 20 swanctl --load-conns --file "$runtime/$side.swanctl" --uri "unix://$runtime/$side.vici"
done
for index in 1 2; do
    swanctl --initiate --child "path$index" --timeout 20 --uri "unix://$runtime/hospital.vici"
done
swanctl --list-sas --uri "unix://$runtime/hospital.vici" > "$evidence/00-ike-sessions.txt"
for side in hospital cloud; do
    if [[ $side == hospital ]]; then ns=$hospital; local_id=1; peer=2; else ns=$cloud; local_id=2; peer=1; fi
    for index in 1 2; do
        if ((index == 1)); then overlay=primary; else overlay=backup; fi
        ip netns exec "$ns" python3 "$router_dir/tap_udp.py" "$overlay" "172.29.$index.$local_id" "172.29.$index.$peer" &
        pids+=("$!")
    done
done
