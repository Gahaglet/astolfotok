"""Inject Astolfotok.dylib into a decrypted TikTok IPA.

Usage: python3 tools/inject_ipa.py [input.ipa] [dylib] [output.ipa]
           [--bundle-id com.astolfotok.tiktok] [--display-name "TikTok Astolfo"]
Defaults: input/TikTok.ipa, Dist/Astolfotok.dylib, Dist/TikTok-Astolfotok.ipa

The script copies the IPA, adds Astolfotok.dylib and Astolfotok.bundle next to
the TikTok executable and appends LC_LOAD_DYLIB @executable_path/Astolfotok.dylib.
--bundle-id rewrites CFBundleIdentifier so Sideloadly's automatic bundle ID
becomes <new id>.<TeamID>, letting this mod coexist with other TikTok mods.
If the Mach-O header has no free padding for the new load command, use Sideloadly
"Tweak Injection" with Dist/Astolfotok-rootless.deb instead.
"""
from pathlib import Path
import argparse
import plistlib
import struct
import zipfile

ROOT = Path(__file__).resolve().parent.parent
LC_LOAD_DYLIB = 0xC
MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF
ALLOWED = {"com.zhiliaoapp.musically", "com.ss.iphone.ugc.Ame", "com.zhiliaoapp.musically.tiktok", "com.astolfotok.tiktok"}
DYLIB_INSTALL_NAME = b"@executable_path/Astolfotok.dylib"


def bundle_allowed(bundle_id: str) -> bool:
    return any(bundle_id == allowed or bundle_id.startswith(allowed + ".") for allowed in ALLOWED)


def align8(n: int) -> int:
    return (n + 7) & ~7


def patch_thin(data: bytes, label: str) -> tuple[bytes, bool]:
    if len(data) < 32:
        raise ValueError(f"{label}: truncated Mach-O")
    magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from("<IiiIIIII", data, 0)
    if magic != MH_MAGIC_64:
        raise ValueError(f"{label}: only little-endian 64-bit Mach-O is supported (magic 0x{magic:08x})")
    header_size = 32
    cmd_end = header_size + sizeofcmds
    if cmd_end > len(data):
        raise ValueError(f"{label}: load commands exceed file size")

    # Find the lowest file offset used by any segment/section to know free header padding.
    first_data = len(data)
    encrypted = False
    off = header_size
    for _ in range(ncmds):
        if off + 8 > cmd_end:
            break
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmdsize < 8:
            break
        if cmd == 0x19 and off + 72 <= len(data):  # LC_SEGMENT_64
            fileoff, filesize = struct.unpack_from("<QQ", data, off + 40)
            if filesize > 0 and fileoff > 0:
                first_data = min(first_data, fileoff)
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            for s in range(nsects):
                so = off + 72 + s * 80
                if so + 80 <= len(data):
                    s_off = struct.unpack_from("<I", data, so + 48)[0]
                    s_size = struct.unpack_from("<Q", data, so + 40)[0]
                    if s_size > 0 and s_off > 0:
                        first_data = min(first_data, s_off)
        elif cmd == 0x2C and off + 20 <= len(data):  # LC_ENCRYPTION_INFO_64
            cryptid = struct.unpack_from("<I", data, off + 16)[0]
            encrypted = encrypted or cryptid != 0
        off += cmdsize

    name = DYLIB_INSTALL_NAME + b"\x00"
    cmdsize = align8(24 + len(name))
    if cmd_end + cmdsize > first_data:
        raise ValueError(f"{label}: no free Mach-O header padding ({first_data - cmd_end} bytes free, need {cmdsize})")
    cmd = struct.pack("<IIIIII", LC_LOAD_DYLIB, cmdsize, 24, 2, 0x10000, 0x10000) + name
    cmd = cmd.ljust(cmdsize, b"\x00")
    out = bytearray(data)
    out[cmd_end:cmd_end + cmdsize] = cmd
    struct.pack_into("<I", out, 16, ncmds + 1)
    struct.pack_into("<I", out, 20, sizeofcmds + cmdsize)
    return bytes(out), encrypted


def patch_macho(data: bytes) -> tuple[bytes, bool]:
    if len(data) < 8:
        raise ValueError("executable too small")
    magic = struct.unpack_from(">I", data, 0)[0]
    if magic in (FAT_MAGIC, FAT_MAGIC_64):
        nfat = struct.unpack_from(">I", data, 4)[0]
        entry_size = 20 if magic == FAT_MAGIC else 32
        if nfat > 16:
            raise ValueError("unexpected fat header")
        out = bytearray(data)
        encrypted = False
        for i in range(nfat):
            base = 8 + i * entry_size
            if magic == FAT_MAGIC:
                cputype, cpusubtype, offset, size, align = struct.unpack_from(">iiIII", data, base)
            else:
                cputype, cpusubtype, offset, size, align, _ = struct.unpack_from(">iiQQII", data, base)
            slice_data = bytes(data[offset:offset + size])
            try:
                patched, enc = patch_thin(slice_data, f"fat slice {i} (cputype {cputype})")
            except ValueError as error:
                # Only arm64 slices can host the tweak; keep others untouched.
                if (cputype & 0xFFFFFF) == 0x0100000C:
                    raise
                print(f"warning: {error}; slice left untouched")
                continue
            encrypted = encrypted or enc
            out[offset:offset + size] = patched
        return bytes(out), encrypted
    return patch_thin(data, "thin Mach-O")


def find_payload(names: list[str]) -> tuple[str, str]:
    apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2 and n.split("/")[1].endswith(".app")})
    if not apps:
        raise SystemExit("No Payload/*.app found in the IPA")
    app = apps[0]
    return f"Payload/{app}", app[:-4]


def main() -> None:
    parser = argparse.ArgumentParser(description="Inject Astolfotok into a decrypted TikTok IPA")
    parser.add_argument("input", nargs="?", default=str(ROOT / "input" / "TikTok.ipa"))
    parser.add_argument("dylib", nargs="?", default=str(ROOT / "Dist" / "Astolfotok.dylib"))
    parser.add_argument("output", nargs="?", default=str(ROOT / "Dist" / "TikTok-Astolfotok.ipa"))
    parser.add_argument("--bundle-id", default=None, help="rewrite CFBundleIdentifier to this unique base id")
    parser.add_argument("--display-name", default=None, help="rewrite CFBundleDisplayName")
    args = parser.parse_args()
    if args.bundle_id is not None and args.bundle_id not in ALLOWED:
        raise SystemExit(f"unsupported --bundle-id {args.bundle_id!r}; allowed: {', '.join(sorted(ALLOWED))}")
    src = Path(args.input)
    dylib = Path(args.dylib)
    dst = Path(args.output)
    src = src if src.is_absolute() else ROOT / src
    dylib = dylib if dylib.is_absolute() else ROOT / dylib
    dst = dst if dst.is_absolute() else ROOT / dst

    if not src.is_file():
        raise SystemExit(
            "Input IPA not found: %s\n"
            "Options:\n"
            "  1) Sideloadly -> Advanced Options -> Tweak Injection: add Dist/Astolfotok-rootless.deb (or raw Astolfotok.dylib)\n"
            "  2) Put a decrypted TikTok.ipa into input/ and run this script again\n"
            "  3) TrollStore/TrollFools: inject Dist/Astolfotok.dylib into the installed app\n" % src
        )
    if not dylib.is_file():
        raise SystemExit("Dylib not found: %s (run tools/package_tweak.py first)" % dylib)
    bundle_src = ROOT / "Dist" / "Astolfotok.bundle"
    plist_src = ROOT / "Dist" / "Astolfotok.plist"

    with zipfile.ZipFile(src) as zin:
        names = zin.namelist()
        app_dir, app_name = find_payload(names)
        info_path = f"{app_dir}/Info.plist"
        if info_path not in names:
            raise SystemExit(f"{info_path} missing in IPA")
        info_raw = zin.read(info_path)
        info = plistlib.loads(info_raw)
        bundle_id = info.get("CFBundleIdentifier", "")
        effective_bundle = args.bundle_id or bundle_id
        if not bundle_allowed(effective_bundle):
            print(f"warning: bundle id {effective_bundle!r} is not in the Astolfotok allowlist; Astolfotok will stay dormant")
        info_out = None
        if args.bundle_id or args.display_name:
            changed = dict(info)
            if args.bundle_id:
                changed["CFBundleIdentifier"] = args.bundle_id
            if args.display_name:
                changed["CFBundleDisplayName"] = args.display_name
            fmt = plistlib.FMT_BINARY if info_raw.startswith(b"bplist") else plistlib.FMT_XML
            info_out = plistlib.dumps(changed, fmt=fmt, sort_keys=False)
        exe_name = info.get("CFBundleExecutable", app_name)
        exe_path = f"{app_dir}/{exe_name}"
        if exe_path not in names:
            raise SystemExit(f"executable {exe_path} missing in IPA")
        exe_data = zin.read(exe_path)
        patched, encrypted = patch_macho(exe_data)
        if encrypted:
            print("warning: executable looks FairPlay-encrypted; injection works only with a decrypted IPA")

        dst.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zout:
            for item in zin.infolist():
                if item.filename == exe_path:
                    zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
                    zi.external_attr = item.external_attr
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zout.writestr(zi, patched)
                elif item.filename == info_path and info_out is not None:
                    zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
                    zi.external_attr = item.external_attr
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zout.writestr(zi, info_out)
                elif item.filename in (f"{app_dir}/Astolfotok.dylib", f"{app_dir}/Astolfotok.plist"):
                    continue
                elif item.filename.startswith(f"{app_dir}/Astolfotok.bundle/"):
                    continue
                else:
                    zout.writestr(item, zin.read(item.filename))
            zout.write(dylib, f"{app_dir}/Astolfotok.dylib")
            if plist_src.is_file():
                zout.write(plist_src, f"{app_dir}/Astolfotok.plist")
            if bundle_src.is_dir():
                for file in sorted(bundle_src.rglob("*")):
                    if file.is_file():
                        zout.write(file, f"{app_dir}/Astolfotok.bundle/{file.relative_to(bundle_src).as_posix()}")

    rewritten = f" -> {effective_bundle}" if effective_bundle != bundle_id else ""
    print(f"Injected {dylib.name} into {dst} ({dst.stat().st_size} B), bundle id {bundle_id}{rewritten}")


if __name__ == "__main__":
    main()
