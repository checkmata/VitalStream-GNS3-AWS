#!/usr/bin/env bash
# Sourced after both routers select the backup path.
telemetry=$(cd "$(dirname "$0")/../telemetry" && pwd)
topic=hospital/lab/sensor-01/vitals
cat > "$runtime/broker.conf" <<EOF
listener 1883 10.20.1.10
allow_anonymous true
persistence false
EOF
ip netns exec "$cloud" stdbuf -oL -eL mosquitto -c "$runtime/broker.conf" -v >"$evidence/broker.log" 2>&1 &
pids+=("$!")
for ((i=0; i<50; i++)); do
    ip netns exec "$cloud" ss -lnt | grep -q '10.20.1.10:1883' && break
    sleep 0.1
done
ip netns exec "$cloud" mosquitto_sub -h 10.20.1.10 -i lab-consumer -q 1 -t "$topic" -C 12 -W 30 > "$evidence/readings.jsonl" &
subscriber=$!
pids+=("$subscriber")
for ((i=0; i<100; i++)); do
    grep -q 'Sending SUBACK to lab-consumer' "$evidence/broker.log" && break
    sleep 0.1
done
grep -q 'Sending SUBACK to lab-consumer' "$evidence/broker.log"
python3 "$telemetry/records.py" | ip netns exec "$hospital" mosquitto_pub -A 10.10.1.10 -h 10.20.1.10 -i sensor-01 -t "$topic" -q 1 -l
wait "$subscriber"
[[ $(wc -l < "$evidence/readings.jsonl") == 12 ]]
python3 "$telemetry/store.py" "$evidence/readings.sqlite" < "$evidence/readings.jsonl" > "$evidence/alerts.jsonl"
python3 -c 'import json,sys; alerts=[json.loads(line) for line in open(sys.argv[1])]; assert len(alerts)==1 and alerts[0]["bpm"]==118' "$evidence/alerts.jsonl"
echo "Verified twelve MQTT messages and one alert on the backup path."
