#!/usr/bin/env python3
"""Generate cached thumbnails for the shell file picker.

Usage:
    thumbs.py <cache-dir> '<json array of {"path": ..., "kind": "image"|"video"}>'

One JSON object is printed per finished item, flushed immediately so the
caller can reveal tiles while the rest of the batch is still running:

    {"src": "/path", "thumb": "/cache/<key>.jpg", "kind": "image", "w": 4032, "h": 3024}
    {"src": "/path", "thumb": "", "kind": "video", "error": "..."}

Reading a photo over KDE Connect's SFTP mount costs about a second per file,
so thumbnails are cached under a key made from path + size + mtime. Reopening
a folder is then instant and the phone link is only used for new files.

The helper is deliberately standalone (no Qt, no shell quoting): the picker
passes argv, this prints JSON lines. Run it directly to test:

    python3 thumbs.py ~/.cache/quickshell/filepicker/thumbs '[{"path":"/tmp/a.jpg","kind":"image"}]'
"""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed

THUMB_PX = 512
IMAGE_TIMEOUT = 25
VIDEO_TIMEOUT = 35
MAX_BATCH = 120

# ImageMagick refuses to decode huge images by default; a 50 MP phone photo is
# normal, so raise the cap a little instead of silently failing.
RESOURCE_ENV = {"MAGICK_MEMORY_LIMIT": "512MiB", "MAGICK_MAP_LIMIT": "1GiB"}


def last_line(text: str) -> str:
    lines = [line.strip() for line in (text or "").splitlines() if line.strip()]
    return lines[-1] if lines else ""


def thumb_key(path: str) -> tuple[str, os.stat_result]:
    stat = os.stat(path, follow_symlinks=True)
    raw = f"{path}\x00{stat.st_size}\x00{stat.st_mtime_ns}".encode("utf-8", "surrogateescape")
    return hashlib.sha1(raw).hexdigest()[:20], stat


def parse_dims(value: str) -> tuple[int, int]:
    parts = str(value).strip().split("x")
    if len(parts) != 2:
        return 0, 0
    try:
        return int(parts[0]), int(parts[1])
    except ValueError:
        return 0, 0


def magick_binary() -> str:
    for name in ("magick", "convert"):
        for directory in os.environ.get("PATH", "").split(os.pathsep):
            candidate = os.path.join(directory, name)
            if os.access(candidate, os.X_OK):
                return candidate
    return ""


def image_thumb(path: str, out_path: str) -> dict:
    binary = magick_binary()
    if not binary:
        raise RuntimeError("ImageMagick is not installed")

    # Animated formats need scene 0; plain files are passed literally so a
    # bracket in the filename cannot be read as ImageMagick's scene syntax.
    source = f"{path}[0]" if path.lower().endswith((".gif", ".webp", ".tif", ".tiff")) else path

    workdir = os.path.dirname(out_path)
    handle, temp_path = tempfile.mkstemp(prefix="thumb-", suffix=".jpg", dir=workdir)
    os.close(handle)
    try:
        command = [
            binary, source,
            "-auto-orient",
            "-format", "%wx%h",
            "-write", "info:",
            "-thumbnail", f"{THUMB_PX}x{THUMB_PX}",
            "-background", "#202020",
            "-alpha", "remove",
            "-alpha", "off",
            "-strip",
            "-quality", "82",
            temp_path,
        ]
        env = dict(os.environ)
        env.update(RESOURCE_ENV)
        result = subprocess.run(command, capture_output=True, text=True, timeout=IMAGE_TIMEOUT, env=env)
        if result.returncode != 0 or not os.path.exists(temp_path) or os.path.getsize(temp_path) == 0:
            raise RuntimeError(last_line(result.stderr) or "ImageMagick could not decode this file")
        width, height = parse_dims(result.stdout)
        os.replace(temp_path, out_path)
        return {"w": width, "h": height}
    finally:
        if os.path.exists(temp_path):
            os.unlink(temp_path)


def probe_video(path: str) -> dict:
    """Read the video header only (ffprobe does not fetch the whole file)."""
    try:
        result = subprocess.run(
            [
                "ffprobe", "-v", "error", "-select_streams", "v:0",
                "-show_entries", "stream=width,height,duration:format=duration",
                "-of", "json", path,
            ],
            capture_output=True, text=True, timeout=15,
        )
        if result.returncode != 0:
            return {}
        payload = json.loads(result.stdout or "{}")
        stream = (payload.get("streams") or [{}])[0]
        duration = stream.get("duration") or (payload.get("format") or {}).get("duration")
        return {
            "w": int(stream.get("width") or 0),
            "h": int(stream.get("height") or 0),
            "duration": float(duration) if duration not in (None, "N/A") else 0,
        }
    except (OSError, ValueError, subprocess.SubprocessError):
        return {}


def video_thumb(path: str, out_path: str) -> dict:
    workdir = os.path.dirname(out_path)
    handle, temp_path = tempfile.mkstemp(prefix="thumb-", suffix=".jpg", dir=workdir)
    os.close(handle)
    try:
        errors = []
        for seek in ("10%", "0"):
            result = subprocess.run(
                ["ffmpegthumbnailer", "-i", path, "-o", temp_path, "-s", str(THUMB_PX), "-q", "8", "-t", seek],
                capture_output=True, text=True, timeout=VIDEO_TIMEOUT,
            )
            if result.returncode == 0 and os.path.exists(temp_path) and os.path.getsize(temp_path) > 0:
                os.replace(temp_path, out_path)
                return probe_video(path)
            errors.append(last_line(result.stderr))
        raise RuntimeError(errors[-1] if errors else "ffmpegthumbnailer could not read this video")
    finally:
        if os.path.exists(temp_path):
            os.unlink(temp_path)


def build_one(cache_dir: str, item: dict) -> dict:
    path = str(item.get("path") or "")
    kind = "video" if str(item.get("kind")) == "video" else "image"
    if not path:
        raise RuntimeError("empty path")
    if not os.path.isfile(path):
        raise RuntimeError("file is no longer available")

    key, stat = thumb_key(path)
    thumb_path = os.path.join(cache_dir, key + ".jpg")
    meta_path = os.path.join(cache_dir, key + ".json")

    if os.path.exists(thumb_path) and os.path.getsize(thumb_path) > 0 and os.path.exists(meta_path):
        try:
            with open(meta_path, "r", encoding="utf-8") as handle:
                meta = json.load(handle)
            return {"src": path, "thumb": thumb_path, "kind": kind, **meta}
        except (OSError, ValueError):
            pass  # corrupt sidecar: regenerate below

    if kind == "video":
        meta = video_thumb(path, thumb_path)
    else:
        meta = image_thumb(path, thumb_path)

    meta = {
        "w": int(meta.get("w") or 0),
        "h": int(meta.get("h") or 0),
        "duration": float(meta.get("duration") or 0),
        "size": int(stat.st_size),
        "mtime": int(stat.st_mtime),
    }
    try:
        with open(meta_path + ".tmp", "w", encoding="utf-8") as handle:
            json.dump(meta, handle)
        os.replace(meta_path + ".tmp", meta_path)
    except OSError:
        pass  # cache metadata is an optimisation, not a requirement
    return {"src": path, "thumb": thumb_path, "kind": kind, **meta}


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2

    cache_dir = sys.argv[1]
    try:
        requested = json.loads(sys.argv[2])
    except ValueError as error:
        print(f"filepicker/thumbs: bad request JSON: {error}", file=sys.stderr)
        return 2
    if not isinstance(requested, list):
        return 2

    os.makedirs(cache_dir, exist_ok=True)

    # Preserve order (visible tiles are requested first) but drop duplicates.
    batch, seen = [], set()
    for item in requested[:MAX_BATCH]:
        if not isinstance(item, dict):
            continue
        path = str(item.get("path") or "")
        if path and path not in seen:
            seen.add(path)
            batch.append(item)
    if not batch:
        return 0

    # A phone folder read through KDE Connect is latency-bound, not CPU-bound;
    # two in flight keeps the link busy without queueing a wall of transfers.
    remote = any(path.startswith("/run/user/") for path in seen)
    workers = 2 if remote else min(4, max(1, os.cpu_count() or 2))

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futures = {pool.submit(build_one, cache_dir, item): item for item in batch}
        for future in as_completed(futures):
            item = futures[future]
            path = str(item.get("path") or "")
            kind = "video" if str(item.get("kind")) == "video" else "image"
            try:
                print(json.dumps(future.result()), flush=True)
            except Exception as error:  # a single unreadable file must not abort the batch
                print(json.dumps({
                    "src": path,
                    "kind": kind,
                    "thumb": "",
                    "error": str(error)[:300] or error.__class__.__name__,
                }), flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
