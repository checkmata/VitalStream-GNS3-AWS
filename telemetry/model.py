"""A one-feature model trained exclusively on synthetic lab measurements."""
import math
import random
from statistics import mean, pstdev


def train():
    rng = random.Random(42)
    normal = [rng.gauss(72, 4) for _ in range(2000)]
    return {"mean": mean(normal), "scale": pstdev(normal), "threshold": 4.0}


def score(model, value):
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError("bpm must be a finite number")
    distance = abs(value - model["mean"]) / model["scale"]
    return {"score": round(distance, 4), "anomaly": distance >= model["threshold"]}
