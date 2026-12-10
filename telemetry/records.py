import re
from datetime import datetime, timedelta, timezone


def validate(event):
    for field in ("ward", "device_id"):
        if not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", event[field]):
            raise ValueError(f"Invalid {field}")
    stamp = datetime.fromisoformat(event["timestamp"])
    if stamp.utcoffset() != timedelta(0):
        raise ValueError("timestamp must have a UTC offset")
    return event


def samples(count=12):
    start = datetime.now(timezone.utc)
    for i in range(count):
        yield {"device_id": "sensor-01", "ward": "lab",
               "timestamp": (start + timedelta(seconds=i)).isoformat(),
               "bpm": 118 if i == count // 2 else 70 + i % 6}


if __name__ == "__main__":
    import json
    for record in samples():
        print(json.dumps(record))
