"""Behaviour tests for the control state machine, with a fake transport.

These run without Bluetooth: the fake link records frames and the controller's
own callbacks drive the lifecycle.
"""

import unittest

import earbuds
import protocol as p
from gi.repository import GLib


class FakeLink:
    def __init__(self, address, on_frame, on_open, on_error, on_closed):
        self.address = address
        self.on_frame = on_frame
        self.on_open_callback = on_open
        self.on_error = on_error
        self.on_closed = on_closed
        self.frames = []
        self.closed = False
        self.fail_next_write = None

    def open(self):
        self.on_open_callback()

    def send(self, frame):
        if self.fail_next_write is not None:
            message = self.fail_next_write
            self.fail_next_write = None
            raise RuntimeError(message)
        self.frames.append(frame)

    def close(self):
        self.closed = True

    def opcodes(self):
        return [p.command_id(frame) for frame in self.frames]

    def frame_for(self, opcode):
        for frame in self.frames:
            if p.command_id(frame) == opcode:
                return frame
        raise AssertionError(f"no frame with opcode {opcode:#06x}")


def make_controller(mock=False):
    events = []
    links = []

    def factory(*args):
        link = FakeLink(*args)
        links.append(link)
        return link

    controller = earbuds.Controller(events.append, mock=mock, link_factory=factory)
    return controller, events, links


def only_event(events, name):
    matches = [event for event in events if event.get("event") == name]
    assert len(matches) == 1, matches
    return matches[0]


INITIAL_REPLY_FIXTURES = (
    (p.REPLY_BATTERY, bytes([1, 6, 0x50])),
    (p.REPLY_EQ, bytes([0, 0])),
    (p.REPLY_FIRMWARE, b"1.0.0"),
    (p.REPLY_IN_EAR, bytes([1, 1, 1])),
    (p.REPLY_LATENCY, bytes([1, 0])),
    (p.REPLY_GESTURES, bytes([0])),
    (p.REPLY_ANC, bytes([1, 5, 0])),
    (p.REPLY_ADVANCED_STATUS, bytes([0, 0])),
    (p.REPLY_BASS, bytes([1, 4])),
    (p.REPLY_SPATIAL, bytes([0, 0])),
    (p.REPLY_CODEC, bytes([0])),
    (p.REPLY_PERSONAL_SOUND, bytes([0])),
    (p.REPLY_CUSTOM_EQ, p.encode_custom_eq(0, 0, 0)),
    (p.REPLY_ADVANCED_BANDS, p.encode_advanced_bands(
        0, 0.0, [{"type": 0, "gain": 0.0, "frequency": 100.0, "quality": 1.0}])),
)


class LifecycleTests(unittest.TestCase):
    def test_connect_acks_after_open(self):
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        self.assertTrue(controller.state["connected"])
        self.assertEqual(only_event(events, "ack")["id"], 1)
        self.assertEqual(controller.state["address"], "AA:BB")
        self.assertFalse(links[0].closed)

    def test_second_connect_is_refused(self):
        controller, events, _ = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        controller.handle({"id": 2, "cmd": "connect", "address": "CC:DD"})
        error = [event for event in events if event.get("event") == "error"][-1]
        self.assertEqual(error["id"], 2)
        self.assertEqual(error["code"], "already_open")

    def test_set_before_connect_is_refused(self):
        controller, events, _ = make_controller()
        controller.handle({"id": 4, "cmd": "set", "key": "anc", "value": "off"})
        error = only_event(events, "error")
        self.assertEqual(error["id"], 4)
        self.assertEqual(error["code"], "not_connected")

    def test_disconnect_reports_and_closes(self):
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        controller.handle({"id": 2, "cmd": "disconnect"})
        self.assertTrue(links[0].closed)
        self.assertEqual(only_event(events, "disconnected")["reason"], "released")

    def test_retry_timer_left_pending(self):
        controller, _, _ = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        self.assertIsNotNone(controller._read_timer)
        controller.close()


class WriteOrderTests(unittest.TestCase):
    def test_preset_write_is_advanced_off_then_preset(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].frames.clear()

        controller.handle({"id": 2, "cmd": "set", "key": "eq", "value": {"preset": 1}})
        self.assertEqual(links[0].opcodes(), [p.OP_WRITE_ADVANCED, p.OP_WRITE_EQ])
        self.assertEqual(links[0].frame_for(p.OP_WRITE_ADVANCED)[8:10], bytes([0x00, 0x00]))
        self.assertEqual(links[0].frame_for(p.OP_WRITE_EQ)[8:10], bytes([0x01, 0x00]))

    def test_advanced_writes_status_then_reads_bands(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].frames.clear()

        controller.handle({"id": 2, "cmd": "set", "key": "advanced", "value": True})
        self.assertEqual(links[0].opcodes(), [p.OP_WRITE_ADVANCED])
        self.assertEqual(links[0].frames[0][8], 1)

    def test_bass_level_is_scaled_on_the_wire(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].frames.clear()
        controller.handle({"id": 2, "cmd": "set", "key": "bass",
                           "value": {"enabled": True, "level": 4}})
        payload = links[0].frames[0][8:-2]
        self.assertEqual(payload, bytes([1, 8]))

    def test_gesture_payload_matches_control(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].frames.clear()
        controller.handle({"id": 2, "cmd": "set", "key": "gesture",
                           "value": {"control": "hold", "action": 10}})
        self.assertEqual(links[0].frames[0][8:-2], bytes([1, 6, 10, 7, 10]))


class ConfirmationTests(unittest.TestCase):
    """Every write must be followed by a read of what the device now holds.

    The B170 echoes a write but does not announce ANC, bass, spatial audio,
    gesture, custom EQ or toggle changes. The card highlights `state`, so
    without the read-back the chip the user clicked would stay unselected.
    """

    CASES = (
        ("anc", "transparency", p.OP_ANC),
        ("custom_eq", {"bass": 1.0, "mid": 0.0, "treble": -1.0}, p.OP_CUSTOM_EQ),
        ("in_ear", False, p.OP_IN_EAR),
        ("latency", True, p.OP_LATENCY),
        ("personal_sound", True, p.OP_PERSONAL_SOUND),
        ("gesture", {"control": "single", "action": 11}, p.OP_GESTURES),
        ("bass", {"enabled": True, "level": 4}, p.OP_BASS),
        ("spatial", "fixed", p.OP_SPATIAL),
        ("eq", {"preset": 2}, p.OP_EQ),
        ("advanced", True, p.OP_ADVANCED_BANDS),
    )

    def test_each_setter_reads_its_value_back(self):
        for key, value, read_op in self.CASES:
            with self.subTest(key=key):
                controller, _, links = make_controller()
                controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
                controller._cancel_reads()
                links[0].frames.clear()

                # Run the confirmations synchronously instead of waiting on
                # GLib timers; the write itself has already been recorded.
                pending = []
                controller._later = lambda milliseconds, callback: pending.append(callback)

                controller.handle({"id": 2, "cmd": "set", "key": key, "value": value})

                self.assertTrue(pending, f"{key} scheduled no confirmation")
                before = len(links[0].frames)
                for callback in pending:
                    callback()
                self.assertGreater(len(links[0].frames), before)
                self.assertEqual(links[0].opcodes()[-1], read_op)

    def test_confirmation_reply_updates_the_value_the_card_binds_to(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        controller._cancel_reads()
        links[0].frames.clear()

        pending = []
        controller._later = lambda milliseconds, callback: pending.append(callback)
        controller.handle({"id": 2, "cmd": "set", "key": "anc", "value": "transparency"})
        for callback in pending:
            callback()

        read = links[0].frames[-1]
        self.assertEqual(p.command_id(read), p.OP_ANC)
        controller._handle_frame(p.build_frame(p.REPLY_ANC, p.encode_anc("transparency"), 1))
        self.assertEqual(controller.state["anc"], "transparency")

    def test_confirmation_after_teardown_sends_nothing(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        controller._cancel_reads()
        links[0].frames.clear()

        pending = []
        controller._later = lambda milliseconds, callback: pending.append(callback)
        controller.handle({"id": 2, "cmd": "set", "key": "anc", "value": "high"})
        before = len(links[0].frames)
        controller.handle({"id": 3, "cmd": "disconnect"})

        for callback in pending:
            callback()
        self.assertEqual(len(links[0].frames), before)


class PreampTests(unittest.TestCase):
    def setUp(self):
        self.controller, self.events, self.links = make_controller()
        self.controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        self.controller.state["advanced"] = {
            "profile": 0,
            "total": -4.0,
            "bands": [
                {"type": 0, "gain": -2.0, "frequency": 100.0, "quality": 1.0},
                {"type": 0, "gain": 0.0, "frequency": 1000.0, "quality": 1.0},
            ],
        }
        self.links[0].frames.clear()

    def written_bands(self):
        frame = self.links[0].frame_for(p.OP_WRITE_ADVANCED_BANDS)
        return p.parse_advanced_bands(frame)

    def test_never_raises_the_total_gain(self):
        self.controller.handle({"id": 2, "cmd": "set", "key": "advanced_band",
                                "value": {"index": 0, "gain": 3.0}})
        parsed = self.written_bands()
        self.assertAlmostEqual(parsed["total"], -4.0, places=5)
        self.assertAlmostEqual(parsed["bands"][0]["gain"], 3.0, places=5)

    def test_lowers_the_total_gain_when_needed(self):
        self.controller.handle({"id": 2, "cmd": "set", "key": "advanced_band",
                                "value": {"index": 0, "gain": 6.0}})
        parsed = self.written_bands()
        self.assertAlmostEqual(parsed["total"], -6.0, places=5)

    def test_rejects_unknown_band(self):
        self.controller.handle({"id": 2, "cmd": "set", "key": "advanced_band",
                                "value": {"index": 9, "gain": 1.0}})
        self.assertEqual(only_event(self.events, "error")["code"], "invalid")


class ExclusivityTests(unittest.TestCase):
    def setUp(self):
        self.controller, self.events, self.links = make_controller()
        self.controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        self.links[0].frames.clear()

    def last_error(self):
        errors = [event for event in self.events if event.get("event") == "error"]
        self.assertTrue(errors)
        return errors[-1]

    def test_eq_preset_refused_while_spatial_is_on(self):
        self.controller.state["spatial"] = "fixed"
        self.controller.handle({"id": 2, "cmd": "set", "key": "eq", "value": {"preset": 1}})
        self.assertEqual(self.last_error()["code"], "spatial_on")
        self.assertEqual(self.links[0].frames, [])

    def test_bass_refused_while_spatial_is_on(self):
        self.controller.state["spatial"] = "fixed"
        self.controller.handle({"id": 2, "cmd": "set", "key": "bass",
                                "value": {"enabled": True, "level": 2}})
        self.assertEqual(self.last_error()["code"], "spatial_on")
        self.assertEqual(self.links[0].frames, [])

    def test_advanced_refused_while_spatial_is_on(self):
        self.controller.state["spatial"] = "head"
        self.controller.handle({"id": 2, "cmd": "set", "key": "advanced", "value": True})
        self.assertEqual(self.last_error()["code"], "spatial_on")
        self.assertEqual(self.links[0].frames, [])

    def test_spatial_refused_while_bass_is_on(self):
        self.controller.state["bass"] = {"enabled": True, "level": 2}
        self.controller.handle({"id": 2, "cmd": "set", "key": "spatial", "value": "fixed"})
        self.assertEqual(self.last_error()["code"], "bass_on")
        self.assertEqual(self.links[0].frames, [])

    def test_spatial_refused_while_advanced_is_on(self):
        self.controller.state["eq"]["advanced"] = True
        self.controller.handle({"id": 2, "cmd": "set", "key": "spatial", "value": "fixed"})
        self.assertEqual(self.last_error()["code"], "advanced_on")
        self.assertEqual(self.links[0].frames, [])

    def test_spatial_turns_on_when_clear(self):
        self.controller.handle({"id": 2, "cmd": "set", "key": "spatial", "value": "head"})
        self.assertEqual(self.links[0].frames[0][8:-2], bytes([1, 1]))
        acks = [event for event in self.events if event.get("event") == "ack"]
        self.assertEqual(acks[-1]["id"], 2)


class FailureTests(unittest.TestCase):
    def test_initial_burst_write_failure_ends_the_session(self):
        events = []
        links = []

        def factory(*args):
            link = FakeLink(*args)
            link.fail_next_write = "initial write failed"
            links.append(link)
            return link

        controller = earbuds.Controller(events.append, link_factory=factory)
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})

        errors = [event for event in events if event.get("event") == "error"]
        self.assertEqual(errors[-1]["code"], "link")
        self.assertIn("initial write failed", errors[-1]["message"])
        self.assertTrue(controller._finished)
        self.assertFalse(controller.state["connected"])
        self.assertEqual(only_event(events, "disconnected")["reason"],
                         "initial write failed")
        self.assertEqual([event for event in events if event.get("event") == "snapshot"], [])
        self.assertIsNone(controller._snapshot_timer)
        self.assertIsNone(controller._read_timer)
        self.assertTrue(links[0].closed)

    def test_retry_write_failure_ends_the_session(self):
        original_ms = earbuds.READ_RETRY_MS
        earbuds.READ_RETRY_MS = 10
        try:
            controller, events, links = make_controller()
            controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
            links[0].fail_next_write = "retry write failed"

            loop = GLib.MainLoop()
            GLib.timeout_add(100, lambda: (loop.quit(), GLib.SOURCE_REMOVE)[1])
            loop.run()

            errors = [event for event in events if event.get("event") == "error"]
            self.assertEqual(errors[-1]["code"], "link")
            self.assertIn("retry write failed", errors[-1]["message"])
            self.assertTrue(controller._finished)
            self.assertFalse(controller.state["connected"])
            self.assertIsNone(controller._read_timer)
            self.assertEqual([event for event in events if event.get("event") == "snapshot"], [])
            controller.close()
        finally:
            earbuds.READ_RETRY_MS = original_ms

    def test_refresh_write_failure_ends_the_session(self):
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].fail_next_write = "refresh write failed"

        controller.handle({"id": 2, "cmd": "refresh"})

        errors = [event for event in events if event.get("event") == "error"]
        self.assertEqual(errors[-1]["code"], "link")
        self.assertIn("refresh write failed", errors[-1]["message"])
        self.assertTrue(controller._finished)
        self.assertFalse(controller.state["connected"])
        self.assertIsNone(controller._read_timer)
        self.assertEqual([event for event in events if event.get("event") == "snapshot"], [])
        controller.close()

    def test_write_failure_reports_and_stops(self):
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].fail_next_write = "radio gone"

        controller.handle({"id": 2, "cmd": "set", "key": "anc", "value": "off"})
        errors = [event for event in events if event.get("event") == "error"]
        self.assertEqual(errors[-1]["id"], 2)
        self.assertIn("radio gone", errors[-1]["message"])
        self.assertTrue(links[0].closed)
        self.assertTrue(controller._finished)

    def test_link_loss_reports_disconnected(self):
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        controller._on_link_closed_threadsafe("link dropped")  # idle_add is fine
        # In tests there is no main loop, so drive the marshalled handler.
        controller._handle_link_closed("link dropped")
        self.assertEqual(only_event(events, "disconnected")["reason"], "link dropped")
        self.assertTrue(links[0].closed)

    def test_link_loss_clears_connected_even_if_teardown_raises(self):
        # A D-Bus teardown bug must never leave a session that reports
        # connected: every later write would go into a dead link while the
        # card still looks alive.
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})

        def explode():
            raise RuntimeError("unregister failed")

        links[0].close = explode
        controller._handle_link_closed("link dropped")

        self.assertFalse(controller.state["connected"])
        self.assertEqual(only_event(events, "disconnected")["reason"], "link dropped")
        self.assertTrue(controller._finished)

    def test_events_carry_the_connect_session(self):
        controller, events, links = make_controller()
        controller.handle({"id": 7, "cmd": "connect", "address": "AA:BB"})
        states = [event for event in events if event.get("event") == "state"]
        self.assertEqual(states[0]["session"], 7)

        links[0].fail_next_write = "radio gone"
        controller.handle({"id": 8, "cmd": "set", "key": "anc", "value": "off"})
        errors = [event for event in events if event.get("event") == "error"]
        self.assertEqual(errors[-1]["session"], 7)
        self.assertEqual(only_event(events, "disconnected")["session"], 7)

    def test_write_failure_clears_connected(self):
        controller, events, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        links[0].fail_next_write = "radio gone"
        controller.handle({"id": 2, "cmd": "set", "key": "anc", "value": "off"})
        self.assertFalse(controller.state["connected"])
        self.assertEqual(only_event(events, "disconnected")["reason"], "radio gone")


class SnapshotTests(unittest.TestCase):
    """The card may not enable before the first read burst has answered.

    The connect ack lands before the fourteen initial reads, so without this
    gate the chips would show blank defaults (ANC Off, gestures "No action")
    while the reads are in flight and a click would race them.
    """

    def setUp(self):
        self.controller, self.events, self.links = make_controller()
        self.controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        self.controller._cancel_reads()

    def snapshot_count(self):
        return len([event for event in self.events if event.get("event") == "snapshot"])

    def feed(self, opcode, payload=b""):
        self.controller._handle_frame(p.build_frame(opcode, payload, 1))

    def test_every_initial_read_has_a_snapshot_mapping(self):
        # A read without a mapping would make every session wait for the full
        # timeout instead of enabling as soon as the device has answered.
        mapped = set(earbuds.SNAPSHOT_REPLIES.values())
        for model in (p.MODEL_B170, p.MODEL_B172):
            self.assertLessEqual(
                {opcode for opcode, _ in earbuds.initial_reads_for(model)},
                mapped,
            )

    def test_timeout_releases_the_card_when_a_read_is_silent(self):
        # The timeout is the only escape from a card stuck on "Reading…" when
        # a model leaves one of the reads unanswered.
        original = earbuds.SNAPSHOT_TIMEOUT_MS
        earbuds.SNAPSHOT_TIMEOUT_MS = 20
        try:
            controller, events, _ = make_controller()
            controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
            controller._cancel_reads()

            loop = GLib.MainLoop()
            GLib.timeout_add(200, lambda: (loop.quit(), GLib.SOURCE_REMOVE)[1])
            loop.run()

            snapshots = [event for event in events if event.get("event") == "snapshot"]
            self.assertEqual(len(snapshots), 1)
        finally:
            earbuds.SNAPSHOT_TIMEOUT_MS = original

    def test_snapshot_waits_for_every_initial_reply(self):
        replies = list(INITIAL_REPLY_FIXTURES)
        self.assertEqual(self.snapshot_count(), 0)
        for opcode, payload in replies[:-1]:
            self.feed(opcode, payload)
            self.assertEqual(self.snapshot_count(), 0)

        self.feed(*replies[-1])
        self.assertEqual(self.snapshot_count(), 1)
        self.assertEqual(self.events[-1]["event"], "snapshot")
        self.assertEqual(self.events[-1]["session"], 1)
        self.assertEqual(self.controller.state["anc"], "off")
        self.assertEqual(self.controller.state["bass"], {"enabled": True, "level": 2})

        # A late duplicate must not announce a second snapshot.
        self.feed(*replies[-1])
        self.assertEqual(self.snapshot_count(), 1)

    def test_snapshot_does_not_complete_on_an_unparsed_reply(self):
        # A mode byte of 0 is not in ANC_FROM_WIRE, so it must not count as the
        # answer to the ANC read (the card would enable with a blank value).
        self.feed(p.REPLY_ANC, bytes([1, 0, 0]))
        self.assertEqual(self.snapshot_count(), 0)

    def test_disconnect_cancels_a_pending_snapshot(self):
        self.controller.handle({"id": 2, "cmd": "disconnect"})
        self.assertIsNone(self.controller._snapshot_timer)
        self.assertEqual(self.controller._snapshot_pending, set())
        self.assertEqual(self.snapshot_count(), 0)


class FastReadTests(unittest.TestCase):
    """The initial reads are one burst, not fourteen 110 ms steps.

    The retry timer is a safety net: it resends only the reads that have not
    answered, so a normal link completes on the first burst.
    """

    def test_initial_reads_are_sent_immediately_and_in_order(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        self.assertEqual(
            links[0].opcodes(),
            [opcode for opcode, _ in earbuds.INITIAL_READS],
        )
        self.assertIsNotNone(controller._read_timer)
        controller.close()

    def test_all_answers_cancel_the_retry_timer(self):
        controller, events, _ = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        for opcode, payload in INITIAL_REPLY_FIXTURES:
            controller._handle_frame(p.build_frame(opcode, payload, 1))

        self.assertEqual(controller._read_pending, set())
        self.assertIsNone(controller._read_timer)
        snapshots = [event for event in events if event.get("event") == "snapshot"]
        self.assertEqual(len(snapshots), 1)
        controller.close()

    def test_refresh_also_bursts_every_read(self):
        controller, _, links = make_controller()
        controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
        controller._cancel_reads()
        links[0].frames.clear()

        controller.handle({"id": 2, "cmd": "refresh"})
        self.assertEqual(
            links[0].opcodes(),
            [opcode for opcode, _ in earbuds.INITIAL_READS],
        )
        self.assertIsNotNone(controller._read_timer)
        controller.close()

    def test_missing_answer_is_retried_then_snapshot_finishes(self):
        original_ms = earbuds.READ_RETRY_MS
        original_attempts = earbuds.READ_RETRY_ATTEMPTS
        earbuds.READ_RETRY_MS = 20
        earbuds.READ_RETRY_ATTEMPTS = 1
        try:
            controller, events, links = make_controller()
            controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})
            for opcode, payload in INITIAL_REPLY_FIXTURES:
                if opcode == p.REPLY_PERSONAL_SOUND:
                    continue
                controller._handle_frame(p.build_frame(opcode, payload, 1))

            def snapshots():
                return [event for event in events if event.get("event") == "snapshot"]

            self.assertEqual(snapshots(), [])

            loop = GLib.MainLoop()
            GLib.timeout_add(120, lambda: (loop.quit(), GLib.SOURCE_REMOVE)[1])
            loop.run()

            self.assertEqual(links[0].opcodes().count(p.OP_PERSONAL_SOUND), 2)
            self.assertEqual(links[0].opcodes().count(p.OP_BATTERY), 1)
            self.assertEqual(snapshots(), [])

            controller._handle_frame(
                p.build_frame(p.REPLY_PERSONAL_SOUND, bytes([0]), 1)
            )
            self.assertEqual(len(snapshots()), 1)
            self.assertIsNone(controller._read_timer)
            controller.close()
        finally:
            earbuds.READ_RETRY_MS = original_ms
            earbuds.READ_RETRY_ATTEMPTS = original_attempts

    def test_retry_stops_after_the_limit(self):
        original_ms = earbuds.READ_RETRY_MS
        original_attempts = earbuds.READ_RETRY_ATTEMPTS
        earbuds.READ_RETRY_MS = 10
        earbuds.READ_RETRY_ATTEMPTS = 2
        try:
            controller, _, links = make_controller()
            controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB"})

            loop = GLib.MainLoop()
            GLib.timeout_add(100, lambda: (loop.quit(), GLib.SOURCE_REMOVE)[1])
            loop.run()

            self.assertEqual(links[0].opcodes().count(p.OP_BATTERY), 3)
            self.assertIsNone(controller._read_timer)
            controller.close()
        finally:
            earbuds.READ_RETRY_MS = original_ms
            earbuds.READ_RETRY_ATTEMPTS = original_attempts


class BudsTests(unittest.TestCase):
    """CMF Buds Pro 2 (B172) through the control state machine."""

    def setUp(self):
        self.controller, self.events, self.links = make_controller()
        self.controller.handle({"id": 1, "cmd": "connect", "address": "AA:BB", "model": "B172"})

    def last_error(self):
        errors = [event for event in self.events if event.get("event") == "error"]
        self.assertTrue(errors)
        return errors[-1]

    def test_connect_state_is_earbuds_with_batteries_and_tap_gestures(self):
        self.assertEqual(self.controller.state["model"], "B172")
        self.assertEqual(self.controller.state["kind"], "earbuds")
        self.assertEqual(set(self.controller.state["batteries"]), {"left", "right", "case"})
        self.assertEqual(
            set(self.controller.state["gestures"]),
            set(p.EARBUD_GESTURE_CONTROLS),
        )

    def test_initial_reads_use_listening_mode_not_advanced(self):
        opcodes = self.links[0].opcodes()
        self.assertIn(p.OP_LISTENING_MODE, opcodes)
        self.assertNotIn(p.OP_EQ, opcodes)
        self.assertNotIn(p.OP_ADVANCED_BANDS, opcodes)
        self.assertNotIn(p.OP_PERSONAL_SOUND, opcodes)

    def test_eq_preset_writes_listening_mode_and_confirms_it(self):
        self.controller._cancel_reads()
        self.links[0].frames.clear()
        pending = []
        self.controller._later = lambda milliseconds, callback: pending.append(callback)
        self.controller.handle({"id": 2, "cmd": "set", "key": "eq", "value": {"preset": 3}})
        self.assertEqual(self.links[0].opcodes()[0], p.OP_WRITE_LISTENING_MODE)
        self.assertEqual(self.links[0].frames[0][8:-2], bytes([3, 0]))
        for callback in pending:
            callback()
        self.assertEqual(self.links[0].opcodes()[-1], p.OP_LISTENING_MODE)

    def test_custom_preset_is_six(self):
        self.controller._cancel_reads()
        self.links[0].frames.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "eq", "value": {"preset": 6}})
        self.assertEqual(self.links[0].opcodes()[0], p.OP_WRITE_LISTENING_MODE)
        self.assertEqual(self.links[0].frames[0][8:-2], bytes([6, 0]))

    def test_custom_eq_uses_the_buds_template(self):
        self.controller._cancel_reads()
        self.links[0].frames.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "custom_eq",
                                "value": {"bass": 3.0, "mid": 0.0, "treble": -3.0}})
        payload = self.links[0].frames[0][8:-2]
        self.assertEqual(payload, p.encode_custom_eq(3.0, 0.0, -3.0, "B172"))

    def test_battery_reply_fills_all_three(self):
        frame = p.build_frame(p.REPLY_BATTERY, bytes([3, 2, 0x54, 3, 0x80 | 42, 4, 70]), 1)
        self.controller._handle_frame(frame)
        batteries = self.controller.state["batteries"]
        self.assertEqual(batteries["left"], {"level": 84, "charging": False})
        self.assertEqual(batteries["right"], {"level": 42, "charging": True})
        self.assertEqual(batteries["case"], {"level": 70, "charging": False})
        # Summary for the bar is the bud with the least charge.
        self.assertEqual(self.controller.state["battery"], {"level": 42, "charging": True})

    def test_listening_mode_reply_completes_snapshot_mapping(self):
        self.controller._cancel_reads()
        self.controller._handle_frame(p.build_frame(p.REPLY_LISTENING_MODE, bytes([4]), 1))
        self.assertEqual(self.controller.state["eq"]["preset"], 4)

    def test_advanced_eq_is_unsupported(self):
        self.links[0].frames.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "advanced", "value": True})
        self.assertEqual(self.last_error()["code"], "unsupported")
        self.controller.handle({"id": 3, "cmd": "set", "key": "advanced_band",
                                "value": {"index": 0, "gain": 1.0}})
        self.assertEqual(self.last_error()["code"], "unsupported")
        self.assertEqual(self.links[0].frames, [])

    def test_personal_sound_is_unsupported(self):
        self.links[0].frames.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "personal_sound", "value": True})
        self.assertEqual(self.last_error()["code"], "unsupported")
        self.assertEqual(self.links[0].frames, [])

    def test_spatial_is_off_or_fixed_only(self):
        self.links[0].frames.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "spatial", "value": "head"})
        self.assertEqual(self.last_error()["code"], "invalid")
        self.assertEqual(self.links[0].frames, [])
        self.controller.handle({"id": 3, "cmd": "set", "key": "spatial", "value": "fixed"})
        self.assertEqual(self.links[0].frames[0][8:-2], bytes([1, 0]))

    def test_gesture_uses_earbud_device_and_type(self):
        self.links[0].frames.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "gesture",
                                "value": {"control": "left_double", "action": 9}})
        self.assertEqual(self.links[0].frames[0][8:-2], bytes([1, 2, 1, 2, 9]))
        self.controller.handle({"id": 3, "cmd": "set", "key": "gesture",
                                "value": {"control": "roller", "action": 10}})
        self.assertEqual(self.last_error()["code"], "invalid")


class BudsMockTests(unittest.TestCase):
    def setUp(self):
        self.controller, self.events, self.links = make_controller(mock=True)
        self.controller.handle({"id": 1, "cmd": "connect", "address": "MOCK:B172", "model": "B172"})

    def test_connect_emits_earbud_fixture(self):
        state = only_event(self.events, "state")["state"]
        self.assertEqual(state["kind"], "earbuds")
        self.assertEqual(state["batteries"]["case"], {"level": 70, "charging": False})
        self.assertEqual(state["gestures"]["left_hold"], 10)

    def test_settings_apply_locally(self):
        self.controller.handle({"id": 2, "cmd": "set", "key": "eq", "value": {"preset": 4}})
        self.assertEqual(self.controller.state["eq"]["preset"], 4)
        self.controller.handle({"id": 3, "cmd": "set", "key": "gesture",
                                "value": {"control": "right_hold2", "action": 19}})
        self.assertEqual(self.controller.state["gestures"]["right_hold2"], 19)
        self.controller.handle({"id": 4, "cmd": "set", "key": "spatial", "value": "fixed"})
        self.assertEqual(self.controller.state["spatial"], "fixed")


class MockTests(unittest.TestCase):
    def setUp(self):
        self.controller, self.events, self.links = make_controller(mock=True)

    def test_connect_emits_fixture_state(self):
        self.controller.handle({"id": 1, "cmd": "connect", "address": "MOCK:B170"})
        self.assertEqual(only_event(self.events, "ack")["id"], 1)
        state = only_event(self.events, "state")["state"]
        self.assertTrue(state["connected"])
        self.assertEqual(state["battery"]["level"], 84)
        self.assertEqual(state["eq"]["custom"]["bass"], 2.0)

    def test_settings_apply_locally(self):
        self.controller.handle({"id": 1, "cmd": "connect", "address": "MOCK:B170"})
        self.controller.handle({"id": 2, "cmd": "set", "key": "anc", "value": "adaptive"})
        self.assertEqual(self.controller.state["anc"], "adaptive")

        self.controller.handle({"id": 3, "cmd": "set", "key": "custom_eq",
                                "value": {"bass": 5.0, "mid": -5.0, "treble": 5.0}})
        self.assertAlmostEqual(self.controller.state["eq"]["custom"]["bass"], 5.0, places=5)
        self.assertAlmostEqual(self.controller.state["eq"]["custom"]["mid"], -5.0, places=5)
        self.assertAlmostEqual(self.controller.state["eq"]["custom"]["treble"], 5.0, places=5)

    def test_mock_ack_before_state(self):
        self.controller.handle({"id": 1, "cmd": "connect", "address": "MOCK:B170"})
        self.events.clear()
        self.controller.handle({"id": 2, "cmd": "set", "key": "in_ear", "value": False})
        kinds = [event["event"] for event in self.events]
        self.assertEqual(kinds, ["ack", "state"])
        self.assertFalse(self.controller.state["inEar"])

    def test_mock_refuses_the_same_combinations(self):
        self.controller.handle({"id": 1, "cmd": "connect", "address": "MOCK:B170"})
        # The fixture ships with bass enhance on, so spatial is refused first.
        self.controller.handle({"id": 2, "cmd": "set", "key": "spatial", "value": "fixed"})
        errors = [event for event in self.events if event.get("event") == "error"]
        self.assertEqual(errors[-1]["code"], "bass_on")
        self.controller.handle({"id": 3, "cmd": "set", "key": "bass",
                                "value": {"enabled": False, "level": 3}})
        self.controller.handle({"id": 4, "cmd": "set", "key": "spatial", "value": "fixed"})
        self.assertEqual(self.controller.state["spatial"], "fixed")
        self.controller.handle({"id": 5, "cmd": "set", "key": "advanced", "value": True})
        errors = [event for event in self.events if event.get("event") == "error"]
        self.assertEqual(errors[-1]["code"], "spatial_on")
        self.assertFalse(self.controller.state["eq"]["advanced"])


if __name__ == "__main__":
    unittest.main()
