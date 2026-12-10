"""Run a loopback MQTT broker and a synthetic publisher and consumer."""
import argparse
import asyncio
import json
import sqlite3

from amqtt.broker import Broker
from amqtt.client import MQTTClient
from model import train
from records import samples, validate
from store import initialize, save


async def run(database, port):
    broker = Broker({"listeners": {"default": {"type": "tcp", "bind": f"127.0.0.1:{port}"}},
                     "plugins": {"amqtt.plugins.authentication.AnonymousAuthPlugin": {"allow_anonymous": True}}})
    await broker.start()
    consumer, sensor = MQTTClient(), MQTTClient()
    try:
        url = f"mqtt://127.0.0.1:{port}/"
        await consumer.connect(url)
        await consumer.subscribe([("hospital/+/+/vitals", 1)])
        await sensor.connect(url)
        model = train()
        alerts = []
        with sqlite3.connect(database) as db:
            initialize(db)
            for event in samples():
                topic = f"hospital/{event['ward']}/{event['device_id']}/vitals"
                await sensor.publish(topic, json.dumps(event).encode(), qos=1)
                message = await asyncio.wait_for(consumer.deliver_message(), 10)
                raw = message.data.decode()
                received = validate(json.loads(raw))
                if message.topic != topic or received != event:
                    raise ValueError("Unexpected MQTT message")
                if save(db, model, raw):
                    alerts.append(received)
                    print("ALERT", received["device_id"], received["timestamp"], received["bpm"])
        if len(alerts) != 1 or alerts[0]["bpm"] != 118:
            raise RuntimeError("Unexpected alerts for the reference scenario")
        print("Verified 12 MQTT readings and one injected anomaly.")
    finally:
        await sensor.disconnect()
        await consumer.disconnect()
        await broker.shutdown()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--database", default="vitalstream.sqlite")
    parser.add_argument("--port", type=int, default=18883)
    args = parser.parse_args()
    asyncio.run(run(args.database, args.port))
