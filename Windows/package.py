"""Verify the self-contained x64 executable and package only distributable files."""
from hashlib import sha256
from pathlib import Path
from struct import unpack_from
from zipfile import ZipFile, ZIP_DEFLATED
import json
import zlib

here = Path(__file__).resolve().parent
root = here.parent
exe = root / ".build/peek-win-x64/Peek.exe"
assets = json.loads((here / "Peek/obj/project.assets.json").read_text(encoding="utf-8-sig"))
version = (root / "ReleaseTools/version.txt").read_text().strip()
release = root / "发布" / version
release.mkdir(parents=True,exist_ok=True)
archive = release / f"Peek-{version}-Windows-x64.zip"


def check_bundle(data):
    pe = unpack_from("<I", data, 60)[0]
    if (data[:2] != b"MZ" or data[pe:pe+4] != b"PE\0\0"
            or unpack_from("<H", data, pe+4)[0] != 0x8664
            or unpack_from("<H", data, pe+24+68)[0] != 2):
        raise ValueError("Expected Windows x64 GUI executable")
    # .NET single-file bundle v6: offset immediately before the apphost marker.
    marker = bytes.fromhex("8b1202b96a612038727b930214d7a03213f5b9e6efae3318ee3b2dce24b36aae")
    start = unpack_from("<Q", data, data.index(marker)-8)[0]
    version, _, count = unpack_from("<III", data, start)
    if version != 6:
        raise ValueError("Review bundle manifest version before packaging")
    pos = start + 12

    def read_string():
        nonlocal pos
        size = shift = 0
        while True:
            byte = data[pos]
            pos += 1
            size |= (byte & 127) << shift
            if byte < 128:
                break
            shift += 7
        pos += size
        return data[pos-size:pos].decode()

    read_string()
    pos += 40
    entries = set()
    for _ in range(count):
        offset, size, compressed, kind = unpack_from("<QQQB", data, pos)
        pos += 25
        name = read_string()
        entries.add(name)
        payload = data[offset:offset+(compressed or size)]
        if compressed:
            payload = zlib.decompress(payload, -15)
        if len(payload) != size or (kind == 1 and payload[:2] != b"MZ"):
            raise ValueError(f"Corrupt entry: {name}")
        if name == "Peek.dll":
            for resource in ("theme.baml", "icon.png"):
                if resource.encode("utf-16-le") not in payload:
                    raise ValueError(f"Missing resource: {resource}")
    required = {"Peek.dll", "Peek.Core.dll", "Peek.runtimeconfig.json", "PresentationFramework.dll",
                "wpfgfx_cor3.dll", "System.Windows.Forms.dll", "System.Private.CoreLib.dll",
                "System.Text.Encoding.CodePages.dll"}
    if required - entries:
        raise ValueError(f"Missing components: {required - entries}")
    print(f"Verified x64 GUI and {count} bundle entries")


def notice(package, name):
    packs = (item for framework in assets["project"]["frameworks"].values()
             for item in framework.get("downloadDependencies", []))
    version = next(p["version"] for p in packs if p["name"].lower() == package)
    key = package + "/" + version.lstrip("[").split(",")[0]
    for directory in assets["packageFolders"]:
        path = Path(directory) / key.lower() / name
        if path.is_file():
            return path
    raise FileNotFoundError(name)


check_bundle(exe.read_bytes())
runtime = "microsoft.netcore.app.runtime.win-x64"
desktop = "microsoft.windowsdesktop.app.runtime.win-x64"
files = {
    "Peek.exe": exe, "安装与使用.txt": here / "安装与使用.txt",
    "Notices/DotNet.txt": notice(runtime, "LICENSE.TXT"),
    "Notices/ThirdParty.txt": notice(runtime, "THIRD-PARTY-NOTICES.TXT"),
    "Notices/WindowsDesktop.txt": notice(desktop, "LICENSE")
}
with ZipFile(archive, "w", ZIP_DEFLATED) as out:
    for name, file in files.items():
        out.write(file, name)
with ZipFile(archive) as check:
    if set(check.namelist()) != files.keys() or check.testzip() is not None:
        raise ValueError("ZIP verification failed")
digest = sha256(archive.read_bytes()).hexdigest()
archive.with_suffix(".sha256").write_text(f"{digest}  {archive.name}\n", encoding="ascii")
print(digest, archive.name)
