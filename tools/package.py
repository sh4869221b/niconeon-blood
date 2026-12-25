"""Build and inspect a Windows x64 candidate from an explicit allowlist."""
import argparse
import hashlib
import os
import posixpath
import re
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
    "docs/BUILD.md", "docs/BLOOD.md", "docs/NUCBOX.md", "docs/PARITY.md", "docs/UI.md",
    "docs/ISSUES.md", "docs/VERIFICATION.md",
    "docs/screenshots/accessibility.png",
    "docs/screenshots/bad-sidecar.png",
    "docs/screenshots/burst-all.png",
    "docs/screenshots/burst-clear.png",
    "docs/screenshots/columns.png",
    "docs/screenshots/comment-link.png",
    "docs/screenshots/comments.png",
    "docs/screenshots/contrast.png",
    "docs/screenshots/contrast-inactive.png",
    "docs/screenshots/contrast-settings.png",
    "docs/screenshots/drawer.png",
    "docs/screenshots/failed.png",
    "docs/screenshots/filters.png",
    "docs/screenshots/folder-review.png",
    "docs/screenshots/full.png",
    "docs/screenshots/idle.png",
    "docs/screenshots/list.png",
    "docs/screenshots/loading.png",
    "docs/screenshots/menu.png",
    "docs/screenshots/mixed-review.png",
    "docs/screenshots/movie-filter.png",
    "docs/screenshots/narrow.png",
    "docs/screenshots/offline.png",
    "docs/screenshots/permanent.png",
    "docs/screenshots/player-dark.png",
    "docs/screenshots/player-light.png",
    "docs/screenshots/rate-editor.png",
    "docs/screenshots/readability.png",
    "docs/screenshots/readable-list.png",
    "docs/screenshots/recycle.png",
    "docs/screenshots/row-context.png",
    "docs/screenshots/settings.png",
    "docs/screenshots/tab-hint.png",
    "docs/screenshots/thumbnail.png",
    "docs/screenshots/tooltip.png",
    "docs/screenshots/windows-100.png",
    "docs/screenshots/windows-150.png",
)


def check_resources(blob):
    """Require byte-for-byte original icon payloads at every display size."""
    icon = (ROOT / "resources/niconeon.ico").read_bytes()
    if hashlib.sha256(icon).hexdigest() != "02ca1472f766b1f7030c51e3e6710ad1f0b58c621ad797aa8ae98c0d4ae23dbc":
        raise ValueError("Unexpected icon source")
    for i, pixels in enumerate((16, 24, 32, 48, 64, 128, 256)):
        width, height, size, offset = struct.unpack_from("<BB6xII", icon, 6 + 16*i)
        if ((width or 256) != pixels or width != height or offset+size > len(icon) or
                icon[offset:offset+size] not in blob):
            raise ValueError(f"Missing icon resource at {pixels} px")
    if b"PerMonitorV2" not in blob or b'level="asInvoker"' not in blob:
        raise ValueError("Missing Windows application manifest")


def check_pe(blob):
    check_resources(blob)
    assert blob.startswith(b"MZ") and len(blob) >= 1024
    pe = struct.unpack_from("<I", blob, 0x3C)[0]
    assert blob[pe:pe+4] == b"PE\0\0"
    assert struct.unpack_from("<H", blob, pe+4)[0] == 0x8664, "Expected AMD64"
    assert struct.unpack_from("<H", blob, pe+24)[0] == 0x20B, "Expected PE32+"
    assert struct.unpack_from("<H", blob, pe+24+68)[0] == 2, "Expected GUI"
    assert b"BloodNiconeon.pdb" not in blob, "Build-path-specific debug reference in candidate"
    for name in (b"mfplat.dll", b"mfreadwrite.dll", b"d3d11.dll", b"d2d1.dll",
                 b"dwrite.dll", b"xaudio2_9.dll", b"winhttp.dll", b"bcrypt.dll"):
        assert name in blob.lower(), name


def check_documents(files):
    """Reject stale relative links and UI screenshots left out of the portable kit."""
    referenced = set()
    for name, data in files.items():
        if not name.endswith(".md"):
            continue
        for link in re.findall(r"\]\(([^)]+)\)", data.decode("utf-8")):
            link = link.partition("#")[0]
            if not link or ":" in link:
                continue
            path = posixpath.normpath(posixpath.join(posixpath.dirname(name), link))
            if path not in files:
                raise ValueError(f"Unpackaged link in {name}: {link}")
            referenced.add(path)
    for name, data in files.items():
        if name.startswith("docs/screenshots/"):
            if name not in referenced or not data.startswith(b"\x89PNG\r\n\x1a\n"):
                raise ValueError(f"Unused or invalid screenshot: {name}")


def documents():
    files = {name: (ROOT / name).read_bytes() for name in FILES}
    check_documents(files)
    return files


def package(exe):
    files = documents()
    files[APP] = exe.read_bytes()
    check_pe(files[APP])
    files["sync.mp4"] = (ROOT / "testdata/sync.mp4").read_bytes()
    assert hashlib.sha256(files["sync.mp4"]).hexdigest() == "dc59e4145d7a69f5a7137904264b3e83e3eb6ab266948c7cb090b6ed7ae65d21"
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True, cwd=ROOT).strip()
    if (len(commit) != 40 or commit.encode("ascii") not in files[APP] or
            ("+" + commit).encode("utf-16-le") not in files[APP]):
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
    parser.add_argument("exe", type=Path, nargs="?")
    parser.add_argument("--check-docs", action="store_true", help="Check the portable documentation before compiling")
    args = parser.parse_args()
    if args.check_docs:
        if args.exe is not None:
            parser.error("Do not pass an executable with --check-docs")
        files = documents()
        print(f"Checked all local links and {sum(f.endswith('.png') for f in files)} screenshots")
    elif args.exe is None:
        parser.error("Pass a built executable or --check-docs")
    else:
        package(args.exe)
