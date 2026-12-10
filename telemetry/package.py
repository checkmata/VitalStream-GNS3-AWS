"""Build artifacts for Terraform using the Python standard library."""
import io
import json
import tarfile
import zipfile
from pathlib import Path
from model import train

root = Path(__file__).resolve().parent
out = root.parent / "infra" / "telemetry" / "build"
out.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(out / "consumer.zip", "w", zipfile.ZIP_DEFLATED) as archive:
    for name in ("consume.py", "records.py"):
        archive.write(root / name, name)
payload = json.dumps(train()).encode()
with tarfile.open(out / "model.tar.gz", "w:gz") as archive:
    entry = tarfile.TarInfo("model.json")
    entry.size = len(payload)
    archive.addfile(entry, io.BytesIO(payload))
