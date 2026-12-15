"""Framing and payload codecs for the Nothing / CMF control channel.

Shared by Nothing Headphone (1) (B170) and CMF Buds Pro 2 (B172). This module
deliberately imports nothing from gi or D-Bus: the unit tests import it on
machines with no BlueZ, and a parse bug must be reproducible without the
device.

The wire format is a byte stream of frames:

    55 60 01 <op lo> <op hi> <payload len> 00 <sequence> <payload...> <crc lo> <crc hi>

CRC is CRC-16/MODBUS over the eight byte header plus the payload, written
little endian. Read payloads as ``frame[8:-2]``; all offsets in the B170 map are
full-frame indices.
"""

from __future__ import annotations

import math
import struct

HEADER = 8
CRC_SIZE = 2
MAX_PAYLOAD = 4096
MAX_BUFFER = 64 * 1024
MAX_SEQUENCE = 250

PREAMBLE = (0x55, 0x60)

# Model ids and the names the shell may send in the connect command.
MODEL_B170 = "B170"
MODEL_B172 = "B172"
MODEL_ALIASES = {
    "b170": MODEL_B170,
    "nothing headphone": MODEL_B170,
    "nothing headphone (1)": MODEL_B170,
    "nothing_headphone_1": MODEL_B170,
    "b172": MODEL_B172,
    "cmf buds pro 2": MODEL_B172,
    "cmf_buds_pro_2": MODEL_B172,
}


def normalize_model(value) -> str:
    """Map a device name or model id to a known model; default B170."""
    if isinstance(value, str):
        return MODEL_ALIASES.get(value.strip().lower(), MODEL_B170)
    return MODEL_B170


# Requests (reads).
OP_BATTERY = 0xC007
OP_IN_EAR = 0xC00E
OP_GESTURES = 0xC018
OP_ANC = 0xC01E
OP_EQ = 0xC01F
OP_CODEC = 0xC029
OP_LATENCY = 0xC041
OP_FIRMWARE = 0xC042
OP_CUSTOM_EQ = 0xC044
OP_ADVANCED_STATUS = 0xC04C
OP_ADVANCED_BANDS = 0xC04D
OP_BASS = 0xC04E
OP_SPATIAL = 0xC04F
OP_LISTENING_MODE = 0xC050
OP_PERSONAL_SOUND = 0xC05A

# Writes.
OP_WRITE_GESTURE = 0xF003
OP_WRITE_IN_EAR = 0xF004
OP_WRITE_ANC = 0xF00F
OP_WRITE_EQ = 0xF010
OP_WRITE_LATENCY = 0xF040
OP_WRITE_CUSTOM_EQ = 0xF041
OP_WRITE_ADVANCED = 0xF04F
OP_WRITE_ADVANCED_BANDS = 0xF050
OP_WRITE_BASS = 0xF051
OP_WRITE_SPATIAL = 0xF052
OP_WRITE_PERSONAL_SOUND = 0xF05C
OP_WRITE_LISTENING_MODE = 0xF01D

# Replies and unsolicited pushes. Dispatch by these, never by the request op.
REPLY_BATTERY = 0x4007
REPLY_BATTERY_PUSH = 0xE001
REPLY_ANC = 0x401E
REPLY_ANC_PUSH = 0xE003
REPLY_EQ = 0x401F
REPLY_EQ_ALT = 0x4030
REPLY_CODEC = 0x4029
REPLY_FIRMWARE = 0x4042
REPLY_CUSTOM_EQ = 0x4044
REPLY_ADVANCED_STATUS = 0x404C
REPLY_ADVANCED_BANDS = 0x404D
REPLY_BASS = 0x404E
REPLY_SPATIAL = 0x404F
REPLY_LISTENING_MODE = 0x4050
REPLY_PERSONAL_SOUND = 0x405A
REPLY_GESTURES = 0x4018
REPLY_IN_EAR = 0x400E
REPLY_LATENCY = 0x4041

BATTERY_ID_LEFT = 2
BATTERY_ID_RIGHT = 3
BATTERY_ID_CASE = 4
BATTERY_ID_SINGLE = 6
BATTERY_LEVEL_MASK = 0x7F
BATTERY_CHARGING_MASK = 0x80
BATTERY_ROLES = {
    BATTERY_ID_LEFT: "left",
    BATTERY_ID_RIGHT: "right",
    BATTERY_ID_CASE: "case",
    BATTERY_ID_SINGLE: "single",
}

# ANC is a wire enum, not an ordinal: 5 off, 7 transparency, 3 low, 1 high,
# 2 mid, 4 adaptive. Anything else is a firmware we do not understand and is
# left out rather than guessed at.
ANC_FROM_WIRE = {
    5: "off",
    7: "transparency",
    3: "low",
    1: "high",
    2: "mid",
    4: "adaptive",
}
ANC_TO_WIRE = {name: wire for wire, name in ANC_FROM_WIRE.items()}
ANC_STRENGTHS = ("low", "high", "mid", "adaptive")

EQ_PRESETS = (0, 1, 2, 3, 5)
EQ_PRESET_ADVANCED = 6

# CMF Buds Pro 2 uses the listening-mode commands with its own presets instead
# of the earbud EQ pair: 0 Dirac Opteo, 1 Rock, 2 Electronic, 3 Pop,
# 4 Enhance vocals, 5 Classical, 6 Custom. There is no Advanced EQ.
EQ_PRESETS_BUDS = (0, 1, 2, 3, 4, 5, 6)
EQ_CUSTOM_PRESET_B170 = 5
EQ_CUSTOM_PRESET_BUDS = 6

SPATIAL_MODES = ("off", "fixed", "head")
SPATIAL_MODES_BUDS = ("off", "fixed")

# General gesture actions, then the roller-only subset. Noise control is 10 in
# both; the roller codes 20..22 are combinations the app offers there.
GESTURE_ACTIONS = (
    (1, "No action"),
    (11, "Voice assistant"),
    (10, "Noise control"),
    (27, "Spatial audio"),
    (29, "Mic on/off"),
)
ROLLER_ACTIONS = (
    (1, "No action"),
    (10, "Noise control"),
    (20, "ANC + Off"),
    (21, "Transparency + Off"),
    (22, "Transparency + ANC"),
)
GESTURE_CONTROLS = {
    # control: (button, type)
    "single": (10, 1),
    "hold": (10, 7),
    "roller": (1, 7),
}
GESTURE_DEVICE_B170 = 6

# CMF Buds Pro 2 sends tap gestures per earbud: device 2 = left, 3 = right,
# button 1, gesture type 2 double tap, 3 triple tap, 7 tap and hold, 9 double
# tap and hold. Each gesture has its own action list.
EARBUD_GESTURE_SIDES = {"left": 2, "right": 3}
EARBUD_GESTURE_BUTTON = 1
EARBUD_GESTURE_TYPES = {"double": 2, "triple": 3, "hold": 7, "hold2": 9}
EARBUD_GESTURE_ACTIONS = {
    "double": (
        (2, "Play/Pause"),
        (8, "Skip back"),
        (9, "Skip forward"),
        (11, "Voice assistant"),
        (1, "No action"),
    ),
    "triple": (
        (8, "Skip back"),
        (9, "Skip forward"),
        (11, "Voice assistant"),
        (1, "No action"),
    ),
    "hold": (
        (10, "Noise control"),
        (11, "Voice assistant"),
        (1, "No action"),
    ),
    "hold2": (
        (18, "Volume up"),
        (19, "Volume down"),
        (11, "Voice assistant"),
        (1, "No action"),
    ),
}
EARBUD_GESTURE_CONTROLS = {
    f"{side}_{kind}": (device, EARBUD_GESTURE_BUTTON, gesture_type)
    for side, device in EARBUD_GESTURE_SIDES.items()
    for kind, gesture_type in EARBUD_GESTURE_TYPES.items()
}

# The 3-band custom EQ payload. Preamp bytes 1..4; band floats at 6..9, 19..22
# and 32..35, in wire order mid, treble, bass.
CUSTOM_EQ_TEMPLATE = bytes([
    0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x75, 0x44, 0xc3, 0xf5, 0x28, 0x3f, 0x02, 0x00, 0x00, 0x00,
    0x00, 0x00, 0xc0, 0x5a, 0x45, 0x00, 0x00, 0x80, 0x3f, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x0c, 0x43, 0xcd, 0xcc, 0x4c, 0x3f,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
])


def _custom_eq_template(q_peak, freq_high, q_high):
    """53-byte 0xF041 template: count, preamp, then three 13-byte bands.

    Band order is mid (peak 980 Hz), treble (high shelf) and bass (low shelf
    140 Hz); the gain slot of every band is left zero for the caller to fill.
    """
    payload = bytearray(53)
    payload[0] = 0x03
    bands = (
        (5, 0x01, 980.0, q_peak),
        (18, 0x02, freq_high, q_high),
        (31, 0x00, 140.0, 0.8),
    )
    for offset, filter_type, frequency, q in bands:
        payload[offset] = filter_type
        struct.pack_into("<f", payload, offset + 5, frequency)
        struct.pack_into("<f", payload, offset + 9, q)
    return bytes(payload)


# CMF Buds Pro 2: same template shape, peak Q 0.7 and a 6900 Hz high shelf.
CUSTOM_EQ_TEMPLATE_BUDS = _custom_eq_template(0.7, 6900.0, 1.0)


class ProtocolError(ValueError):
    """A payload the device should never have sent."""


def crc16(data: bytes) -> int:
    """CRC-16/MODBUS."""
    crc = 0xFFFF
    for byte in data:
        crc ^= byte
        for _ in range(8):
            crc = (crc >> 1) ^ 0xA001 if crc & 1 else crc >> 1
    return crc & 0xFFFF


class Sequencer:
    """Sequence ids 1..250, wrapping. The firmware ignores larger ids."""

    def __init__(self, value: int = 0):
        self._value = value

    def next(self) -> int:
        self._value += 1
        if self._value > MAX_SEQUENCE:
            self._value = 1
        return self._value

    @property
    def value(self) -> int:
        return self._value


def build_frame(command: int, payload: bytes = b"", sequence: int = 1) -> bytes:
    payload = bytes(payload)
    if len(payload) > MAX_PAYLOAD:
        raise ProtocolError("payload is too long")
    frame = bytearray(HEADER + len(payload) + CRC_SIZE)
    frame[0] = 0x55
    frame[1] = 0x60
    frame[2] = 0x01
    frame[3] = command & 0xFF
    frame[4] = (command >> 8) & 0xFF
    frame[5] = len(payload) & 0xFF
    frame[6] = 0x00
    frame[7] = sequence & 0xFF
    frame[HEADER:HEADER + len(payload)] = payload
    crc = crc16(bytes(frame[:HEADER + len(payload)]))
    frame[HEADER + len(payload)] = crc & 0xFF
    frame[HEADER + len(payload) + 1] = (crc >> 8) & 0xFF
    return bytes(frame)


class FrameDecoder:
    """Buffers a stream and yields whole frames in order.

    One read can contain several frames, half a frame, or a frame split across
    reads. Resynchronises on ``55 60`` after a lost byte.
    """

    def __init__(self):
        self.buffer = b""

    def push(self, chunk: bytes) -> list[bytes]:
        if not chunk:
            return []
        data = self.buffer + bytes(chunk)
        frames: list[bytes] = []
        offset = 0
        while len(data) - offset >= 2:
            if data[offset] != PREAMBLE[0] or data[offset + 1] != PREAMBLE[1]:
                offset += 1
                continue
            if len(data) - offset < HEADER:
                break
            payload_length = data[offset + 5]
            if payload_length > MAX_PAYLOAD:
                offset += 2
                continue
            total = HEADER + payload_length + CRC_SIZE
            if len(data) - offset < total:
                break
            frames.append(data[offset:offset + total])
            offset += total
        rest = data[offset:]
        if len(rest) > MAX_BUFFER:
            rest = rest[-HEADER:]
        self.buffer = rest
        return frames


def command_id(frame: bytes) -> int:
    if len(frame) < 5:
        return 0
    return frame[3] | (frame[4] << 8)


def payload_of(frame: bytes) -> bytes:
    if len(frame) < HEADER + CRC_SIZE:
        return b""
    return bytes(frame[HEADER:len(frame) - CRC_SIZE])


# --- battery ---------------------------------------------------------------

def parse_battery(frame: bytes) -> dict:
    """`frame[8]` is the entry count, then id/level pairs.

    B170 reports a single battery with id 6: level is the low seven bits,
    charging the high bit.
    """
    result = {"level": None, "charging": False}
    if len(frame) < 10:
        return result
    count = frame[8]
    for index in range(min(count, 16)):
        base = 9 + index * 2
        if len(frame) <= base + 1:
            break
        if frame[base] != BATTERY_ID_SINGLE:
            continue
        raw = frame[base + 1]
        result["level"] = raw & BATTERY_LEVEL_MASK
        result["charging"] = bool(raw & BATTERY_CHARGING_MASK)
    return result


def parse_batteries(frame: bytes) -> dict:
    """Every battery entry the frame carries, keyed by role.

    B172 (earbuds with a case) reports three entries: left 2, right 3 and case
    4. One frame can carry any subset, so callers merge the result.
    """
    result = {}
    if len(frame) < 10:
        return result
    count = frame[8]
    for index in range(min(count, 16)):
        base = 9 + index * 2
        if len(frame) <= base + 1:
            break
        role = BATTERY_ROLES.get(frame[base])
        if role is None:
            continue
        raw = frame[base + 1]
        result[role] = {
            "level": raw & BATTERY_LEVEL_MASK,
            "charging": bool(raw & BATTERY_CHARGING_MASK),
        }
    return result


# --- noise control ---------------------------------------------------------

def parse_anc(frame: bytes) -> str | None:
    if len(frame) < 10:
        return None
    return ANC_FROM_WIRE.get(frame[9])


def encode_anc(mode: str) -> bytes:
    if mode not in ANC_TO_WIRE:
        raise ProtocolError("unknown noise control mode")
    return bytes([0x01, ANC_TO_WIRE[mode], 0x00])


# --- EQ --------------------------------------------------------------------

def parse_eq_preset(frame: bytes) -> int | None:
    if len(frame) < 9:
        return None
    return frame[8]


def encode_eq_preset(preset: int, presets=EQ_PRESETS) -> bytes:
    if preset not in presets:
        raise ProtocolError("unknown EQ preset")
    return bytes([preset & 0xFF, 0x00])


# --- advanced EQ -----------------------------------------------------------

def parse_advanced_status(frame: bytes) -> bool | None:
    if len(frame) < 9:
        return None
    return frame[8] == 1


def encode_advanced_status(enabled: bool) -> bytes:
    return bytes([0x01 if enabled else 0x00, 0x00])


def parse_advanced_bands(frame: bytes) -> dict | None:
    """profile:u8, count:u8, totalGain:f32LE, count × 13-byte bands."""
    payload = payload_of(frame)
    if len(payload) < 6:
        return None
    profile = payload[0]
    count = payload[1]
    if count < 1 or count > 8:
        return None
    if len(payload) < 6 + count * 13:
        return None
    total = struct.unpack_from("<f", payload, 2)[0]
    if not math.isfinite(total):
        return None
    bands = []
    for index in range(count):
        offset = 6 + index * 13
        gain, frequency, quality = struct.unpack_from("<fff", payload, offset + 1)
        # A firmware with a different layout must not paint NaN sliders.
        if not all(math.isfinite(value) for value in (gain, frequency, quality)):
            return None
        if frequency <= 0:
            return None
        bands.append({
            "type": payload[offset],
            "gain": gain,
            "frequency": frequency,
            "quality": quality,
        })
    return {"profile": profile, "total": total, "bands": bands}


def encode_advanced_bands(profile: int, total: float, bands: list[dict]) -> bytes:
    if not bands or len(bands) > 8:
        raise ProtocolError("advanced EQ needs 1..8 bands")
    payload = bytearray(6 + len(bands) * 13)
    payload[0] = profile & 0xFF
    payload[1] = len(bands)
    struct.pack_into("<f", payload, 2, float(total))
    for index, band in enumerate(bands):
        offset = 6 + index * 13
        payload[offset] = int(band.get("type", 0)) & 0xFF
        struct.pack_into("<f", payload, offset + 1, float(band["gain"]))
        struct.pack_into("<f", payload, offset + 5, float(band["frequency"]))
        struct.pack_into("<f", payload, offset + 9, float(band["quality"]))
    return bytes(payload)


# --- bass enhance ----------------------------------------------------------

def parse_bass(frame: bytes) -> dict | None:
    if len(frame) < 10:
        return None
    level = frame[9] // 2
    return {"enabled": frame[8] == 1, "level": max(1, min(5, level))}


def encode_bass(enabled: bool, level: int) -> bytes:
    level = max(1, min(5, int(level)))
    return bytes([0x01 if enabled else 0x00, (level * 2) & 0xFF])


# --- spatial audio ---------------------------------------------------------

def parse_spatial(frame: bytes) -> str | None:
    if len(frame) < 10:
        return None
    if frame[8] != 1:
        return "off"
    return "head" if frame[9] == 1 else "fixed"


def encode_spatial(mode: str) -> bytes:
    if mode not in SPATIAL_MODES:
        raise ProtocolError("unknown spatial audio mode")
    return bytes([0x00 if mode == "off" else 0x01, 0x01 if mode == "head" else 0x00])


# --- small read values -----------------------------------------------------

def parse_codec(frame: bytes) -> str | None:
    if len(frame) < 9:
        return None
    return {0: "AAC", 2: "LDAC"}.get(frame[8], "")


def parse_personal_sound(frame: bytes) -> bool | None:
    if len(frame) < 9:
        return None
    return frame[8] == 1


def encode_personal_sound(enabled: bool) -> bytes:
    return bytes([0x01 if enabled else 0x00])


def parse_in_ear(frame: bytes) -> bool | None:
    # Payload index 2, full-frame index 10.
    if len(frame) < 11:
        return None
    return frame[10] == 1


def encode_in_ear(enabled: bool) -> bytes:
    return bytes([0x01, 0x01, 0x01 if enabled else 0x00])


def parse_latency(frame: bytes) -> bool | None:
    if len(frame) < 9:
        return None
    return frame[8] == 1


def encode_latency(enabled: bool) -> bytes:
    return bytes([0x01 if enabled else 0x02, 0x00])


def parse_firmware(frame: bytes) -> str | None:
    if len(frame) < 8:
        return None
    length = frame[5]
    if len(frame) < 8 + length:
        return None
    return bytes(frame[8:8 + length]).decode("ascii", errors="replace").rstrip("\x00")


# --- gestures --------------------------------------------------------------

def parse_gestures(frame: bytes, model: str = MODEL_B170) -> dict | None:
    if len(frame) < 9:
        return None
    count = frame[8]
    if model == MODEL_B172:
        result = {control: None for control in EARBUD_GESTURE_CONTROLS}
        device_to_side = {code: side for side, code in EARBUD_GESTURE_SIDES.items()}
        type_to_kind = {code: kind for kind, code in EARBUD_GESTURE_TYPES.items()}
        for index in range(min(count, 32)):
            base = 9 + index * 4
            if len(frame) < base + 4:
                break
            device, button, gesture_type, action = frame[base:base + 4]
            side = device_to_side.get(device)
            kind = type_to_kind.get(gesture_type)
            if side is None or kind is None or button != EARBUD_GESTURE_BUTTON:
                continue
            result[f"{side}_{kind}"] = action
        return result

    result = {"single": None, "hold": None, "roller": None}
    for index in range(min(count, 16)):
        base = 9 + index * 4
        if len(frame) < base + 4:
            break
        device, button, gesture_type, action = frame[base:base + 4]
        if device != GESTURE_DEVICE_B170:
            continue
        if button == 10 and gesture_type == 1:
            result["single"] = action
        elif button == 10 and gesture_type == 7:
            result["hold"] = action
        elif button == 1 and gesture_type == 7:
            result["roller"] = action
    return result


def encode_gesture(control: str, action: int, model: str = MODEL_B170) -> bytes:
    if model == MODEL_B172:
        if control not in EARBUD_GESTURE_CONTROLS:
            raise ProtocolError("unknown gesture control")
        device, button, gesture_type = EARBUD_GESTURE_CONTROLS[control]
        kind = control.split("_", 1)[1]
        allowed = EARBUD_GESTURE_ACTIONS[kind]
        if int(action) not in {code for code, _ in allowed}:
            raise ProtocolError("unknown gesture action")
        return bytes([0x01, device, button, gesture_type, int(action) & 0xFF])

    if control not in GESTURE_CONTROLS:
        raise ProtocolError("unknown gesture control")
    allowed = ROLLER_ACTIONS if control == "roller" else GESTURE_ACTIONS
    if int(action) not in {code for code, _ in allowed}:
        raise ProtocolError("unknown gesture action")
    button, gesture_type = GESTURE_CONTROLS[control]
    return bytes([0x01, GESTURE_DEVICE_B170, button, gesture_type, int(action) & 0xFF])


# --- 3-band custom EQ ------------------------------------------------------

def format_float_for_eq(value: float, total: bool = False) -> bytes:
    """Big-endian float32, sign-bit fix for tiny values, then byte-reversed.

    Ported from ``formatFloatForEQ`` in the app source; do not "clean this up".
    A non-negative preamp (``total``) is the special form 00 00 00 80.
    """
    value = float(value)
    packed = bytearray(struct.pack(">f", value))
    if value != 0.0 and packed[0] == 0 and packed[1] == 0 and packed[2] == 0:
        packed[3] = (packed[3] | 0x80) & 0xFF
    packed.reverse()
    if total and value >= 0:
        return bytes([0x00, 0x00, 0x00, 0x80])
    return bytes(packed)


def read_float_for_eq(chunk: bytes) -> float:
    packed = bytearray(chunk)
    packed.reverse()
    if len(packed) == 4 and packed[0] == 0 and packed[1] == 0 and packed[2] == 0 and (packed[3] & 0x80):
        # The tiny-value marker: clear the sign bit and negate the result.
        packed[3] &= 0x7F
        return -struct.unpack(">f", bytes(packed))[0]
    return struct.unpack(">f", bytes(packed))[0]


def encode_custom_eq(bass: float, mid: float, treble: float, model: str = MODEL_B170) -> bytes:
    """53-byte 0xF041 payload. Wire order is mid, treble, bass."""
    values = [float(mid), float(treble), float(bass)]
    highest = max([0.0, *values])
    preamp = -highest
    template = CUSTOM_EQ_TEMPLATE_BUDS if model == MODEL_B172 else CUSTOM_EQ_TEMPLATE
    payload = bytearray(template)
    payload[1:5] = format_float_for_eq(preamp, total=True)
    for index, value in enumerate(values):
        offset = 6 + index * 13
        payload[offset:offset + 4] = format_float_for_eq(value, total=False)
    return bytes(payload)


def decode_custom_eq(frame: bytes) -> dict | None:
    """Raw order is mid, treble, bass; state order is bass, mid, treble."""
    raw = []
    for index in range(3):
        offset = 14 + index * 13
        chunk = frame[offset:offset + 4]
        if len(chunk) < 4:
            return None
        value = read_float_for_eq(chunk)
        if not math.isfinite(value):
            return None
        raw.append(value)
    return {"bass": raw[2], "mid": raw[0], "treble": raw[1]}
