"""Stdlib tests for the B170 framing and payload codecs.

Run from this directory:

    python3 -m unittest discover

No gi, no D-Bus, no headphone: protocol.py is deliberately importable alone.
"""

import struct
import unittest

import protocol as p


def reply(opcode, payload, sequence=1):
    return p.build_frame(opcode, payload, sequence)


class FramingTests(unittest.TestCase):
    def test_build_header_sequence_and_crc(self):
        frame = p.build_frame(0xC007, b"", sequence=7)
        self.assertEqual(len(frame), 10)
        self.assertEqual(frame[:3], bytes([0x55, 0x60, 0x01]))
        self.assertEqual(frame[3] | (frame[4] << 8), 0xC007)
        self.assertEqual(frame[5], 0)
        self.assertEqual(frame[7], 7)
        expected = p.crc16(frame[:8])
        self.assertEqual(frame[8] | (frame[9] << 8), expected)
        # CRC-16/MODBUS of the eight header bytes, independent of this module's
        # own return value layout: recompute it longhand here.
        crc = 0xFFFF
        for byte in frame[:8]:
            crc ^= byte
            for _ in range(8):
                crc = (crc >> 1) ^ 0xA001 if crc & 1 else crc >> 1
        self.assertEqual(frame[8] | (frame[9] << 8), crc & 0xFFFF)

    def test_crc_known_vector(self):
        # CRC-16/MODBUS of "123456789" is 0x4B37.
        self.assertEqual(p.crc16(b"123456789"), 0x4B37)

    def test_sequence_wraps_and_skips_zero(self):
        sequencer = p.Sequencer()
        seen = [sequencer.next() for _ in range(252)]
        self.assertEqual(seen[0], 1)
        self.assertEqual(seen[249], 250)
        self.assertEqual(seen[250], 1)
        self.assertNotIn(0, seen)

    def test_decoder_handles_split_and_multi_frame_reads(self):
        first = p.build_frame(0x4007, b"\x01\x06\x54", sequence=1)
        second = p.build_frame(0x401E, b"\x00\x01", sequence=2)
        decoder = p.FrameDecoder()

        self.assertEqual(decoder.push(first + second), [first, second])
        self.assertEqual(decoder.buffer, b"")

        decoder = p.FrameDecoder()
        collected = []
        for byte in first:
            collected += decoder.push(bytes([byte]))
        self.assertEqual(collected, [first])

    def test_decoder_resynchronises_after_junk(self):
        frame = p.build_frame(0x4018, b"\x01", sequence=3)
        decoder = p.FrameDecoder()
        self.assertEqual(decoder.push(b"\x00\x11\x22" + frame), [frame])

    def test_decoder_rejects_absurd_payload_length(self):
        decoder = p.FrameDecoder()
        junk = bytes([0x55, 0x60, 0x01, 0x07, 0xC0, 0xFF]) + b"\x00" * 20
        self.assertEqual(decoder.push(junk), [])


class BatteryTests(unittest.TestCase):
    def test_single_id_six_level_and_charging(self):
        body = reply(0x4007, bytes([1, 6, 0x54]))
        self.assertEqual(p.parse_battery(body), {"level": 84, "charging": False})

    def test_charging_bit(self):
        body = reply(0xE001, bytes([1, 6, 0x80 | 42]))
        self.assertEqual(p.parse_battery(body), {"level": 42, "charging": True})

    def test_missing_battery(self):
        body = reply(0x4007, bytes([0]))
        self.assertEqual(p.parse_battery(body), {"level": None, "charging": False})


class ValueTests(unittest.TestCase):
    def test_anc_wire_values(self):
        for wire, name in ((5, "off"), (7, "transparency"), (3, "low"), (1, "high"), (2, "mid"), (4, "adaptive")):
            frame = reply(0x401E, bytes([0x00, wire]))
            self.assertEqual(p.parse_anc(frame), name)
            self.assertEqual(p.encode_anc(name), bytes([0x01, wire, 0x00]))

    def test_eq_preset_reply_forms(self):
        for opcode in (0x401F, 0x4030):
            self.assertEqual(p.parse_eq_preset(reply(opcode, bytes([3]))), 3)

    def test_firmware_length_prefixed_ascii(self):
        frame = reply(0x4042, b"2.1.0")
        self.assertEqual(p.parse_firmware(frame), "2.1.0")

    def test_in_ear_uses_payload_index_two(self):
        frame = reply(0x400E, bytes([1, 1, 1]))
        self.assertTrue(p.parse_in_ear(frame))
        frame = reply(0x400E, bytes([1, 1, 0]))
        self.assertFalse(p.parse_in_ear(frame))
        self.assertEqual(p.encode_in_ear(True), bytes([1, 1, 1]))

    def test_latency_is_one_on_two_off(self):
        self.assertTrue(p.parse_latency(reply(0x4041, bytes([1]))))
        self.assertFalse(p.parse_latency(reply(0x4041, bytes([2]))))
        self.assertEqual(p.encode_latency(True), bytes([1, 0]))
        self.assertEqual(p.encode_latency(False), bytes([2, 0]))

    def test_bass_level_is_half_db_byte(self):
        frame = reply(0x404E, bytes([1, 6]))
        self.assertEqual(p.parse_bass(frame), {"enabled": True, "level": 3})
        self.assertEqual(p.encode_bass(True, 3), bytes([1, 6]))

    def test_spatial_modes(self):
        self.assertEqual(p.parse_spatial(reply(0x404F, bytes([0, 0]))), "off")
        self.assertEqual(p.parse_spatial(reply(0x404F, bytes([1, 0]))), "fixed")
        self.assertEqual(p.parse_spatial(reply(0x404F, bytes([1, 1]))), "head")
        self.assertEqual(p.encode_spatial("head"), bytes([1, 1]))
        self.assertEqual(p.encode_spatial("fixed"), bytes([1, 0]))
        self.assertEqual(p.encode_spatial("off"), bytes([0, 0]))

    def test_codec_and_personal_sound(self):
        self.assertEqual(p.parse_codec(reply(0x4029, bytes([0]))), "AAC")
        self.assertEqual(p.parse_codec(reply(0x4029, bytes([2]))), "LDAC")
        self.assertTrue(p.parse_personal_sound(reply(0x405A, bytes([1]))))
        self.assertEqual(p.encode_personal_sound(False), bytes([0]))

    def test_gestures_split_by_control(self):
        payload = bytes([
            3,
            6, 10, 1, 10,   # single -> Noise control
            6, 10, 7, 11,   # hold -> Voice assistant
            6, 1, 7, 20,    # roller -> ANC + Off
        ])
        frame = reply(0x4018, payload)
        self.assertEqual(
            p.parse_gestures(frame),
            {"single": 10, "hold": 11, "roller": 20},
        )
        self.assertEqual(p.encode_gesture("single", 10), bytes([1, 6, 10, 1, 10]))
        self.assertEqual(p.encode_gesture("hold", 11), bytes([1, 6, 10, 7, 11]))
        self.assertEqual(p.encode_gesture("roller", 20), bytes([1, 6, 1, 7, 20]))
        with self.assertRaises(p.ProtocolError):
            p.encode_gesture("roller", 27)


class AdvancedBandsTests(unittest.TestCase):
    def test_round_trip(self):
        bands = [
            {"type": 0, "gain": -1.5, "frequency": 32.0, "quality": 1.4},
            {"type": 1, "gain": 2.5, "frequency": 1000.0, "quality": 0.7},
        ]
        payload = p.encode_advanced_bands(2, -2.5, bands)
        parsed = p.parse_advanced_bands(reply(0x404D, payload))
        self.assertEqual(parsed["profile"], 2)
        self.assertAlmostEqual(parsed["total"], -2.5, places=5)
        self.assertEqual(len(parsed["bands"]), 2)
        for expected, actual in zip(bands, parsed["bands"]):
            self.assertEqual(actual["type"], expected["type"])
            self.assertAlmostEqual(actual["gain"], expected["gain"], places=5)
            self.assertAlmostEqual(actual["frequency"], expected["frequency"], places=3)
            self.assertAlmostEqual(actual["quality"], expected["quality"], places=5)

    def test_rejects_bad_counts_and_values(self):
        payload = bytearray(p.encode_advanced_bands(0, 0.0, [{"type": 0, "gain": 0.0, "frequency": 100.0, "quality": 1.0}]))
        self.assertIsNotNone(p.parse_advanced_bands(reply(0x404D, bytes(payload))))

        zero_count = bytearray(payload)
        zero_count[1] = 0
        self.assertIsNone(p.parse_advanced_bands(reply(0x404D, bytes(zero_count))))

        too_many = bytearray(payload)
        too_many[1] = 9
        self.assertIsNone(p.parse_advanced_bands(reply(0x404D, bytes(too_many))))

        nan_gain = bytearray(payload)
        struct.pack_into("<f", nan_gain, 7, float("nan"))
        self.assertIsNone(p.parse_advanced_bands(reply(0x404D, bytes(nan_gain))))

        zero_frequency = bytearray(payload)
        struct.pack_into("<f", zero_frequency, 11, 0.0)
        self.assertIsNone(p.parse_advanced_bands(reply(0x404D, bytes(zero_frequency))))


class CustomEQTests(unittest.TestCase):
    def test_captured_frame_distinguishes_bands(self):
        """Bass +2, mid -1, treble +3, built by hand from the wire layout.

        Encoding is big-endian float32 with the bytes reversed, and the raw
        reply order is mid, treble, bass at payload offsets 6, 19 and 32.
        A swapped decode mapping fails here.
        """
        payload = bytearray(p.CUSTOM_EQ_TEMPLATE)
        # total gain
        payload[2:6] = p.format_float_for_eq(-3.0, total=True)

        def wire(value):
            packed = bytearray(struct.pack(">f", value))
            packed.reverse()
            return bytes(packed)

        payload[6:10] = wire(-1.0)     # mid
        payload[19:23] = wire(3.0)     # treble
        payload[32:36] = wire(2.0)     # bass

        frame = reply(0x4044, bytes(payload))
        decoded = p.decode_custom_eq(frame)
        self.assertAlmostEqual(decoded["bass"], 2.0, places=5)
        self.assertAlmostEqual(decoded["mid"], -1.0, places=5)
        self.assertAlmostEqual(decoded["treble"], 3.0, places=5)

    def test_encode_puts_each_band_at_its_wire_offset(self):
        payload = p.encode_custom_eq(bass=2.0, mid=-1.0, treble=3.0)
        self.assertEqual(len(payload), 53)
        self.assertAlmostEqual(p.read_float_for_eq(payload[6:10]), -1.0, places=5)
        self.assertAlmostEqual(p.read_float_for_eq(payload[19:23]), 3.0, places=5)
        self.assertAlmostEqual(p.read_float_for_eq(payload[32:36]), 2.0, places=5)
        # Preamp is the negative of the largest boost.
        self.assertAlmostEqual(p.read_float_for_eq(payload[1:5]), -3.0, places=5)

    def test_preamp_special_form_for_non_negative(self):
        self.assertEqual(p.format_float_for_eq(0.0, total=True), bytes([0, 0, 0, 0x80]))
        self.assertEqual(p.format_float_for_eq(2.0, total=True), bytes([0, 0, 0, 0x80]))

    def test_encode_decode_round_trip(self):
        payload = p.encode_custom_eq(bass=-6.0, mid=0.0, treble=6.0)
        frame = reply(0x4044, payload)
        decoded = p.decode_custom_eq(frame)
        self.assertAlmostEqual(decoded["bass"], -6.0, places=5)
        self.assertAlmostEqual(decoded["mid"], 0.0, places=5)
        self.assertAlmostEqual(decoded["treble"], 6.0, places=5)


class TemplateTests(unittest.TestCase):
    def test_template_shape(self):
        self.assertEqual(len(p.CUSTOM_EQ_TEMPLATE), 53)
        self.assertEqual(p.CUSTOM_EQ_TEMPLATE[0], 0x03)
        self.assertEqual(p.CUSTOM_EQ_TEMPLATE[5], 0x01)


class BudsTests(unittest.TestCase):
    """CMF Buds Pro 2 (B172) codecs."""

    def test_earbud_batteries_left_right_case(self):
        body = reply(0x4007, bytes([3, 2, 0x54, 3, 0x80 | 42, 4, 70]))
        self.assertEqual(p.parse_batteries(body), {
            "left": {"level": 84, "charging": False},
            "right": {"level": 42, "charging": True},
            "case": {"level": 70, "charging": False},
        })

    def test_partial_battery_frame(self):
        body = reply(0xE001, bytes([1, 4, 0x80 | 20]))
        self.assertEqual(p.parse_batteries(body), {"case": {"level": 20, "charging": True}})

    def test_listening_mode_presets(self):
        for preset in (0, 1, 2, 3, 4, 5, 6):
            self.assertEqual(p.encode_eq_preset(preset, p.EQ_PRESETS_BUDS), bytes([preset, 0]))
        with self.assertRaises(p.ProtocolError):
            p.encode_eq_preset(7, p.EQ_PRESETS_BUDS)
        self.assertEqual(p.parse_eq_preset(reply(0x4050, bytes([4]))), 4)

    def test_custom_eq_template_has_6900_high_shelf(self):
        payload = p.CUSTOM_EQ_TEMPLATE_BUDS
        self.assertEqual(len(payload), 53)
        self.assertEqual(payload[5], 0x01)
        self.assertEqual(struct.unpack_from("<f", payload, 10)[0], 980.0)
        self.assertAlmostEqual(struct.unpack_from("<f", payload, 14)[0], 0.7, places=5)
        self.assertEqual(payload[18], 0x02)
        self.assertEqual(struct.unpack_from("<f", payload, 23)[0], 6900.0)
        self.assertAlmostEqual(struct.unpack_from("<f", payload, 27)[0], 1.0, places=5)
        self.assertEqual(payload[31], 0x00)
        self.assertEqual(struct.unpack_from("<f", payload, 36)[0], 140.0)
        self.assertAlmostEqual(struct.unpack_from("<f", payload, 40)[0], 0.8, places=5)

    def test_custom_eq_golden_frame_for_buds(self):
        payload = p.encode_custom_eq(3.0, 0.0, -3.0, p.MODEL_B172)
        self.assertEqual(
            payload.hex(),
            "03000040c00100000000000075443333333f02000040c000a0d745"
            "0000803f000000404000000c43cdcc4c3f000000000000000000",
        )
        decoded = p.decode_custom_eq(reply(0x4044, payload))
        self.assertAlmostEqual(decoded["bass"], 3.0, places=5)
        self.assertAlmostEqual(decoded["mid"], 0.0, places=5)
        self.assertAlmostEqual(decoded["treble"], -3.0, places=5)

    def test_earbud_gesture_round_trip(self):
        payload = bytes([
            2,
            2, 1, 2, 9,   # left double tap -> Skip forward
            3, 1, 9, 18,  # right double tap and hold -> Volume up
        ])
        parsed = p.parse_gestures(reply(0x4018, payload), p.MODEL_B172)
        self.assertEqual(parsed["left_double"], 9)
        self.assertEqual(parsed["right_hold2"], 18)
        self.assertIsNone(parsed["left_triple"])
        self.assertEqual(p.encode_gesture("left_double", 9, p.MODEL_B172), bytes([1, 2, 1, 2, 9]))
        self.assertEqual(p.encode_gesture("right_hold2", 18, p.MODEL_B172), bytes([1, 3, 1, 9, 18]))
        with self.assertRaises(p.ProtocolError):
            p.encode_gesture("left_double", 18, p.MODEL_B172)
        with self.assertRaises(p.ProtocolError):
            p.encode_gesture("roller", 10, p.MODEL_B172)

    def test_normalize_model(self):
        self.assertEqual(p.normalize_model("B172"), p.MODEL_B172)
        self.assertEqual(p.normalize_model("CMF Buds Pro 2"), p.MODEL_B172)
        self.assertEqual(p.normalize_model("B170"), p.MODEL_B170)
        self.assertEqual(p.normalize_model("Nothing Headphone (1)"), p.MODEL_B170)
        self.assertEqual(p.normalize_model(None), p.MODEL_B170)


if __name__ == "__main__":
    unittest.main()
