#!/usr/bin/env python3
"""Fails (exit 1) if the media provider's name is anywhere in a package directory:
plain text, base64 runs (decoded), the strings of binary files, and the entries
(names and contents) of zip-like files (.jar, .aar, .zip, .apk), recursively.

Usage: python3 scripts/check_provider_name.py [dir]   (default: package root)
The name is built from parts so that this file itself is clean.
"""
import base64
import binascii
import io
import os
import re
import sys
import zipfile

NAME = "live" + "kit"
PAT = re.compile(NAME.encode(), re.I)
B64 = re.compile(rb"[A-Za-z0-9+/]{16,}={0,2}")
SKIP_DIRS = {".git", ".dart_tool", "build", "node_modules"}
SKIP_FILES = {"Makefile", "check_provider_name.py", "check_provider_name.sh"}  # Makefile is in .pubignore
ZIP_EXT = (".jar", ".aar", ".zip", ".apk")

hits = []


def scan_bytes(label, data, depth=0):
    if PAT.search(data):
        hits.append(label + ": plain")
    # base64 runs, at every 4-byte alignment of the encoded text (a name can start at any offset)
    for m in B64.finditer(data):
        run = m.group(0).rstrip(b"=")
        for off in range(4):
            chunk = run[off:]
            chunk = chunk[: len(chunk) // 4 * 4]
            if len(chunk) < 16:
                continue
            try:
                dec = base64.b64decode(chunk)
            except (binascii.Error, ValueError):
                continue
            if PAT.search(dec):
                hits.append(label + ": base64")
                return
    if depth < 4 and data[:2] == b"PK":
        try:
            z = zipfile.ZipFile(io.BytesIO(data))
        except zipfile.BadZipFile:
            return
        for info in z.infolist():
            if PAT.search(info.filename.encode()):
                hits.append(label + "!" + info.filename + ": entry name")
            if not info.is_dir():
                scan_bytes(label + "!" + info.filename, z.read(info), depth + 1)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    root = os.path.abspath(root)
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
        for f in files:
            if f in SKIP_FILES:
                continue
            p = os.path.join(d, f)
            rel = os.path.relpath(p, root)
            if PAT.search(rel.encode()):
                hits.append(rel + ": file name")
            with open(p, "rb") as fh:
                scan_bytes(rel, fh.read())
    if hits:
        print("provider name found in published files:", file=sys.stderr)
        for h in hits:
            print("  " + h, file=sys.stderr)
        return 1
    print("ok: no provider name (plain, base64, binaries, archives)")
    return 0


sys.exit(main())
