"""Build and inspect a Windows x64 candidate from an explicit allowlist."""
import argparse
import hashlib
import os
import struct
import subprocess
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist"
APP = "BloodNiconeon.exe"
NAME = "Niconeon-Blood-win-x64.zip"
FILES = (
    "README.md", "NOTICES.md", "Measure.ps1", "notices/LICENSE",
    "notices/THIRD-PARTY-NOTICES.md", "notices/UNICODE-LICENSE.txt",
    "notices/MyGo-LICENSE",
    "docs/BUILD.md", "docs/NUCBOX.md", "docs/PARITY.md", "docs/UI.md",
    "docs/ISSUES.md", "docs/VERIFICATION.md",
    "docs/screenshots/bad-sidecar.png",
    "docs/screenshots/columns.png",
    "docs/screenshots/comments.png",
    "docs/screenshots/contrast.png",
    "docs/screenshots/drawer.png",
    "docs/screenshots/failed.png",
    "docs/screenshots/filters.png",
    "docs/screenshots/full.png",
    "docs/screenshots/idle.png",
    "docs/screenshots/list.png",
    "docs/screenshots/loading.png",
    "docs/screenshots/menu.png",
    "docs/screenshots/narrow.png",
    "docs/screenshots/offline.png",
    "docs/screenshots/permanent.png",
    "docs/screenshots/player-dark.png",
    "docs/screenshots/player-light.png",
    "docs/screenshots/recycle.png",
    "docs/screenshots/settings.png",
    "docs/screenshots/thumbnail.png",
    "docs/screenshots/tooltip.png",
)


def check_pe(blob):
    assert blob.startswith(b"MZ") and len(blob) >= 1024
    pe = struct.unpack_from("<I", blob, 0x3C)[0]
    assert blob[pe:pe+4] == b"PE\0\0"
    assert struct.unpack_from("<H", blob, pe+4)[0] == 0x8664, "Expected AMD64"
    assert struct.unpack_from("<H", blob, pe+24)[0] == 0x20B, "Expected PE32+"
    assert struct.unpack_from("<H", blob, pe+24+68)[0] == 2, "Expected GUI"
    for name in (b"mfplat.dll", b"mfreadwrite.dll", b"d3d11.dll", b"d2d1.dll",
                 b"dwrite.dll", b"xaudio2_9.dll", b"winhttp.dll", b"bcrypt.dll"):
        assert name in blob.lower(), name


def package(exe):
    files = {name: (ROOT / name).read_bytes() for name in FILES}
    files[APP] = exe.read_bytes()
    check_pe(files[APP])
    files["sync.mp4"] = (ROOT / "testdata/sync.mp4").read_bytes()
    assert hashlib.sha256(files["sync.mp4"]).hexdigest() == "dc59e4145d7a69f5a7137904264b3e83e3eb6ab266948c7cb090b6ed7ae65d21"
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True, cwd=ROOT).strip()
    if len(commit) != 40 or commit.encode("ascii") not in files[APP]:
        raise ValueError("Build the executable again from this exact commit")
    files["COMMIT.txt"] = (commit + "\n").encode("ascii")
    files["SHA256SUMS.txt"] = "".join(f"{hashlib.sha256(files[name]).hexdigest()}  {name}\n"
                                       for name in sorted(files)).encode("ascii")
    OUT.mkdir(exist_ok=True)
    archive = OUT / NAME
    with ZipFile(archive, "w", compression=ZIP_DEFLATED, compresslevel=9) as z:
        for key, data in sorted(files.items()):
            info = ZipInfo(key)
            info.compress_type = ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            z.writestr(info, data)
    with ZipFile(archive) as z:
        assert z.testzip() is None and sorted(z.namelist()) == sorted(files)
        assert all(z.read(name) == files[name] for name in files)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    (OUT / "SHA256SUMS.txt").write_bytes(f"{digest}  {NAME}\n".encode("ascii"))
    if os.getenv("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
            print(f"sha256={digest}", file=out)
    print(f"{digest}  {NAME}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path)
    package(parser.parse_args().exe)
