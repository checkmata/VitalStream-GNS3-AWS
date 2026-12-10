import json
from pathlib import Path
from flask import Flask, jsonify, request
from model import score

app = Flask(__name__)
model = json.loads(Path("/opt/ml/model/model.json").read_text())


@app.get("/ping")
def health():
    return "", 200


@app.post("/invocations")
def invoke():
    try:
        return jsonify(score(model, request.get_json()["bpm"]))
    except (KeyError, TypeError, ValueError):
        return jsonify(error="Invalid measurement"), 400
