import json
import sqlite3
import sys
from pathlib import Path
from model import score, train
from records import validate


def open_database(filename):
    if filename == ":memory:":
        return sqlite3.connect(":memory:")
    if filename.lower().startswith("file:"):
        raise ValueError("Supply a local database filename")
    return sqlite3.connect(str(Path(filename).resolve()), uri=False)


def initialize(db):
    db.execute("CREATE TABLE IF NOT EXISTS readings (device TEXT, timestamp TEXT, raw TEXT, score REAL, anomaly INTEGER, PRIMARY KEY(device, timestamp))")


def save(db, model, raw):
    event = validate(json.loads(raw))
    result = score(model, event["bpm"])
    inserted = db.execute(
        "INSERT INTO readings VALUES (?, ?, ?, ?, ?) ON CONFLICT(device,timestamp) DO NOTHING",
        (event["device_id"], event["timestamp"], raw, result["score"], result["anomaly"]),
    )
    if inserted.rowcount and result["anomaly"]:
        return event
    return None


if __name__ == "__main__":
    model = train()
    with open_database(sys.argv[1]) as db:
        initialize(db)
        for raw in sys.stdin:
            alert = save(db, model, raw)
            if alert:
                print(json.dumps(alert))
