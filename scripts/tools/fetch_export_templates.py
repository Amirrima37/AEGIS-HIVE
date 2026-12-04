#!/usr/bin/env python3
"""
scripts/tools/fetch_export_templates.py

Fast selective downloader for official Godot 4.7.2 export templates.
Uses HTTP Range requests to read the remote .tpz (ZIP) Central Directory and
extract only the requested platform templates (e.g. windows, linux) instead of
downloading the entire 1.28 GB multi-platform archive.
"""

import argparse
import io
import os
import platform
import sys
import urllib.request
import zipfile

GODOT_VERSION = "4.7.2"
GODOT_CHANNEL = "stable"
TEMPLATES_URL = (
    f"https://github.com/godotengine/godot-builds/releases/download/"
    f"{GODOT_VERSION}-{GODOT_CHANNEL}/"
    f"Godot_v{GODOT_VERSION}-{GODOT_CHANNEL}_export_templates.tpz"
)

PLATFORM_FILES = {
    "windows": [
        "templates/windows_release_x86_64.exe",
        "templates/windows_debug_x86_64.exe",
        "templates/version.txt",
    ],
    "linux": [
        "templates/linux_release.x86_64",
        "templates/linux_debug.x86_64",
        "templates/version.txt",
    ],
}


class HttpRangeFile(io.RawIOBase):
    """Seekable read-only file-like object backed by HTTP Range requests."""

    def __init__(self, url: str):
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "AegisHive-Setup/1.0"})
        with urllib.request.urlopen(req, timeout=30) as resp:
            self.url = resp.geturl()  # resolved final redirect URL
            self.size = int(resp.headers.get("Content-Length", "0"))
            accept_ranges = resp.headers.get("Accept-Ranges", "")
            if self.size <= 0 or "bytes" not in accept_ranges.lower():
                raise RuntimeError("Server does not advertise byte-range support")
        self.pos = 0

    def readable(self) -> bool:
        return True

    def seekable(self) -> bool:
        return True

    def tell(self) -> int:
        return self.pos

    def seek(self, offset: int, whence: int = io.SEEK_SET) -> int:
        if whence == io.SEEK_SET:
            self.pos = offset
        elif whence == io.SEEK_CUR:
            self.pos += offset
        elif whence == io.SEEK_END:
            self.pos = self.size + offset
        else:
            raise ValueError(f"Unsupported whence: {whence}")
        self.pos = max(0, min(self.pos, self.size))
        return self.pos

    def read(self, size: int = -1) -> bytes:
        if self.pos >= self.size:
            return b""
        if size is None or size < 0:
            end = self.size - 1
        else:
            end = min(self.pos + size - 1, self.size - 1)
        if end < self.pos:
            return b""

        req = urllib.request.Request(
            self.url,
            headers={
                "Range": f"bytes={self.pos}-{end}",
                "User-Agent": "AegisHive-Setup/1.0",
            },
        )
        with urllib.request.urlopen(req, timeout=120) as resp:
            data = resp.read()
        self.pos += len(data)
        return data


def get_templates_dir() -> str:
    folder = f"{GODOT_VERSION}.{GODOT_CHANNEL}"
    if platform.system() == "Windows":
        appdata = os.environ.get("APPDATA", os.path.expanduser("~"))
        return os.path.join(appdata, "Godot", "export_templates", folder)
    xdg_data = os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))
    return os.path.join(xdg_data, "godot", "export_templates", folder)


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch Godot export templates selectively.")
    parser.add_argument(
        "--platforms",
        nargs="+",
        choices=["windows", "linux"],
        default=["windows"],
        help="Platforms to install templates for (default: windows).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Re-download even if template files already exist.",
    )
    args = parser.parse_args()

    target_dir = get_templates_dir()
    os.makedirs(target_dir, exist_ok=True)

    wanted = []
    for p in args.platforms:
        for entry in PLATFORM_FILES[p]:
            if entry not in wanted:
                wanted.append(entry)

    missing = []
    for entry in wanted:
        dest = os.path.join(target_dir, os.path.basename(entry))
        if args.force or not os.path.isfile(dest) or os.path.getsize(dest) == 0:
            missing.append(entry)

    if not missing:
        print(f"[OK] All requested templates already installed in: {target_dir}")
        return 0

    print(f"[INFO] Target templates dir: {target_dir}")
    print(f"[INFO] Reading remote ZIP index: {TEMPLATES_URL}")

    with HttpRangeFile(TEMPLATES_URL) as remote_fp:
        with zipfile.ZipFile(remote_fp, "r") as zf:
            names = set(zf.namelist())
            for entry in missing:
                if entry not in names:
                    print(f"[WARN] Entry not found in archive: {entry}", file=sys.stderr)
                    continue
                info = zf.getinfo(entry)
                dest = os.path.join(target_dir, os.path.basename(entry))
                mb = info.compress_size / (1024 * 1024)
                print(f"[DOWNLOAD] {os.path.basename(entry)} (~{mb:.1f} MB compressed)...", flush=True)
                with zf.open(info, "r") as src, open(dest, "wb") as dst:
                    while True:
                        chunk = src.read(1024 * 1024)
                        if not chunk:
                            break
                        dst.write(chunk)
                if platform.system() != "Windows" and entry.endswith(".x86_64"):
                    os.chmod(dest, 0o755)
                print(f"[OK] Extracted -> {dest} ({os.path.getsize(dest)} bytes)")

    print("[SUCCESS] Export templates ready.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
