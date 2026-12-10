#!/usr/bin/env bash
set -euo pipefail

bird_bin=${BIRD_BIN:-bird}
birdc_bin=${BIRDC_BIN:-birdc}
evidence=${1:-evidence/bgp-local}

if (( EUID != 0 )); then
    echo "Run as root on Linux or WSL to create isolated network namespaces." >&2
    exit 1
fi

for binary in ip ping "$bird_bin" "$birdc_bin"; do
    command -v "$binary" >/dev/null || { echo "Missing command: $binary" >&2; exit 1; }
done

mkdir -p "$evidence"
runtime=$(mktemp -d)
hospital="vs-h-$$"
cloud="vs-c-$$"
pids=()
cleanup() {
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
    for pid in "${pids[@]}"; do wait "$pid" 2>/dev/null || true; done
    ip netns delete "$hospital" 2>/dev/null || true
    ip netns delete "$cloud" 2>/dev/null || true
    rm -f "$runtime"/{hospital,cloud}.{conf,ctl,pid}
    rm -f "$runtime"/{hospital,cloud}.{swanctl,strongswan,vici} "$runtime/key" "$runtime/broker.conf"
    rmdir "$runtime"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ip netns add "$hospital"
ip netns add "$cloud"
for side in "$hospital" "$cloud"; do
    ip -n "$side" link set lo up
    ip -n "$side" link add lan type dummy
    ip -n "$side" link set lan up
done
ip -n "$hospital" address add 10.10.1.10/24 dev lan
ip -n "$cloud" address add 10.20.1.10/24 dev lan

link() {
    local name=$1 left=$2 right=$3
    ip -n "$hospital" link add "$name" type veth peer name "$name" netns "$cloud"
    ip -n "$hospital" address add "$left/30" dev "$name"
    ip -n "$cloud" address add "$right/30" dev "$name"
    ip -n "$hospital" link set "$name" up
    ip -n "$cloud" link set "$name" up
}
if [[ ${VITALSTREAM_IKE:-0} == 1 ]]; then
    source "$(dirname "$0")/ike-links.sh"
else
    link primary 172.30.1.1 172.30.1.2
    link backup 172.30.2.1 172.30.2.2
fi

write_config() {
    local side=$1 asn=$2 peer_asn=$3 local_prefix=$4 remote_prefix=$5 router_id=$6 peer_primary=$7 peer_backup=$8
    cat > "$runtime/$side.conf" <<EOF
router id $router_id;
protocol device {}
protocol direct {
    interface "lan";
    ipv4;
}
protocol kernel {
    ipv4 {
        import none;
        export where source = RTS_BGP;
    };
}
protocol bgp primary {
    hold time 9;
    keepalive time 3;
    local as $asn;
    neighbor $peer_primary as $peer_asn;
    check link on;
    connect retry time 5;
    error wait time 1, 5;
    ipv4 {
        preference 200;
        import where net = $remote_prefix;
        export where net = $local_prefix;
    };
}
protocol bgp backup {
    hold time 9;
    keepalive time 3;
    local as $asn;
    neighbor $peer_backup as $peer_asn;
    check link on;
    connect retry time 5;
    error wait time 1, 5;
    ipv4 {
        preference 100;
        import where net = $remote_prefix;
        export where net = $local_prefix;
    };
}
EOF
}
write_config hospital 65010 64512 10.10.1.0/24 10.20.1.0/24 10.10.1.10 172.30.1.2 172.30.2.2
write_config cloud 64512 65010 10.20.1.0/24 10.10.1.0/24 10.20.1.10 172.30.1.1 172.30.2.1

start_router() {
    local namespace=$1 side=$2
    ip netns exec "$namespace" "$bird_bin" -f -c "$runtime/$side.conf" \
        -s "$runtime/$side.ctl" -P "$runtime/$side.pid" >"$evidence/$side.log" 2>&1 &
    pids+=("$!")
}
start_router "$hospital" hospital
start_router "$cloud" cloud

verify_path() {
    local expected=$1
    for ((attempt = 0; attempt < 60; attempt++)); do
        if ip -n "$hospital" route get 10.20.1.10 from 10.10.1.10 2>/dev/null | grep -q "dev $expected " &&
           ip -n "$cloud" route get 10.10.1.10 from 10.20.1.10 2>/dev/null | grep -q "dev $expected "; then
            ip -n "$hospital" route get 10.20.1.10 from 10.10.1.10
            ip -n "$cloud" route get 10.10.1.10 from 10.20.1.10
            ip netns exec "$hospital" ping -I 10.10.1.10 -c 2 -W 2 10.20.1.10
            return
        fi
        sleep 1
    done
    echo "Expected $expected routes were not installed on both routers." >&2
    return 1
}

record_sessions() {
    local side=$1
    "$birdc_bin" -s "$runtime/$side.ctl" show protocols
}

verify_path primary | tee "$evidence/01-primary.txt"
for ((attempt = 0; attempt < 60; attempt++)); do
    if record_sessions hospital | grep -Eq '^backup[[:space:]].*Established' &&
       record_sessions cloud | grep -Eq '^backup[[:space:]].*Established'; then
        break
    fi
    sleep 1
done
record_sessions hospital | tee "$evidence/02-hospital-sessions.txt"
record_sessions cloud | tee "$evidence/03-cloud-sessions.txt"
grep -Eq '^backup[[:space:]].*Established' "$evidence/02-hospital-sessions.txt"
grep -Eq '^backup[[:space:]].*Established' "$evidence/03-cloud-sessions.txt"

ip netns exec "$hospital" ping -D -O -i 0.2 -I 10.10.1.10 10.20.1.10 >"$evidence/04-continuous-ping.txt" 2>&1 &
pids+=("$!")
sleep 1
printf 'Primary link disabled at %s\n' "$(date +%s.%N)" | tee "$evidence/05-link-events.txt"
ip -n "$hospital" link set primary down
verify_path backup | tee "$evidence/06-backup.txt"
if [[ ${VITALSTREAM_MQTT:-0} == 1 ]]; then
    source "$(dirname "$0")/mqtt-backup.sh"
fi
if [[ ${VITALSTREAM_IKE:-0} == 1 ]]; then
    swanctl --list-sas --uri "unix://$runtime/hospital.vici" > "$evidence/06-ike-counters.txt"
    awk '/^[[:space:]]+(in|out)[[:space:]]/ && $5+0 > 0 {used++} END {exit (used != 4)}' "$evidence/06-ike-counters.txt"
fi

printf 'Primary link restored at %s\n' "$(date +%s.%N)" | tee -a "$evidence/05-link-events.txt"
ip -n "$hospital" link set primary up
verify_path primary | tee "$evidence/07-restored.txt"

echo "Failover and recovery verified. Evidence: $evidence"
