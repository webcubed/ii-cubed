#!/usr/bin/env python3
"""KDE Connect phone storage discovery for the shell file picker.

KDE Connect exposes the phone over SSHFS at `/run/user/<uid>/<device-id>`;
the `sftp` plugin's D-Bus object is the source of truth for whether that mount
is live and which storage roots it contains (internal storage plus SD cards).

Modes:
    phone.py                 List paired devices, mount state and storage roots
    phone.py --mount ID      Mount (or verify) one device, then list it
    phone.py --remount ID    Drop a stale mount and mount it again
    phone.py --recent PATH   List recent photos/videos under a mounted storage root

All output is a single JSON object on stdout. A missing KDE Connect or
python-dbus is reported as `{"available": false}` instead of a traceback so
the picker can show a useful empty state.
"""

from __future__ import annotations

import json
import os
import sys

SERVICE = "org.kde.kdeconnect"
DEVICE_ROOT = "/modules/kdeconnect/devices"

IMAGE_FORMATS = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp", ".heic", ".heif", ".avif", ".dng"}
VIDEO_FORMATS = {".mp4", ".mov", ".mkv", ".webm", ".avi", ".3gp", ".m4v", ".ogv"}
MEDIA_FORMATS = IMAGE_FORMATS | VIDEO_FORMATS

# Shortcuts shown under each phone storage. Only the ones that exist are
# returned, so a phone without an SD card or WhatsApp folder stays tidy.
SHORTCUTS = [
    ("Camera", "DCIM/Camera"),
    ("Screenshots", "DCIM/Screenshots"),
    ("Pictures", "Pictures"),
    ("Downloads", "Download"),
    ("Movies", "Movies"),
    ("Recordings", "Recordings"),
    ("WhatsApp Images", "Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images"),
]

# Camera/Pictures/Screenshots are a readdir each on the SFTP mount and take
# well under a second. Download is deliberately excluded: it is where phones
# accumulate app dumps, and walking it costs several seconds for few photos.
RECENT_DIRS = [
    "DCIM/Camera",
    "Pictures",
    "DCIM/Screenshots",
    "Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images",
    "Android/media/org.telegram.messenger/Telegram/Telegram Images",
]
RECENT_LIMIT = 400


def plain(value):
    """dbus-python returns typed strings/booleans; JSON needs plain values."""
    if isinstance(value, (list, tuple)):
        return [plain(item) for item in value]
    if isinstance(value, dict):
        return {str(key): plain(item) for key, item in value.items()}
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value
    return str(value)


def get_dbus():
    try:
        import dbus  # noqa: F401
    except ImportError:
        return None
    return dbus


def device_object(bus, device_id):
    return bus.get_object(SERVICE, f"{DEVICE_ROOT}/{device_id}")


def device_properties(bus, device_id):
    obj = device_object(bus, device_id)
    return obj.GetAll(
        "org.kde.kdeconnect.device",
        dbus_interface="org.freedesktop.DBus.Properties",
    )


def storage_shortcuts(root):
    shortcuts = []
    for label, relative in SHORTCUTS:
        path = os.path.join(root, relative)
        if os.path.isdir(path):
            shortcuts.append({"label": label, "path": path})
    return shortcuts


def sftp_state(bus, device_id, mount=False, remount=False, timeout=25):
    """Return {mounted, mountPoint, storages, error} for a device's sftp plugin."""
    state = {"mounted": False, "mountPoint": "", "storages": [], "error": ""}
    path = f"{DEVICE_ROOT}/{device_id}/sftp"
    try:
        sftp = bus.get_object(SERVICE, path)
        interface = "org.kde.kdeconnect.device.sftp"

        if remount:
            try:
                sftp.unmount(timeout=timeout)
            except Exception:
                pass
            mount = True
        if mount:
            try:
                sftp.mountAndWait(timeout=timeout)
            except Exception as error:
                state["error"] = str(error).strip() or "the phone refused the mount"

        mounted = bool(sftp.isMounted(timeout=timeout))
        mount_point = str(sftp.mountPoint(timeout=timeout) or "")
        state["mounted"] = mounted and bool(mount_point) and os.path.isdir(mount_point)
        state["mountPoint"] = mount_point
        if not state["mounted"]:
            if not state["error"]:
                try:
                    state["error"] = str(sftp.getMountError(timeout=timeout) or "").strip()
                except Exception:
                    pass
            return state

        try:
            directories = sftp.getDirectories(timeout=timeout)
        except Exception:
            directories = {}
        storages = []
        for storage_path, label in plain(directories).items():
            if os.path.isdir(storage_path):
                storages.append({
                    "path": storage_path,
                    "label": label or os.path.basename(storage_path) or "Storage",
                    "shortcuts": storage_shortcuts(storage_path),
                })
        storages.sort(key=lambda entry: entry["label"].lower())
        state["storages"] = storages
        if not storages:
            state["error"] = "the phone exposed no storage"
        return state
    except Exception as error:
        state["error"] = str(error).strip() or "KDE Connect's sftp plugin is unavailable"
        return state


def list_devices(dbus, mount_id="", remount_id=""):
    bus = dbus.SessionBus()
    daemon = bus.get_object(SERVICE, "/modules/kdeconnect")
    try:
        device_ids = [str(device_id) for device_id in daemon.devices(False, True)]
    except Exception:
        # Older daemons may not accept both filters.
        device_ids = [str(device_id) for device_id in daemon.devices()]

    devices = []
    for device_id in device_ids:
        try:
            props = device_properties(bus, device_id)
        except Exception:
            continue
        name = str(props.get("name") or device_id)
        reachable = bool(props.get("isReachable", False))
        paired = bool(props.get("isPaired", True))
        if not paired:
            continue
        entry = {
            "id": device_id,
            "name": name,
            "type": str(props.get("type") or "phone"),
            "reachable": reachable,
            "paired": paired,
            "mounted": False,
            "mountPoint": "",
            "storages": [],
            "error": "",
        }
        # Only ask the sftp plugin about a reachable phone: a D-Bus call to an
        # offline device blocks until the daemon times it out.
        if reachable:
            mount = device_id == mount_id
            remount = device_id == remount_id
            entry.update(sftp_state(bus, device_id, mount=mount, remount=remount))
        else:
            entry["error"] = "phone is offline"
        devices.append(entry)
    return {"available": True, "devices": devices}


def recent_files(root):
    entries = []
    for relative in RECENT_DIRS:
        directory = os.path.join(root, relative)
        try:
            with os.scandir(directory) as iterator:
                for item in iterator:
                    if not item.is_file(follow_symlinks=False):
                        continue
                    extension = os.path.splitext(item.name)[1].lower()
                    if extension not in MEDIA_FORMATS:
                        continue
                    try:
                        stat = item.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    entries.append({
                        "name": item.name,
                        "path": item.path,
                        "size": int(stat.st_size),
                        "mtime": int(stat.st_mtime),
                        "kind": "video" if extension in VIDEO_FORMATS else "image",
                    })
        except OSError:
            continue
    entries.sort(key=lambda entry: entry["mtime"], reverse=True)
    return {"available": True, "files": entries[:RECENT_LIMIT]}


def main(argv):
    mount_id = ""
    remount_id = ""
    recent_root = ""

    index = 0
    while index < len(argv):
        argument = argv[index]
        if argument == "--mount" and index + 1 < len(argv):
            mount_id = argv[index + 1]
            index += 2
            continue
        if argument == "--remount" and index + 1 < len(argv):
            remount_id = argv[index + 1]
            index += 2
            continue
        if argument == "--recent" and index + 1 < len(argv):
            recent_root = argv[index + 1]
            index += 2
            continue
        index += 1

    if recent_root:
        if not os.path.isdir(recent_root):
            print(json.dumps({"available": False, "error": "phone storage is not mounted"}))
            return 0
        print(json.dumps(recent_files(recent_root)))
        return 0

    dbus = get_dbus()
    if dbus is None:
        print(json.dumps({
            "available": False,
            "error": "python-dbus is not installed",
        }))
        return 0

    try:
        print(json.dumps(list_devices(dbus, mount_id=mount_id, remount_id=remount_id)))
    except Exception as error:
        print(json.dumps({"available": False, "error": str(error).strip() or "KDE Connect is not running"}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
