"""Stateless SageMaker JSON API. Browser credentials are never used."""
import json
from pathlib import Path

from werkzeug.exceptions import BadRequest, UnsupportedMediaType
from werkzeug.wrappers import Request, Response

from model import score

model = json.loads(Path("/opt/ml/model/model.json").read_text())


@Request.application
def app(request):
    if request.path == "/ping" and request.method in ("GET", "HEAD"):
        return Response(status=200)
    if request.path not in ("/ping", "/invocations"):
        return Response(status=404)
    if request.path != "/invocations" or request.method != "POST":
        return Response(status=405)
    if request.headers.get("Origin") or request.headers.get("Cookie"):
        return Response(status=403)
    try:
        result = score(model, request.get_json()["bpm"])
    except UnsupportedMediaType:
        return Response(status=415)
    except (BadRequest, KeyError, TypeError, ValueError):
        return Response('{"error":"Invalid measurement"}', status=400, mimetype="application/json")
    return Response(json.dumps(result), mimetype="application/json")
