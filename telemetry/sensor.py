"""Publish synthetic readings to a local broker or an IoT Core mTLS endpoint."""
import argparse
import json
import threading
import time
import paho.mqtt.client as mqtt
from records import samples

parser = argparse.ArgumentParser()
parser.add_argument("--host", required=True)
parser.add_argument("--port", type=int, default=8883)
parser.add_argument("--ca")
parser.add_argument("--cert")
parser.add_argument("--key")
args = parser.parse_args()
client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id="sensor-01")
if args.cert or args.key or args.ca:
    if not all((args.ca, args.cert, args.key)):
        parser.error("Supply --ca, --cert and --key together.")
    client.tls_set(args.ca, args.cert, args.key)
elif args.host not in ("localhost", "127.0.0.1", "::1"):
    parser.error("Remote brokers require mTLS credentials.")

ready = threading.Event()


def connected(client, userdata, flags, reason_code, properties):
    if not reason_code.is_failure:
        ready.set()


client.on_connect = connected
client.connect(args.host, args.port)
client.loop_start()
try:
    if not ready.wait(15):
        raise RuntimeError("Broker did not accept the connection")
    for sample in samples():
        result = client.publish("hospital/lab/sensor-01/vitals", json.dumps(sample), qos=1)
        result.wait_for_publish(10)
        if not result.is_published():
            raise TimeoutError("Broker did not acknowledge the sample")
        time.sleep(1)
finally:
    client.disconnect()
    client.loop_stop()
