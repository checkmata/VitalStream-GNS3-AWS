#!/usr/bin/env bash
# Verify bidirectional ESP tunnel mode on an isolated Linux link.
set -euo pipefail
h=vs-esp-h-$$
c=vs-esp-c-$$
ip netns add "$h"
trap 'ip netns del "$h"; ip netns del "$c" 2>/dev/null || true' EXIT
ip netns add "$c"
ip -n "$h" link add wan type veth peer name wan netns "$c"
configure() {
    local ns=$1 outer=$2 inner=$3
    ip -n "$ns" link set lo up
    ip -n "$ns" addr add "$inner/32" dev lo
    ip -n "$ns" addr add "$outer/30" dev wan
    ip -n "$ns" link set wan up
}
configure "$h" 172.30.8.1 10.10.1.10
configure "$c" 172.30.8.2 10.20.1.10
direction() {
    local sender=$1 receiver=$2 src=$3 dst=$4 inside=$5 target=$6 spi=$7
    local key
    key=$(openssl rand -hex 20)
    for ns in "$sender" "$receiver"; do
        ip -n "$ns" xfrm state add src "$src" dst "$dst" proto esp spi "$spi" mode tunnel aead 'rfc4106(gcm(aes))' "0x$key" 128
    done
    ip -n "$sender" xfrm policy add dir out src "$inside/32" dst "$target/32" tmpl src "$src" dst "$dst" proto esp mode tunnel
    ip -n "$receiver" xfrm policy add dir in src "$inside/32" dst "$target/32" tmpl src "$src" dst "$dst" proto esp mode tunnel
    ip -n "$sender" route add "$target/32" via "$dst" src "$inside"
}
direction "$h" "$c" 172.30.8.1 172.30.8.2 10.10.1.10 10.20.1.10 0x101
direction "$c" "$h" 172.30.8.2 172.30.8.1 10.20.1.10 10.10.1.10 0x102
ip netns exec "$h" ping -c 3 -W 2 -I 10.10.1.10 10.20.1.10
# Both inbound and outbound ESP states must have processed packets.
for ns in "$h" "$c"; do
    ip -n "$ns" -s xfrm state list nokeys | awk '/bytes\), [0-9]+\(packets\)/ && $2+0 > 0 {seen++} END {exit (seen != 2)}'
done
echo 'Validated both ESP directions.'
