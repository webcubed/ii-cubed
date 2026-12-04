#!/usr/bin/env python3
"""Copy picked phone files onto this computer before handing them to an app.

A KDE Connect path lives only while the phone is connected and mounted. Passing
that path straight to an application (or a chat upload box) is fragile, and some
apps refuse paths outside the home directory, so remote picks are staged into
the picker's cache with their original names.

Usage: stage.py <dest-dir> <src> [src ...]
Prints one JSON object per file: {"src": ..., "dest": ...} or {"src": ..., "error": ...}
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import sys


def unique_name(source: str) -> str:
    base = os.path.basename(source.rstrip("/")) or "file"
    digest = hashlib.sha1(source.encode("utf-8", "surrogateescape")).hexdigest()[:8]
    return f"{digest}-{base}"


def stage(source: str, destination: str) -> dict:
    if not os.path.isfile(source):
        raise RuntimeError("file is no longer available")
    os.makedirs(destination, exist_ok=True)
    target = os.path.join(destination, unique_name(source))
    partial = target + ".part"
    try:
        # copy2 would carry Android's 0770 mode (and its executable bits) onto
        # a desktop cache file; the picture only needs to be readable by its
        # owner. Keep the mtime so the photo's date survives the copy.
        shutil.copyfile(source, partial)
        os.chmod(partial, 0o600)
        try:
            stat = os.stat(source)
            os.utime(partial, (stat.st_atime, stat.st_mtime))
        except OSError:
            pass
        os.replace(partial, target)
    finally:
        if os.path.exists(partial):
            os.unlink(partial)
    return {"src": source, "dest": target}


def main(argv) -> int:
    if len(argv) < 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    destination = argv[0]
    for source in argv[1:]:
        try:
            print(json.dumps(stage(source, destination)), flush=True)
        except Exception as error:
            print(json.dumps({"src": source, "error": str(error)[:300]}), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
