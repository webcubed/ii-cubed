#!/usr/bin/env python3
"""Nothing Headphone (1) and CMF Buds Pro 2 control helper for the ii shell.

Long-lived, one JSON object per line on stdin/stdout, logs on stderr only:

    {"id":1,"cmd":"connect","address":"AA:BB:CC:DD:EE:FF","model":"B172"}
    {"id":2,"cmd":"set","key":"anc","value":"high"}

    {"event":"ready","mock":false}
    {"event":"state","state":{...}}
    {"event":"ack","id":2}
    {"event":"error","id":2,"message":"...","code":"..."}
    {"event":"disconnected","reason":"..."}

The helper exists because Quickshell's Bluetooth API cannot speak RFCOMM/SPP;
it is started only after an explicit click and holds the vendor socket open for
as long as it lives. It never connects Bluetooth itself, retries only
unanswered setting reads, and exits after a failure so the UI's Retry is the
only way back.

``model`` selects the protocol map: ``B170`` (Nothing Headphone (1), the
default) or ``B172`` (CMF Buds Pro 2, listening-mode EQ, earbud batteries and
per-earbud gestures). The two share framing, ANC, bass, spatial, in-ear,
latency, firmware and custom-EQ read/write opcodes.

Run with ``--mock`` to exercise the whole protocol surface (and the QML panel)
without D-Bus or a device.
"""

from __future__ import annotations

import argparse
import copy
import json
import math
import signal
import sys
import threading
import warnings

import gi

# register_object() and unix_signal_add() are deprecated in favour of APIs that
# are not present everywhere yet. Their warnings would otherwise be the only
# thing on stderr, where the shell looks for real errors.
warnings.filterwarnings("ignore", category=DeprecationWarning)
warnings.filterwarnings("ignore", category=getattr(gi, "PyGIDeprecationWarning", DeprecationWarning))

gi.require_version("GLib", "2.0")
gi.require_version("Gio", "2.0")
from gi.repository import GLib  # noqa: E402

try:
    gi.require_version("GLibUnix", "2.0")
    from gi.repository import GLibUnix  # noqa: E402

    _signal_add = GLibUnix.signal_add
except (ValueError, ImportError):
    _signal_add = GLib.unix_signal_add

from protocol import (  # noqa: E402
    ANC_STRENGTHS,
    EARBUD_GESTURE_ACTIONS,
    EARBUD_GESTURE_CONTROLS,
    EQ_CUSTOM_PRESET_B170,
    EQ_CUSTOM_PRESET_BUDS,
    EQ_PRESET_ADVANCED,
    EQ_PRESETS,
    EQ_PRESETS_BUDS,
    GESTURE_ACTIONS,
    GESTURE_CONTROLS,
    MODEL_B170,
    MODEL_B172,
    OP_ADVANCED_BANDS,
    OP_ADVANCED_STATUS,
    OP_ANC,
    OP_BASS,
    OP_BATTERY,
    OP_CODEC,
    OP_CUSTOM_EQ,
    OP_EQ,
    OP_FIRMWARE,
    OP_GESTURES,
    OP_IN_EAR,
    OP_LATENCY,
    OP_LISTENING_MODE,
    OP_PERSONAL_SOUND,
    OP_SPATIAL,
    OP_WRITE_ADVANCED,
    OP_WRITE_ADVANCED_BANDS,
    OP_WRITE_ANC,
    OP_WRITE_BASS,
    OP_WRITE_CUSTOM_EQ,
    OP_WRITE_EQ,
    OP_WRITE_GESTURE,
    OP_WRITE_IN_EAR,
    OP_WRITE_LATENCY,
    OP_WRITE_LISTENING_MODE,
    OP_WRITE_PERSONAL_SOUND,
    OP_WRITE_SPATIAL,
    REPLY_ADVANCED_BANDS,
    REPLY_ADVANCED_STATUS,
    REPLY_ANC,
    REPLY_ANC_PUSH,
    REPLY_BASS,
    REPLY_BATTERY,
    REPLY_BATTERY_PUSH,
    REPLY_CODEC,
    REPLY_CUSTOM_EQ,
    REPLY_EQ,
    REPLY_EQ_ALT,
    REPLY_FIRMWARE,
    REPLY_GESTURES,
    REPLY_IN_EAR,
    REPLY_LATENCY,
    REPLY_LISTENING_MODE,
    REPLY_PERSONAL_SOUND,
    REPLY_SPATIAL,
    ROLLER_ACTIONS,
    SPATIAL_MODES,
    SPATIAL_MODES_BUDS,
    ProtocolError,
    Sequencer,
    build_frame,
    command_id,
    decode_custom_eq,
    encode_advanced_bands,
    encode_advanced_status,
    encode_anc,
    encode_bass,
    encode_custom_eq,
    encode_eq_preset,
    encode_gesture,
    encode_in_ear,
    encode_latency,
    encode_personal_sound,
    encode_spatial,
    normalize_model,
    parse_advanced_bands,
    parse_advanced_status,
    parse_anc,
    parse_bass,
    parse_batteries,
    parse_battery,
    parse_codec,
    parse_eq_preset,
    parse_firmware,
    parse_gestures,
    parse_in_ear,
    parse_latency,
    parse_personal_sound,
    parse_spatial,
)

READ_RETRY_MS = 700
READ_RETRY_ATTEMPTS = 2
CONFIRM_DELAY_MS = 180


def blank_state(address="", model=MODEL_B170):
    state = {
        "model": model,
        "kind": "earbuds" if model == MODEL_B172 else "headphone",
        "connected": False,
        "address": address,
        "firmware": "",
        "battery": {"level": None, "charging": False},
        "anc": "off",
        "eq": {
            "preset": 0,
            "advanced": False,
            "custom": {"bass": 0.0, "mid": 0.0, "treble": 0.0},
        },
        "advanced": {"profile": 0, "total": 0.0, "bands": []},
        "bass": {"enabled": False, "level": 2},
        "spatial": "off",
        "codec": "",
        "personalSound": False,
        "inEar": False,
        "latency": False,
        "gestures": {"single": None, "hold": None, "roller": None},
    }
    if model == MODEL_B172:
        state["batteries"] = {
            "left": {"level": None, "charging": False},
            "right": {"level": None, "charging": False},
            "case": {"level": None, "charging": False},
        }
        state["gestures"] = {control: None for control in EARBUD_GESTURE_CONTROLS}
    return state


def mock_state(address, model=MODEL_B170):
    """A realistic fixture so the panel is exercised with every section."""
    if model == MODEL_B172:
        return {
            "model": MODEL_B172,
            "kind": "earbuds",
            "connected": True,
            "address": address or "MOCK:B172",
            "firmware": "1.0.2.75",
            "battery": {"level": 82, "charging": False},
            "batteries": {
                "left": {"level": 84, "charging": False},
                "right": {"level": 82, "charging": False},
                "case": {"level": 70, "charging": False},
            },
            "anc": "high",
            "eq": {
                "preset": 0,
                "advanced": False,
                "custom": {"bass": 2.0, "mid": -1.0, "treble": 3.0},
            },
            "advanced": {"profile": 0, "total": 0.0, "bands": []},
            "bass": {"enabled": False, "level": 3},
            "spatial": "off",
            "codec": "AAC",
            "personalSound": False,
            "inEar": True,
            "latency": False,
            "gestures": {
                "left_double": 2,
                "left_triple": 8,
                "left_hold": 10,
                "left_hold2": 19,
                "right_double": 2,
                "right_triple": 9,
                "right_hold": 10,
                "right_hold2": 18,
            },
        }

    frequencies = (32.0, 64.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0)
    return {
        "model": MODEL_B170,
        "kind": "headphone",
        "connected": True,
        "address": address or "MOCK:B170",
        "firmware": "2.1.0",
        "battery": {"level": 84, "charging": False},
        "anc": "high",
        "eq": {
            "preset": 3,
            "advanced": False,
            "custom": {"bass": 2.0, "mid": -1.0, "treble": 3.0},
        },
        "advanced": {
            "profile": 0,
            "total": -3.0,
            "bands": [
                {"type": 0, "gain": -2.0, "frequency": f, "quality": 1.4}
                for f in frequencies
            ],
        },
        "bass": {"enabled": True, "level": 3},
        "spatial": "off",
        "codec": "LDAC",
        "personalSound": True,
        "inEar": True,
        "latency": False,
        "gestures": {"single": 10, "hold": 11, "roller": 10},
    }


class CommandRefused(Exception):
    """A command the device's current mode does not allow."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


class LinkGone(Exception):
    """The control channel failed while a command was being written."""


# The reads run in this order on connect and on refresh. Send the whole batch
# at once: spacing them by 110 ms made the card sit on "Reading settings…" for
# ~1.5 s even when the link had already answered. Missing replies are retried
# below, so a dropped frame cannot hold the card until the snapshot timeout.
INITIAL_READS_B170 = (
    (OP_BATTERY, b""),
    (OP_EQ, b""),
    (OP_FIRMWARE, b""),
    (OP_IN_EAR, b""),
    (OP_LATENCY, b""),
    (OP_GESTURES, b""),
    (OP_ANC, b""),
    (OP_ADVANCED_STATUS, b""),
    (OP_BASS, b""),
    (OP_SPATIAL, b""),
    (OP_CODEC, b""),
    (OP_PERSONAL_SOUND, b""),
    (OP_CUSTOM_EQ, b""),
    (OP_ADVANCED_BANDS, b"\xff\x00"),
)

# CMF Buds Pro 2: listening-mode EQ instead of the earbud EQ pair; no advanced
# EQ or personal sound. Codec and spatial are read after the timed sequence.
INITIAL_READS_B172 = (
    (OP_BATTERY, b""),
    (OP_LISTENING_MODE, b""),
    (OP_FIRMWARE, b""),
    (OP_IN_EAR, b""),
    (OP_LATENCY, b""),
    (OP_GESTURES, b""),
    (OP_ANC, b""),
    (OP_BASS, b""),
    (OP_SPATIAL, b""),
    (OP_CODEC, b""),
    (OP_CUSTOM_EQ, b""),
)

INITIAL_READS = INITIAL_READS_B170


def initial_reads_for(model):
    if model == MODEL_B172:
        return INITIAL_READS_B172
    return INITIAL_READS_B170


# Which initial read each reply answers. The first snapshot is complete when
# all of them have arrived, or SNAPSHOT_TIMEOUT_MS passes. Until then the card
# must not enable: its chips would show blank defaults (ANC Off, gesture "No
# action") while the reads are still in flight, and a click would race them.
SNAPSHOT_REPLIES = {
    REPLY_BATTERY: OP_BATTERY,
    REPLY_BATTERY_PUSH: OP_BATTERY,
    REPLY_EQ: OP_EQ,
    REPLY_EQ_ALT: OP_EQ,
    REPLY_LISTENING_MODE: OP_LISTENING_MODE,
    REPLY_FIRMWARE: OP_FIRMWARE,
    REPLY_IN_EAR: OP_IN_EAR,
    REPLY_LATENCY: OP_LATENCY,
    REPLY_GESTURES: OP_GESTURES,
    REPLY_ANC: OP_ANC,
    REPLY_ANC_PUSH: OP_ANC,
    REPLY_ADVANCED_STATUS: OP_ADVANCED_STATUS,
    REPLY_BASS: OP_BASS,
    REPLY_SPATIAL: OP_SPATIAL,
    REPLY_CODEC: OP_CODEC,
    REPLY_PERSONAL_SOUND: OP_PERSONAL_SOUND,
    REPLY_CUSTOM_EQ: OP_CUSTOM_EQ,
    REPLY_ADVANCED_BANDS: OP_ADVANCED_BANDS,
}
SNAPSHOT_TIMEOUT_MS = 3000


class Controller:
    def __init__(self, emit, mock=False, link_factory=None, quit_callback=None):
        self.emit = emit
        self.mock = mock
        self.state = blank_state()
        self._link_factory = link_factory
        self._quit = quit_callback

        self._link = None
        self._model = MODEL_B170
        self._reads = INITIAL_READS_B170
        self._sequence = Sequencer()
        self._connect_id = None
        self._session_id = None
        self._connecting = False
        self._opened = False
        self._finished = False
        # Reads in the current batch that have not answered yet (retry); kept
        # separate from _snapshot_pending because a refresh runs after the
        # snapshot without reopening the card's gate.
        self._read_pending = set()
        self._read_attempts = 0
        self._read_timer = None
        self._mock_queue = []
        self._snapshot_pending = set()
        self._snapshot_timer = None
        self._snapshot_sent = False

    # --- plumbing ---------------------------------------------------------

    def ack(self, ident):
        if ident is not None:
            self.emit({"event": "ack", "id": ident})

    def _session_event(self, payload):
        """Tag an event with the connect id of the helper's session.

        The shell keeps one Process object across restarts, so an event that
        was already buffered when the old helper exited can arrive after the
        next helper has started. The session id lets the shell drop those
        instead of letting a dead session close the live one.
        """
        if self._session_id is not None:
            payload["session"] = self._session_id
        return payload

    def fail(self, ident, code, message):
        self.emit(self._session_event({
            "event": "error", "id": ident, "code": code, "message": message,
        }))

    def state_event(self):
        self.emit(self._session_event({
            "event": "state", "state": copy.deepcopy(self.state),
        }))

    def _later(self, milliseconds, callback):
        def run():
            callback()
            return GLib.SOURCE_REMOVE

        GLib.timeout_add(milliseconds, run)

    def _write(self, opcode, payload):
        if self.mock:
            # Applied after the ack so the UI sees ack-then-state ordering.
            self._mock_queue.append((opcode, bytes(payload)))
            return
        if self._link is None:
            raise LinkGone("The control channel is not open")
        try:
            self._link.send(build_frame(opcode, payload, self._sequence.next()))
        except Exception as error:  # noqa: BLE001 - surfaced as a command error
            raise LinkGone(str(error)) from error

    def _read(self, opcode, payload=b""):
        if self.mock:
            return
        self._write(opcode, payload)

    def _confirm(self, opcode, payload=b"", delay=CONFIRM_DELAY_MS):
        """Read a setting back after writing it.

        The B170 echoes a write with its 0x70xx twin but announces no change
        for ANC, bass, spatial audio, gestures, custom EQ or the toggles. The
        UI highlights `state`, which only moves when a reply is parsed, so a
        write without this read leaves the button the user clicked unselected
        while the headphones have already changed. EQ and Advanced learned this
        first; this is the shared path for every setter.

        The timer can outlive the link. A confirmation on a finished session is
        a no-op: the failure is reported by the link callbacks, not here.
        """

        def run():
            if self._finished or self._link is None:
                return
            try:
                self._read(opcode, payload)
            except LinkGone:
                pass

        self._later(delay, run)

    def _schedule_reads(self):
        """Send the initial reads as one burst, then retry anything unanswered.

        The old code sent one read every 110 ms, so fourteen settings kept the
        card disabled for ~1.5 s even though the link had answered long before.
        All fourteen now go into the link at once; the retry timer is the
        safety net for a dropped frame. A write failure is a link failure, not
        a reason to let the snapshot timer enable a blank card.
        """
        self._cancel_reads()
        self._read_pending = {opcode for opcode, _ in self._reads}
        self._read_attempts = 0
        if not self._send_reads_checked():
            return
        self._read_timer = GLib.timeout_add(READ_RETRY_MS, self._retry_reads)

    def _send_reads(self):
        if self._finished or self._link is None:
            return
        for opcode, payload in self._reads:
            if opcode not in self._read_pending:
                continue
            self._read(opcode, payload)

    def _send_reads_checked(self):
        """Send pending reads; a write failure ends the session and returns False."""
        try:
            self._send_reads()
        except LinkGone as error:
            self._fail_reads(error)
            return False
        return True

    def _retry_reads(self):
        self._read_timer = None
        if self._finished or not self._read_pending:
            return GLib.SOURCE_REMOVE
        if self._read_attempts >= READ_RETRY_ATTEMPTS:
            return GLib.SOURCE_REMOVE
        self._read_attempts += 1
        if not self._send_reads_checked():
            return GLib.SOURCE_REMOVE
        if self._read_pending:
            self._read_timer = GLib.timeout_add(READ_RETRY_MS, self._retry_reads)
        return GLib.SOURCE_REMOVE

    def _fail_reads(self, error):
        """A read could not be written: end the session, never fake a snapshot."""
        if self._finished:
            return
        message = str(error)
        self.fail(None, "link", message)
        self._finish(message, notify=True)

    def _cancel_reads(self):
        if self._read_timer is not None:
            GLib.source_remove(self._read_timer)
            self._read_timer = None
        self._read_pending = set()
        self._read_attempts = 0

    def _cancel_snapshot(self):
        if self._snapshot_timer is not None:
            GLib.source_remove(self._snapshot_timer)
            self._snapshot_timer = None
        self._snapshot_pending = set()

    def _start_snapshot(self):
        """Expect one reply per initial read, then announce the first state."""
        self._cancel_snapshot()
        self._snapshot_sent = False
        self._snapshot_pending = {opcode for opcode, _ in self._reads}
        self._snapshot_timer = GLib.timeout_add(
            SNAPSHOT_TIMEOUT_MS, self._snapshot_timeout
        )

    def _snapshot_timeout(self):
        # Some models leave a read unanswered (personal sound before x.x.1.75,
        # spatial on models without it). The card must still open, with the
        # values that did arrive, rather than wait forever.
        self._snapshot_timer = None
        self._complete_snapshot()
        return GLib.SOURCE_REMOVE

    def _complete_snapshot(self):
        if self._snapshot_timer is not None:
            GLib.source_remove(self._snapshot_timer)
            self._snapshot_timer = None
        if self._snapshot_sent:
            return
        self._cancel_reads()
        self._snapshot_sent = True
        self._snapshot_pending = set()
        self.emit(self._session_event({"event": "snapshot"}))

    # --- lifecycle --------------------------------------------------------

    def connect(self, ident, address, model=None):
        self._model = normalize_model(model)
        self._reads = initial_reads_for(self._model)
        if self.mock:
            self._session_id = ident
            self.state = mock_state(address, self._model)
            self.ack(ident)
            self.state_event()
            self.emit(self._session_event({"event": "snapshot"}))
            return

        if not address:
            raise ProtocolError("No Bluetooth address was given")
        if self._link is not None or self._connecting:
            raise CommandRefused("already_open", "Controls are already open")
        if self._finished:
            raise CommandRefused("closed", "The helper is shutting down")

        self._session_id = ident
        self._connecting = True
        self._connect_id = ident
        self._snapshot_sent = False
        self.state = blank_state(address, self._model)
        self.state_event()

        factory = self._link_factory
        if factory is None:
            from bluez import VendorLink

            factory = VendorLink
        self._link = factory(
            address,
            self._on_frame_threadsafe,
            self._on_link_open,
            self._on_link_error_threadsafe,
            self._on_link_closed_threadsafe,
        )
        self._link.open()

    def disconnect(self):
        if self._finished:
            return
        self._cancel_reads()
        self._cancel_snapshot()
        self._finished = True
        link = self._link
        self._link = None
        if link is not None:
            try:
                link.close()
            except Exception:  # noqa: BLE001 - the session is over either way
                pass
        self.state["connected"] = False
        self.state_event()
        self.emit(self._session_event({"event": "disconnected", "reason": "released"}))
        self._quit_soon()

    def refresh(self, ident):
        if not self.state["connected"]:
            raise CommandRefused("not_connected", "The headphones are not connected")
        self.ack(ident)
        self._schedule_reads()

    def _on_link_open(self):
        self._connecting = False
        self._opened = True
        self.state["connected"] = True
        self.ack(self._connect_id)
        # From here on a failure is a link failure, not a failed connect.
        self._connect_id = None
        self.state_event()
        self._start_snapshot()
        self._schedule_reads()

    def _on_link_error_threadsafe(self, message):
        GLib.idle_add(self._handle_link_error, message)

    def _handle_link_error(self, message):
        if self._finished:
            return
        self._connecting = False
        if self._connect_id is not None and not self._opened:
            self.fail(self._connect_id, "connect", message)
        else:
            self.fail(None, "link", message)
        self._finish(message, notify=self._opened)
        return GLib.SOURCE_REMOVE

    def _on_link_closed_threadsafe(self, reason):
        GLib.idle_add(self._handle_link_closed, reason)

    def _handle_link_closed(self, reason):
        if self._finished:
            return
        self._finish(reason, notify=True)
        return GLib.SOURCE_REMOVE

    def _finish(self, reason, notify):
        if self._finished:
            return
        self._finished = True
        self._cancel_reads()
        self._cancel_snapshot()
        link = self._link
        self._link = None
        if link is not None:
            # A teardown hiccup must not swallow the disconnect: otherwise the
            # UI keeps a session that every later command writes into nowhere.
            try:
                link.close()
            except Exception:  # noqa: BLE001 - best effort teardown
                pass
        self.state["connected"] = False
        self.state_event()
        if notify:
            self.emit(self._session_event({"event": "disconnected", "reason": reason}))
        self._quit_soon()

    def _quit_soon(self):
        if self._quit is not None:
            GLib.timeout_add(30, self._quit_main_loop)

    def _quit_main_loop(self):
        self._quit()
        return GLib.SOURCE_REMOVE

    def close(self):
        self._cancel_reads()
        self._cancel_snapshot()
        link = self._link
        self._link = None
        if link is not None:
            try:
                link.close()
            except Exception:  # noqa: BLE001 - the process is exiting
                pass

    # --- frames -----------------------------------------------------------

    def _on_frame_threadsafe(self, frame):
        GLib.idle_add(self._handle_frame, bytes(frame))

    def _handle_frame(self, frame):
        if self._finished:
            return GLib.SOURCE_REMOVE
        opcode = command_id(frame)
        changed = False

        if opcode in (REPLY_BATTERY, REPLY_BATTERY_PUSH):
            if self._model == MODEL_B172:
                changed = self._apply_earbud_batteries(parse_batteries(frame))
            else:
                battery = parse_battery(frame)
                self.state["battery"] = battery
                changed = True
        elif opcode in (REPLY_ANC, REPLY_ANC_PUSH):
            mode = parse_anc(frame)
            if mode is not None:
                self.state["anc"] = mode
                changed = True
        elif opcode in (REPLY_EQ, REPLY_EQ_ALT, REPLY_LISTENING_MODE):
            preset = parse_eq_preset(frame)
            if preset is not None:
                self.state["eq"]["preset"] = preset
                changed = True
        elif opcode == REPLY_FIRMWARE:
            firmware = parse_firmware(frame)
            if firmware is not None:
                self.state["firmware"] = firmware
                changed = True
        elif opcode == REPLY_IN_EAR:
            value = parse_in_ear(frame)
            if value is not None:
                self.state["inEar"] = value
                changed = True
        elif opcode == REPLY_LATENCY:
            value = parse_latency(frame)
            if value is not None:
                self.state["latency"] = value
                changed = True
        elif opcode == REPLY_GESTURES:
            gestures = parse_gestures(frame, self._model)
            if gestures is not None:
                self.state["gestures"] = gestures
                changed = True
        elif opcode == REPLY_ADVANCED_STATUS:
            # The only owner of the advanced flag; preset replies never move it.
            value = parse_advanced_status(frame)
            if value is not None:
                self.state["eq"]["advanced"] = value
                changed = True
        elif opcode == REPLY_ADVANCED_BANDS:
            bands = parse_advanced_bands(frame)
            if bands is not None:
                self.state["advanced"] = bands
                changed = True
        elif opcode == REPLY_BASS:
            bass = parse_bass(frame)
            if bass is not None:
                self.state["bass"] = bass
                changed = True
        elif opcode == REPLY_SPATIAL:
            mode = parse_spatial(frame)
            if mode is not None:
                self.state["spatial"] = mode
                changed = True
        elif opcode == REPLY_CODEC:
            codec = parse_codec(frame)
            if codec is not None:
                self.state["codec"] = codec
                changed = True
        elif opcode == REPLY_PERSONAL_SOUND:
            value = parse_personal_sound(frame)
            if value is not None:
                self.state["personalSound"] = value
                changed = True
        elif opcode == REPLY_CUSTOM_EQ:
            custom = decode_custom_eq(frame)
            if custom is not None:
                self.state["eq"]["custom"] = custom
                changed = True

        if changed:
            self.state_event()
            answered = SNAPSHOT_REPLIES.get(opcode)
            if answered is not None:
                self._read_pending.discard(answered)
                if not self._read_pending:
                    # Also stops a refresh's retry timer, which has no snapshot.
                    self._cancel_reads()
                if self._snapshot_pending:
                    self._snapshot_pending.discard(answered)
                    if not self._snapshot_pending:
                        self._complete_snapshot()
        return GLib.SOURCE_REMOVE

    # --- commands ---------------------------------------------------------

    def handle(self, command):
        ident = command.get("id")
        name = command.get("cmd")
        try:
            if name == "connect":
                self.connect(ident, str(command.get("address") or ""), command.get("model"))
            elif name == "disconnect":
                self.disconnect()
            elif name == "refresh":
                self.refresh(ident)
            elif name == "set":
                self.set_value(ident, command.get("key"), command.get("value"))
            else:
                self.fail(ident, "invalid", f"Unknown command: {name}")
        except CommandRefused as refusal:
            self.fail(ident, refusal.code, str(refusal))
        except ProtocolError as error:
            self.fail(ident, "invalid", str(error))
        except LinkGone as error:
            self.fail(ident, "link", str(error))
            self._finish(str(error), notify=True)
        except Exception as error:  # noqa: BLE001 - never die on one command
            self.fail(ident, "internal", str(error))

    def _apply_earbud_batteries(self, entries):
        """Merge left/right/case battery entries and refresh the summary."""
        batteries = self.state.setdefault("batteries", {
            "left": {"level": None, "charging": False},
            "right": {"level": None, "charging": False},
            "case": {"level": None, "charging": False},
        })
        if not entries:
            return False
        for role in ("left", "right", "case"):
            if role in entries:
                batteries[role] = entries[role]
        levels = [
            (batteries[role]["level"], role)
            for role in ("left", "right")
            if batteries.get(role, {}).get("level") is not None
        ]
        if levels:
            _, lowest = min(levels)
            self.state["battery"] = dict(batteries[lowest])
        return True

    def _require_connected(self):
        if not self.state["connected"]:
            raise CommandRefused("not_connected", "The headphones are not connected")

    def set_value(self, ident, key, value):
        self._require_connected()
        handlers = {
            "anc": self._set_anc,
            "eq": self._set_eq,
            "custom_eq": self._set_custom_eq,
            "advanced": self._set_advanced,
            "advanced_band": self._set_advanced_band,
            "bass": self._set_bass,
            "spatial": self._set_spatial,
            "personal_sound": self._set_personal_sound,
            "in_ear": self._set_in_ear,
            "latency": self._set_latency,
            "gesture": self._set_gesture,
        }
        handler = handlers.get(key)
        if handler is None:
            raise ProtocolError(f"Unknown setting: {key}")

        self._mock_queue = []
        handler(value)
        self.ack(ident)
        if self.mock and self._mock_queue:
            queued = self._mock_queue
            self._mock_queue = []
            for opcode, payload in queued:
                self._apply_mock(opcode, payload)
            self.state_event()

    @staticmethod
    def _as_bool(value):
        if not isinstance(value, bool):
            raise ProtocolError("Expected true or false")
        return value

    def _set_anc(self, mode):
        if mode not in ANC_STRENGTHS and mode != "off" and mode != "transparency":
            raise ProtocolError("Unknown noise control mode")
        self._write(OP_WRITE_ANC, encode_anc(mode))
        self._confirm(OP_ANC)

    def _set_eq(self, value):
        if not isinstance(value, dict):
            raise ProtocolError("EQ preset must be an object")
        try:
            preset = int(value.get("preset"))
        except (TypeError, ValueError):
            raise ProtocolError("Unknown EQ preset")
        if self._model == MODEL_B172:
            if preset not in EQ_PRESETS_BUDS:
                raise ProtocolError("Unknown EQ preset")
            if self.state["spatial"] != "off":
                raise CommandRefused(
                    "spatial_on",
                    "Spatial audio is on. Turn it off to change the EQ preset.",
                )
            # CMF Buds Pro 2 uses the listening-mode preset command; preset 6
            # is Custom and has no separate Advanced state.
            self._write(OP_WRITE_LISTENING_MODE, encode_eq_preset(preset, EQ_PRESETS_BUDS))
            self._confirm(OP_CUSTOM_EQ)
            self._confirm(OP_LISTENING_MODE, delay=CONFIRM_DELAY_MS + 120)
            return

        if preset not in EQ_PRESETS:
            raise ProtocolError("Unknown EQ preset")
        if preset == EQ_PRESET_ADVANCED:
            raise ProtocolError("Advanced is enabled through its own toggle")
        if self.state["spatial"] != "off":
            raise CommandRefused(
                "spatial_on",
                "Spatial audio is on. Turn it off to change the EQ preset.",
            )
        # Advanced off first, always: the device ignores preset writes while
        # the parametric profile owns the EQ.
        self._write(OP_WRITE_ADVANCED, encode_advanced_status(False))
        self._write(OP_WRITE_EQ, encode_eq_preset(preset))
        self._confirm(OP_CUSTOM_EQ)
        self._confirm(OP_ADVANCED_STATUS, delay=CONFIRM_DELAY_MS + 60)
        self._confirm(OP_EQ, delay=CONFIRM_DELAY_MS + 120)

    def _set_custom_eq(self, value):
        if not isinstance(value, dict):
            raise ProtocolError("Custom EQ must be an object")
        try:
            bass = float(value.get("bass", 0.0))
            mid = float(value.get("mid", 0.0))
            treble = float(value.get("treble", 0.0))
        except (TypeError, ValueError):
            raise ProtocolError("Custom EQ values must be numbers")
        if not all(math.isfinite(item) for item in (bass, mid, treble)):
            raise ProtocolError("Custom EQ values must be finite")
        self._write(OP_WRITE_CUSTOM_EQ, encode_custom_eq(bass, mid, treble, self._model))
        self._confirm(OP_CUSTOM_EQ)

    def _set_advanced(self, enabled):
        if self._model == MODEL_B172:
            raise CommandRefused("unsupported", "Advanced EQ is not available on these earbuds.")
        enabled = self._as_bool(enabled)
        if enabled and self.state["spatial"] != "off":
            raise CommandRefused(
                "spatial_on",
                "Spatial audio is on. Turn it off to use Advanced EQ.",
            )
        self._write(OP_WRITE_ADVANCED, encode_advanced_status(enabled))
        self._confirm(OP_ADVANCED_STATUS)
        if enabled:
            self._confirm(OP_ADVANCED_BANDS, b"\xff\x00", delay=CONFIRM_DELAY_MS + 120)
        else:
            # The displayed preset is only real once the device says which one
            # it fell back to.
            self._confirm(OP_EQ, delay=CONFIRM_DELAY_MS + 60)

    def _set_advanced_band(self, value):
        if self._model == MODEL_B172:
            raise CommandRefused("unsupported", "Advanced EQ is not available on these earbuds.")
        if not isinstance(value, dict):
            raise ProtocolError("Advanced band must be an object")
        try:
            index = int(value.get("index"))
            gain = float(value.get("gain"))
        except (TypeError, ValueError):
            raise ProtocolError("Advanced band needs an index and a gain")
        if not math.isfinite(gain):
            raise ProtocolError("Advanced band gain must be finite")

        advanced = self.state["advanced"]
        bands = advanced.get("bands") or []
        if not bands:
            raise CommandRefused("no_bands", "The Advanced EQ bands have not loaded yet.")
        if index < 0 or index >= len(bands):
            raise ProtocolError("Advanced band index is out of range")

        gains = [float(band["gain"]) for band in bands]
        gains[index] = max(-12.0, min(12.0, gain))

        # Never raise the device's total gain: the preamp is the negative of the
        # largest boost, and it may only become more negative.
        needed = -max(0.0, max(gains))
        total = min(float(advanced.get("total", 0.0)), needed)

        updated = [dict(band) for band in bands]
        updated[index]["gain"] = gains[index]
        self._write(
            OP_WRITE_ADVANCED_BANDS,
            encode_advanced_bands(advanced.get("profile", 0), total, updated),
        )
        self._confirm(OP_ADVANCED_BANDS, b"\xff\x00")

    def _set_bass(self, value):
        if not isinstance(value, dict):
            raise ProtocolError("Bass enhance must be an object")
        enabled = self._as_bool(value.get("enabled", False))
        try:
            level = int(value.get("level", 2))
        except (TypeError, ValueError):
            raise ProtocolError("Bass level must be a number")
        if enabled and self.state["spatial"] != "off":
            raise CommandRefused(
                "spatial_on",
                "Spatial audio is on. Turn it off to enable Bass enhance.",
            )
        if level < 1 or level > 5:
            raise ProtocolError("Bass level must be 1..5")
        self._write(OP_WRITE_BASS, encode_bass(enabled, level))
        self._confirm(OP_BASS)

    def _set_spatial(self, mode):
        modes = SPATIAL_MODES_BUDS if self._model == MODEL_B172 else SPATIAL_MODES
        if mode not in modes:
            raise ProtocolError("Unknown spatial audio mode")
        if mode != "off":
            if self.state["bass"]["enabled"]:
                raise CommandRefused(
                    "bass_on",
                    "Turn off Bass enhance before enabling Spatial audio.",
                )
            if self.state["eq"]["advanced"]:
                raise CommandRefused(
                    "advanced_on",
                    "Turn off Advanced EQ before enabling Spatial audio.",
                )
        self._write(OP_WRITE_SPATIAL, encode_spatial(mode))
        self._confirm(OP_SPATIAL)

    def _set_personal_sound(self, enabled):
        if self._model == MODEL_B172:
            raise CommandRefused("unsupported", "Personal sound is not available on these earbuds.")
        self._write(OP_WRITE_PERSONAL_SOUND, encode_personal_sound(self._as_bool(enabled)))
        self._confirm(OP_PERSONAL_SOUND)

    def _set_in_ear(self, enabled):
        self._write(OP_WRITE_IN_EAR, encode_in_ear(self._as_bool(enabled)))
        self._confirm(OP_IN_EAR)

    def _set_latency(self, enabled):
        self._write(OP_WRITE_LATENCY, encode_latency(self._as_bool(enabled)))
        self._confirm(OP_LATENCY)

    def _set_gesture(self, value):
        if not isinstance(value, dict):
            raise ProtocolError("Gesture must be an object")
        control = value.get("control")
        controls = EARBUD_GESTURE_CONTROLS if self._model == MODEL_B172 else GESTURE_CONTROLS
        if control not in controls:
            raise ProtocolError("Unknown gesture control")
        try:
            action = int(value.get("action"))
        except (TypeError, ValueError):
            raise ProtocolError("Gesture action must be a number")
        self._write(OP_WRITE_GESTURE, encode_gesture(control, action, self._model))
        self._confirm(OP_GESTURES)

    # --- mock -------------------------------------------------------------

    def _apply_mock(self, opcode, payload):
        """Apply a write locally so --mock behaves like a (willing) device."""
        if opcode == OP_WRITE_ANC:
            mode = parse_anc(build_frame(REPLY_ANC, payload, 1))
            if mode is not None:
                self.state["anc"] = mode
        elif opcode == OP_WRITE_EQ:
            preset = parse_eq_preset(build_frame(REPLY_EQ, payload, 1))
            if preset is not None:
                self.state["eq"]["preset"] = preset
        elif opcode == OP_WRITE_LISTENING_MODE:
            preset = parse_eq_preset(build_frame(REPLY_LISTENING_MODE, payload, 1))
            if preset is not None:
                self.state["eq"]["preset"] = preset
        elif opcode == OP_WRITE_ADVANCED:
            value = parse_advanced_status(build_frame(REPLY_ADVANCED_STATUS, payload, 1))
            if value is not None:
                self.state["eq"]["advanced"] = value
        elif opcode == OP_WRITE_ADVANCED_BANDS:
            bands = parse_advanced_bands(build_frame(REPLY_ADVANCED_BANDS, payload, 1))
            if bands is not None:
                self.state["advanced"] = bands
        elif opcode == OP_WRITE_BASS:
            bass = parse_bass(build_frame(REPLY_BASS, payload, 1))
            if bass is not None:
                self.state["bass"] = bass
        elif opcode == OP_WRITE_SPATIAL:
            mode = parse_spatial(build_frame(REPLY_SPATIAL, payload, 1))
            if mode is not None:
                self.state["spatial"] = mode
        elif opcode == OP_WRITE_PERSONAL_SOUND:
            value = parse_personal_sound(build_frame(REPLY_PERSONAL_SOUND, payload, 1))
            if value is not None:
                self.state["personalSound"] = value
        elif opcode == OP_WRITE_IN_EAR:
            value = parse_in_ear(build_frame(REPLY_IN_EAR, payload, 1))
            if value is not None:
                self.state["inEar"] = value
        elif opcode == OP_WRITE_LATENCY:
            value = parse_latency(build_frame(REPLY_LATENCY, payload, 1))
            if value is not None:
                self.state["latency"] = value
        elif opcode == OP_WRITE_CUSTOM_EQ:
            custom = decode_custom_eq(build_frame(REPLY_CUSTOM_EQ, payload, 1))
            if custom is not None:
                self.state["eq"]["custom"] = custom
        elif opcode == OP_WRITE_GESTURE:
            if len(payload) >= 5:
                device, button, gesture_type, action = payload[1], payload[2], payload[3], payload[4]
                if self._model == MODEL_B172:
                    for control, expected in EARBUD_GESTURE_CONTROLS.items():
                        if (device, button, gesture_type) == expected:
                            self.state["gestures"][control] = action
                            break
                else:
                    for control, (expected_button, expected_type) in GESTURE_CONTROLS.items():
                        if (button, gesture_type) == (expected_button, expected_type):
                            self.state["gestures"][control] = action
                            break


# --- process ---------------------------------------------------------------

_stdout_lock = threading.Lock()


def emit(event):
    """One JSON object per line. Logs never share this stream."""
    line = json.dumps(event, separators=(",", ":"))
    with _stdout_lock:
        try:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()
        except Exception:  # noqa: BLE001 - the shell may have gone away
            pass


def main(argv=None):
    parser = argparse.ArgumentParser(description="Nothing Headphone (1) control helper")
    parser.add_argument("--mock", action="store_true", help="run without D-Bus or Bluetooth")
    arguments = parser.parse_args(argv)

    loop = GLib.MainLoop()
    controller = Controller(emit, mock=arguments.mock, quit_callback=loop.quit)

    def on_line(line):
        line = line.strip()
        if not line:
            return GLib.SOURCE_REMOVE
        try:
            command = json.loads(line)
        except json.JSONDecodeError:
            emit({"event": "error", "id": None, "code": "invalid", "message": "Malformed command"})
            return GLib.SOURCE_REMOVE
        if not isinstance(command, dict):
            emit({"event": "error", "id": None, "code": "invalid", "message": "Malformed command"})
            return GLib.SOURCE_REMOVE
        controller.handle(command)
        return GLib.SOURCE_REMOVE

    def read_stdin():
        # A dedicated thread, not the main loop: a partial line must never block
        # D-Bus delivery (NewConnection arrives while ConnectProfile waits).
        for line in sys.stdin:
            GLib.idle_add(on_line, line)

    def stop(_signum=None, _frame=None):
        GLib.idle_add(loop.quit)

    for signum in (signal.SIGTERM, signal.SIGINT):
        _signal_add(GLib.PRIORITY_DEFAULT, signum, stop)

    threading.Thread(target=read_stdin, daemon=True).start()
    emit({"event": "ready", "mock": arguments.mock})

    try:
        loop.run()
    finally:
        controller.close()


if __name__ == "__main__":
    main()
