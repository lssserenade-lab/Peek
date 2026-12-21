"""Sign the release metadata only after building both platform packages."""
from pathlib import Path
from base64 import b64encode
import hashlib
import json
import os
import re
import subprocess
from zipfile import ZipFile

tools = Path(__file__).resolve().parent
version = (tools / "version.txt").read_text().strip()
if not re.fullmatch(r"(0|[1-9][0-9]{0,4})(\.(0|[1-9][0-9]{0,4})){2}", version):
    raise SystemExit("Expected major.minor.patch")
folder = tools.parent / "发布" / version
key = Path(os.environ.get("PEEK_SIGNING_KEY", Path.home() / "Library/Application Support/PeekRelease/update-signing.pem"))
if not key.is_file() or key.stat().st_mode & 0o077:
    raise SystemExit("Missing private signing key or insecure permissions (expected 0600).")
public = subprocess.check_output(["openssl","pkey","-in",str(key),"-pubout","-outform","DER"])
if b64encode(public).decode() != (tools/"UpdatePublicKey.txt").read_text().strip():
    raise SystemExit("Signing key does not match Peek's update public key.")

def digest(platform, checksum):
    path = folder / f"Peek-{version}-{platform}"
    value = hashlib.sha256(path.read_bytes()).hexdigest()
    if (folder / checksum).read_text().strip() != f"{value}  {path.name}":
        raise SystemExit(f"Invalid checksum for {path.name}")
    return value

notes = (tools / "UpdateNotes.txt").read_text(encoding="utf8").strip()
if not notes or len(notes.encode()) > 600:
    raise SystemExit("Expected 1–600 UTF-8 bytes of plain text release notes.")
with ZipFile(folder / f"Peek-{version}-Windows-x64.zip") as archive:
    exe = hashlib.sha256(archive.read("Peek.exe")).hexdigest()
payload = json.dumps(dict(product="Peek-1",version=version,notes=notes,exe=exe,
    mac=digest("macOS.dmg","SHA256.txt"),
    windows=digest("Windows-x64.zip",f"Peek-{version}-Windows-x64.sha256")),
    ensure_ascii=False,separators=(",",":")).encode()
signature = subprocess.check_output(["openssl","dgst","-sha256","-sign",str(key)],input=payload)
target = folder / "Peek-Update.json"
target.write_text(json.dumps(dict(payload=b64encode(payload).decode(),signature=b64encode(signature).decode()))+"\n")
print(target)
