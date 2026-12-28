"""Pack Astolfotok tweak: rootful deb, rootless deb and raw Dist payload.

Usage: python3 tools/package_tweak.py [build_dir]
build_dir defaults to .tweak-build and must contain Astolfotok.dylib
(or pass a direct path to the .dylib).
"""
from __future__ import annotations

from pathlib import Path
import io
import shutil
import sys
import tarfile

VERSION = "1.0.0"
EPOCH = 1704067200
ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Resources"
PLIST = ROOT / "Tweak" / "Astolfotok.plist"
DIST = ROOT / "Dist"

BUNDLE_INFO = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>CFBundleIdentifier</key><string>ru.astolfotok.tweak.bundle</string>
\t<key>CFBundleName</key><string>Astolfotok</string>
\t<key>CFBundleDisplayName</key><string>Astolfotok</string>
\t<key>CFBundlePackageType</key><string>BNDL</string>
\t<key>CFBundleShortVersionString</key><string>%s</string>
\t<key>CFBundleVersion</key><string>1</string>
</dict>
</plist>
""" % VERSION

RESOURCE_FILES = [
    "astolfo-atlas.json",
    "astolfo-atlas.png",
    "astolfo.webp",
    "pat.wav",
]


def find_dylib(arg: str | None) -> Path:
    candidates: list[Path] = []
    if arg:
        p = Path(arg)
        candidates.append(p if p.is_absolute() else ROOT / p)
    candidates += [
        ROOT / ".tweak-build" / "Astolfotok.dylib",
        ROOT / "build" / "Astolfotok.dylib",
        ROOT / "Dist" / "Astolfotok.dylib",
    ]
    for c in candidates:
        if c.is_file() and c.suffix == ".dylib":
            return c
        if c.is_dir() and (c / "Astolfotok.dylib").is_file():
            return c / "Astolfotok.dylib"
    raise SystemExit("Astolfotok.dylib not found. Run xcodebuild -target AstolfotokTweak first or pass the build directory.")


def tgz(directory: str, files: list[tuple[str, bytes, int]], control: bytes | None = None) -> bytes:
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT, compresslevel=5) as tf:
        if control is not None:
            info = tarfile.TarInfo("./control")
            info.mode = 0o644
            info.size = len(control)
            info.mtime = EPOCH
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            tf.addfile(info, io.BytesIO(control))
        else:
            dirs: set[str] = set()
            for rel, data, mode in files:
                parts = rel.split("/")
                for i in range(1, len(parts)):
                    dirs.add("/".join(parts[:i]))
            entries: list[tuple[str, bytes | None, int]] = [(d, None, 0o755) for d in sorted(dirs)]
            entries += [(rel, data, mode) for rel, data, mode in files]
            for rel, data, mode in entries:
                key = "./" + directory + "/" + rel
                info = tarfile.TarInfo(key)
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                info.mtime = EPOCH
                info.mode = mode
                if data is None:
                    info.type = tarfile.DIRTYPE
                    tf.addfile(info)
                else:
                    info.size = len(data)
                    tf.addfile(info, io.BytesIO(data))
    return buf.getvalue()


def write_deb(path: Path, arch: str, prefix: str, files: list[tuple[str, bytes, int]], control: bytes) -> None:
    data = tgz(prefix, files)
    ctrl = tgz("", [], control=control)
    with path.open("wb") as out:
        out.write(b"!<arch>\n")
        for label, blob in [("debian-binary", b"2.0\n"), ("control.tar.gz", ctrl), ("data.tar.gz", data)]:
            header = f'{label:<16}{EPOCH:<12}{0:<6}{0:<6}{"100644":<8}{len(blob):<10}' + chr(96) + "\n"
            assert len(header) == 60
            out.write(header.encode())
            out.write(blob)
            if len(blob) % 2:
                out.write(b"\n")
    assert path.stat().st_size > 10000, f"deb too small: {path}"


def control_text(arch: str) -> bytes:
    text = (
        f"Package: ru.astolfotok.tweak\n"
        f"Version: {VERSION}\n"
        f"Architecture: {arch}\n"
        f"Maintainer: Astolfotok <ru.astolfotok.tweak>\n"
        f"Name: Astolfotok\n"
        f"Section: Tweaks\n"
        f"Depends: mobilesubstrate | ellekit\n"
        f"Description: Astolfotok for TikTok - region spoof, watermark-free downloads, Mascots and Material You 3 menu.\n"
    )
    return text.encode()


def main() -> None:
    dylib = find_dylib(sys.argv[1] if len(sys.argv) > 1 else None)
    if dylib.stat().st_size < 10000:
        raise SystemExit(f"dylib looks too small: {dylib}")
    if not PLIST.is_file():
        raise SystemExit(f"missing filter plist: {PLIST}")
    for name in RESOURCE_FILES:
        if not (RESOURCES / name).is_file():
            raise SystemExit(f"missing resource: {RESOURCES / name}")

    dylib_bytes = dylib.read_bytes()
    plist_bytes = PLIST.read_bytes()
    bundle: dict[str, bytes] = {"Info.plist": BUNDLE_INFO.encode()}
    for name in RESOURCE_FILES:
        bundle[name] = (RESOURCES / name).read_bytes()

    lib_dir = "Library/MobileSubstrate/DynamicLibraries"
    support_dir = "Library/Application Support/Astolfotok/Astolfotok.bundle"
    files: list[tuple[str, bytes, int]] = [
        (f"{lib_dir}/Astolfotok.dylib", dylib_bytes, 0o755),
        (f"{lib_dir}/Astolfotok.plist", plist_bytes, 0o644),
    ]
    for name, blob in sorted(bundle.items()):
        files.append((f"{support_dir}/{name}", blob, 0o644))

    DIST.mkdir(exist_ok=True)
    rootless = DIST / "Astolfotok-rootless.deb"
    rootful = DIST / "Astolfotok.deb"
    write_deb(rootless, "iphoneos-arm64", "var/jb", files, control_text("iphoneos-arm64"))
    write_deb(rootful, "iphoneos-arm", "", files, control_text("iphoneos-arm"))

    # Raw payload for Sideloadly Tweak Injection / TrollFools / manual copies.
    shutil.copy2(dylib, DIST / "Astolfotok.dylib")
    shutil.copy2(PLIST, DIST / "Astolfotok.plist")
    dist_bundle = DIST / "Astolfotok.bundle"
    if dist_bundle.exists():
        shutil.rmtree(dist_bundle)
    dist_bundle.mkdir(parents=True)
    for name, blob in bundle.items():
        (dist_bundle / name).write_bytes(blob)

    print(f"Packed {rootless} ({rootless.stat().st_size} B)")
    print(f"Packed {rootful} ({rootful.stat().st_size} B)")
    print(f"Raw payload: {DIST / 'Astolfotok.dylib'} ({dylib.stat().st_size} B), Astolfotok.plist, Astolfotok.bundle/")


if __name__ == "__main__":
    main()
