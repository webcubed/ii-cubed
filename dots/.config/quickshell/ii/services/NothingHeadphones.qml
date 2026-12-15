pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.functions
import qs.services

/**
 * Nothing Headphone (1) and CMF Buds Pro 2 controls, or rather the QML half
 * of them. Both use the same vendor RFCOMM/SPP channel; `modelFor()` picks the
 * protocol map (`B170` or `B172`) that the helper is told on connect.
 *
 * The protocol is RFCOMM/SPP, which Quickshell's Bluetooth API cannot reach, so
 * `scripts/nothing-headphones/earbuds.py` owns the socket and this singleton
 * owns its lifecycle. The two rules that shape everything here:
 *
 *   The helper is started only by an explicit user action (`openFor`, `retry`),
 *   never on shell startup, reload, Bluetooth connection, a timer, or load.
 *   Opening this control channel pauses playback on the headphone, so an
 *   automatic open would stop the user's music just by reloading the shell.
 *
 *   Dismissing the popup keeps the helper and its single socket alive. Only a
 *   Bluetooth disconnect, `release()`, or shell exit stops it. Reopening a
 *   dismissed popup must never open RFCOMM a second time.
 *
 * `open`, `device` and `phase` are authoritative here; no GlobalStates mirror,
 * no second overlay.
 */
Singleton {
    id: root

    readonly property string helperPath: Quickshell.shellPath("scripts/nothing-headphones/earbuds.py")

    /** Devices with a vendor protocol map. First match of name or alias wins. */
    readonly property var targets: [
        { match: "Nothing Headphone", model: "B170" },
        { match: "CMF Buds Pro 2", model: "B172" }
    ]

    /** Protocol model of the open session ("B170" or "B172"). */
    readonly property string model: root.state?.model ?? root._model
    readonly property bool earbuds: root.model === "B172"

    /** Fixture used only by the developer mock mode below. */
    property var mockDevice: ({
        name: "Nothing Headphone (1)",
        address: "MOCK:B170",
        connected: true,
        paired: true,
        batteryAvailable: true,
        battery: 0.84
    })

    /**
     * Developer switch: run the helper with --mock so the popup can be used
     * without Bluetooth. Never commit this enabled.
     */
    property bool mock: false

    /** The selected BluetoothDevice (or the mock fixture). Authoritative. */
    property var device: null
    /**
     * Session/popup gate. The popup still follows the pointer (or `pinned` and
     * mock); `open` is what dismiss() clears without stopping the helper.
     */
    property bool open: false
    /** Keep the popup up without the pointer (sidebar Controls button). */
    property bool pinned: false
    /** "closed" | "opening" | "open" | "dismissed" | "error" */
    property string phase: "closed"
    /** Last state snapshot from the helper. */
    property var state: ({})
    /** Human-readable last error; empty when there is none. */
    property string error: ""
    /** Machine-readable code for the same error, for translated messages. */
    property string errorCode: ""

    readonly property bool connected: root.state?.connected === true
    readonly property bool connecting: root.phase === "opening"
    /**
     * The first read burst finished (or timed out), so every chip has the
     * device's value rather than a blank default to highlight. The body is
     * disabled until this is true; otherwise the card would show ANC Off or a
     * gesture that the headphones are not actually in while the initial read
     * burst is still answering, and a click would race those reads.
     */
    readonly property bool ready: root._stateLoaded
        && (root.phase === "open" || root.phase === "dismissed")
    readonly property bool loading: !root._stateLoaded
        && (root.phase === "opening" || root.phase === "open" || root.phase === "dismissed")
    readonly property bool failed: root.phase === "error"

    property bool _wantProcess: false
    property bool _helperReady: false
    property bool _stateLoaded: false
    property bool _releasing: false
    property bool _connectPending: false
    property int _connectId: -1
    property int _sessionId: -1
    property string _connectTarget: ""
    property bool _restartAfterExit: false
    property int _nextId: 1
    property var _argv: []
    property string _model: "B170"

    /** "B170" or "B172" for a supported device name or alias, else "". */
    function modelFor(candidate): string {
        if (!candidate)
            return "";
        const names = [candidate.name, candidate.alias, candidate.deviceName];
        for (const target of root.targets) {
            if (names.some(name => typeof name === "string" && name.indexOf(target.match) !== -1))
                return target.model;
        }
        return "";
    }

    /** True for a connected, paired Nothing Headphone (1) or CMF Buds Pro 2. */
    function isTarget(candidate): bool {
        if (!candidate)
            return false;
        if (root.mock && candidate.address === root.mockDevice.address)
            return true;
        if (!(candidate.connected ?? false) || !(candidate.paired ?? false))
            return false;
        return root.modelFor(candidate).length > 0;
    }

    /**
     * The only path that may start RFCOMM. Idempotent: clicking the bar widget
     * again on a live session only re-shows the popup.
     */
    function openFor(candidate): void {
        if (!candidate)
            return;
        const address = candidate.address ?? "";
        const same = root.device !== null && root.device.address === address;
        if (root.device !== null && !same)
            root.release();

        root.device = candidate;
        root.open = true;

        if (same && (root.phase === "opening" || root.phase === "open"
                     || root.phase === "dismissed" || root.phase === "error"))
            return;

        root._begin();
    }

    /**
     * The sidebar Controls button's entry point. The pointer is not on the bar
     * icon there, so the popup is pinned until dismissed.
     */
    function openPinned(candidate): void {
        root.openFor(candidate);
        root.pinned = true;
    }

    /** Hide the popup. Keeps the helper and its one socket alive. */
    function dismiss(): void {
        root.open = false;
        root.pinned = false;
        // Only an acknowledged session is "dismissed". Hiding while the
        // connect is still in flight must leave the phase alone: marking it
        // dismissed would make ready true before the ack, and the ack only
        // moves opening -> open.
        if (root.phase === "open")
            root.phase = "dismissed";
        // An error stays an error: reopening must show Retry, not assume a
        // live socket.
    }

    /** The per-process fields both failure paths share. */
    function _endSession(): void {
        root._helperReady = false;
        root._stateLoaded = false;
        root._connectPending = false;
        root._connectId = -1;
        root._sessionId = -1;
        root._wantProcess = false;
    }

    /** Explicit "stop controls": closes the socket and stops the helper. */
    function release(): void {
        root._releasing = true;
        root._restartAfterExit = false;
        if (root._helperReady && helper.running)
            helper.write(JSON.stringify({ id: root._nextId++, cmd: "disconnect" }) + "\n");
        root._endSession();
        // Close the session before open: the popup's active-change handler
        // flushes pending slider writes, and it must see a dead phase and drop
        // them rather than send them to the socket we are releasing.
        root.phase = "closed";
        root.open = false;
        root.pinned = false;
        root.device = null;
        root.state = ({});
        root.error = "";
        root.errorCode = "";
        root._model = "B170";
    }

    /** The only restart path after a failure: stop, then start exactly one. */
    function retry(): void {
        const target = root.device;
        const wasPinned = root.pinned;
        root.release();
        if (!target)
            return;
        root.device = target;
        root.open = true;
        root.pinned = wasPinned;
        // _begin() defers itself while the failed helper is still exiting.
        root._begin();
    }

    function refresh(): void {
        root.error = "";
        root.errorCode = "";
        root._sendLine({ id: root._nextId++, cmd: "refresh" });
    }

    function setAnc(mode): void {
        root._set("anc", mode);
    }

    function setEqPreset(preset): void {
        root._set("eq", { preset: preset });
    }

    function setCustomEq(bass, mid, treble): void {
        root._set("custom_eq", { bass: bass, mid: mid, treble: treble });
    }

    function setAdvancedEnabled(enabled): void {
        root._set("advanced", enabled);
    }

    function setAdvancedBand(index, gain): void {
        root._set("advanced_band", { index: index, gain: gain });
    }

    function setBass(enabled, level): void {
        root._set("bass", { enabled: enabled, level: level });
    }

    function setSpatial(mode): void {
        root._set("spatial", mode);
    }

    function setPersonalSound(enabled): void {
        root._set("personal_sound", enabled);
    }

    function setInEar(enabled): void {
        root._set("in_ear", enabled);
    }

    function setLatency(enabled): void {
        root._set("latency", enabled);
    }

    function setGesture(control, action): void {
        root._set("gesture", { control: control, action: action });
    }

    // --- internals --------------------------------------------------------

    function _set(key, value): void {
        root.error = "";
        root.errorCode = "";
        if (!root._sendLine({ id: root._nextId++, cmd: "set", key: key, value: value }))
            root.error = Translation.tr("The headphone controls are not connected.");
    }

    function _sendLine(payload): bool {
        if (!helper.running || !root._helperReady)
            return false;
        helper.write(JSON.stringify(payload) + "\n");
        return true;
    }

    function _begin(): void {
        if (root._wantProcess)
            return;
        // Quickshell keeps Process.running true until the old helper has
        // finished exiting, and a start set during that window is queued until
        // it does. _handleExit would then clear the new session's connect
        // state while the queued process starts, leaving it idle and the card
        // in error. Arm the restart instead: _handleExit calls back here once
        // the process is really gone, and this is the only spawn path.
        if (helper.running) {
            root._restartAfterExit = true;
            return;
        }
        root._helperReady = false;
        root._stateLoaded = false;
        root._releasing = false;
        root._connectPending = true;
        root._model = root.modelFor(root.device) || "B170";
        root._connectTarget = root.device?.address ?? "";
        root._connectId = -1;
        root.state = ({});
        root.error = "";
        root.errorCode = "";
        root.phase = "opening";
        root._argv = ProcUtils.pdeath(root.mock
            ? ["python3", "-u", root.helperPath, "--mock"]
            : ["python3", "-u", root.helperPath]);
        root._wantProcess = true;
    }

    function _sendConnect(): void {
        if (!root._connectPending)
            return;
        root._connectPending = false;
        root._connectId = root._nextId++;
        // Every event the helper emits for this session carries this id.
        root._sessionId = root._connectId;
        if (!root._sendLine({
            id: root._connectId,
            cmd: "connect",
            address: root._connectTarget,
            model: root._model
        }))
            root._connectPending = true;
    }

    function _messageFor(event): string {
        if (event.code === "spatial_on")
            return Translation.tr("Spatial audio is on. Turn it off first.");
        if (event.code === "bass_on")
            return Translation.tr("Turn off Bass enhance first.");
        if (event.code === "advanced_on")
            return Translation.tr("Turn off Advanced EQ first.");
        if (event.code === "not_connected")
            return Translation.tr("Connect the headphones over Bluetooth first.");
        if (event.code === "no_bands")
            return Translation.tr("The Advanced EQ bands are still loading.");
        if (event.code === "connect")
            return Translation.tr("Could not open the headphone controls.");
        if (event.code === "unsupported")
            return event.message ?? Translation.tr("That setting is not available on this device.");
        return event.message ?? Translation.tr("The headphones refused that change.");
    }

    function _handleEvent(event): void {
        if (!event || typeof event !== "object")
            return;

        // A buffered event from a helper this session has already replaced
        // must not touch the live one (an old disconnect would close it).
        if (event.session !== undefined && event.session !== null
                && Number(event.session) !== root._sessionId)
            return;

        if (event.event === "ready") {
            root._helperReady = true;
            root._sendConnect();
            return;
        }

        if (event.event === "state") {
            root.state = event.state ?? ({});
            return;
        }

        if (event.event === "snapshot") {
            root._stateLoaded = true;
            return;
        }

        if (event.event === "ack") {
            if (event.id === root._connectId) {
                root._connectId = -1;
                if (root.phase === "opening")
                    root.phase = "open";
                root.error = "";
                root.errorCode = "";
            }
            return;
        }

        if (event.event === "error") {
            root.error = root._messageFor(event);
            root.errorCode = event.code ?? "";
            if (event.id === root._connectId) {
                root._connectId = -1;
                root.phase = "error";
            } else if (event.code === "link") {
                // The helper ends the session after a link error. Disable the
                // controls now instead of leaving them live while it exits and
                // then waiting for the process to report that.
                root.phase = "error";
            }
            console.warn("[NothingHeadphones]", event.code ?? "", event.message ?? "");
            return;
        }

        if (event.event === "disconnected") {
            root._handleDisconnected(event.reason ?? "");
        }
    }

    function _handleDisconnected(reason): void {
        // A disconnect we asked for in release() is not a failure. The reason
        // check also swallows the answer to a disconnect command that arrives
        // after retry() already started a fresh helper.
        if (root._releasing || reason === "released")
            return;
        if (reason.length > 0)
            console.warn("[NothingHeadphones] disconnected:", reason);
        root.error = Translation.tr("The control channel closed. Retry to reopen it.");
        root.errorCode = "disconnected";
        root.state = Object.assign({}, root.state, { connected: false });
        root._endSession();
        // Keep the card where it is. A control that failed is not a reason to
        // make the popup vanish under the pointer that just pressed it; the
        // banner and its Retry take over until the user hides the card or
        // releases the controls explicitly.
        if (root.phase !== "closed")
            root.phase = "error";
    }

    function _handleExit(): void {
        root._helperReady = false;
        root._connectPending = false;
        root._connectId = -1;
        if (root._restartAfterExit) {
            root._restartAfterExit = false;
            root._begin();
            return;
        }
        if (root._releasing) {
            root._releasing = false;
            return;
        }
        if (root.phase === "error" || root.phase === "closed")
            return;
        root.phase = "error";
        if (root.error.length === 0)
            root.error = Translation.tr("The headphone controls stopped unexpectedly.");
    }

    // The same explicit actions the bar exposes, for scripting and for testing
    // without a pointer. They live here rather than in the bar widget so there
    // is exactly one handler even when the bar has one widget per monitor.
    IpcHandler {
        target: "nothingHeadphones"

        function mock(): void {
            if (root.mock)
                root.openFor(root.mockDevice);
        }

        function start(): void {
            const device = BluetoothStatus.connectedDevices.find(candidate => root.isTarget(candidate));
            if (device)
                root.openPinned(device);
        }

        function stop(): void {
            root.release();
        }

        function retry(): void {
            root.retry();
        }
    }

    // A Bluetooth disconnect is the one event that must stop the helper: the
    // socket cannot outlive its link, and silently reconnecting is forbidden.
    Connections {
        target: BluetoothStatus

        function onDeviceDisconnected(device) {
            if (root.device && device.address === root.device.address)
                root.release();
        }
    }

    Process {
        id: helper
        command: root._argv
        stdinEnabled: true
        running: root._wantProcess

        onRunningChanged: {
            if (!helper.running)
                root._handleExit();
        }

        stdout: SplitParser {
            onRead: data => {
                // One read can carry several JSON objects glued together.
                data.split("\n").forEach(line => {
                    if (line.trim().length === 0)
                        return;
                    try {
                        root._handleEvent(JSON.parse(line));
                    } catch (error) {
                        console.warn("[NothingHeadphones] bad event:", line, error);
                    }
                });
            }
        }

        stderr: SplitParser {
            onRead: data => {
                if (data.trim().length > 0)
                    console.warn("[NothingHeadphones stderr]", data);
            }
        }
    }
}
