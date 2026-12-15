pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

/**
 * The Nothing Headphone (1) and CMF Buds Pro 2 control card.
 *
 * Everything here is a view of `NothingHeadphones.state`; no value is invented
 * locally, because the device is the authority after every write. Slider drags
 * are debounced and then sent as one command per gesture, and the helper
 * serialises the writes themselves. `NothingHeadphones.earbuds` selects the
 * earbud-only parts: three batteries, listening-mode presets, tap gestures and
 * no Advanced EQ / Personal sound / head tracking.
 */
Item {
    id: dialog

    implicitWidth: 472
    // The card is anchored under the bar, so it can only use the space between
    // the bar and the bottom edge. The body scrolls inside it.
    implicitHeight: Math.min(620, Math.max(400, (dialog.targetScreen?.height ?? 1080) - 160))
    readonly property var targetScreen: dialog.QsWindow?.window?.screen
        ?? Quickshell.screens.find(screen => screen.name === Hyprland.focusedMonitor?.name)
        ?? Quickshell.screens[0] ?? null

    readonly property var state: NothingHeadphones.state ?? ({})
    readonly property bool advanced: dialog.state?.eq?.advanced === true
    // Unknown is not Balanced: leave every preset chip unselected until the
    // device has answered, rather than inventing a selection.
    readonly property var preset: dialog.state?.eq?.preset
    readonly property var displayedPreset: dialog.advanced ? 6 : (dialog.preset ?? -1)
    readonly property bool spatialActive: (dialog.state?.spatial ?? "off") !== "off"
    readonly property bool spatialBlocked: (dialog.state?.bass?.enabled === true) || dialog.advanced
    readonly property bool ancActive: ["low", "mid", "high", "adaptive"].indexOf(dialog.state?.anc ?? "off") !== -1
    readonly property bool earbuds: NothingHeadphones.earbuds
    // Preset ids are model-specific: B170 has Custom at 5 and Advanced at 6;
    // B172 has six named presets and Custom at 6.
    readonly property int customPreset: dialog.earbuds ? 6 : 5
    readonly property bool customVisible: dialog.displayedPreset === dialog.customPreset
    readonly property var eqPresets: dialog.earbuds
        ? [
            { code: 0, label: Translation.tr("Dirac Opteo") },
            { code: 1, label: Translation.tr("Rock") },
            { code: 2, label: Translation.tr("Electronic") },
            { code: 3, label: Translation.tr("Pop") },
            { code: 4, label: Translation.tr("Vocals") },
            { code: 5, label: Translation.tr("Classical") },
            { code: 6, label: Translation.tr("Custom") }
        ]
        : [
            { code: 0, label: Translation.tr("Balanced") },
            { code: 1, label: Translation.tr("Voice") },
            { code: 2, label: Translation.tr("Treble") },
            { code: 3, label: Translation.tr("Bass") },
            { code: 5, label: Translation.tr("Custom") }
        ]

    readonly property var playbackActions: [
        { code: 2, label: Translation.tr("Play/Pause") },
        { code: 8, label: Translation.tr("Skip back") },
        { code: 9, label: Translation.tr("Skip forward") },
        { code: 11, label: Translation.tr("Voice assistant") },
        { code: 1, label: Translation.tr("No action") }
    ]
    readonly property var trackActions: [
        { code: 8, label: Translation.tr("Skip back") },
        { code: 9, label: Translation.tr("Skip forward") },
        { code: 11, label: Translation.tr("Voice assistant") },
        { code: 1, label: Translation.tr("No action") }
    ]
    readonly property var earbudHoldActions: [
        { code: 10, label: Translation.tr("Noise control") },
        { code: 11, label: Translation.tr("Voice assistant") },
        { code: 1, label: Translation.tr("No action") }
    ]
    readonly property var volumeActions: [
        { code: 18, label: Translation.tr("Volume up") },
        { code: 19, label: Translation.tr("Volume down") },
        { code: 11, label: Translation.tr("Voice assistant") },
        { code: 1, label: Translation.tr("No action") }
    ]
    // Earbuds report three cells; the headphone reports one summary battery.
    readonly property var batteryCells: dialog.earbuds
        ? [
            { key: "left", label: "L" },
            { key: "right", label: "R" },
            { key: "case", label: "C" }
        ]
        : [{ key: "", label: "" }]
    readonly property var earbudGestureRows: [
        { label: Translation.tr("Left · Double tap"), control: "left_double", actions: dialog.playbackActions },
        { label: Translation.tr("Left · Triple tap"), control: "left_triple", actions: dialog.trackActions },
        { label: Translation.tr("Left · Tap and hold"), control: "left_hold", actions: dialog.earbudHoldActions },
        { label: Translation.tr("Left · Double tap and hold"), control: "left_hold2", actions: dialog.volumeActions },
        { label: Translation.tr("Right · Double tap"), control: "right_double", actions: dialog.playbackActions },
        { label: Translation.tr("Right · Triple tap"), control: "right_triple", actions: dialog.trackActions },
        { label: Translation.tr("Right · Tap and hold"), control: "right_hold", actions: dialog.earbudHoldActions },
        { label: Translation.tr("Right · Double tap and hold"), control: "right_hold2", actions: dialog.volumeActions }
    ]

    readonly property var generalActions: [
        { code: 1, label: Translation.tr("No action") },
        { code: 11, label: Translation.tr("Voice assistant") },
        { code: 10, label: Translation.tr("Noise control") },
        { code: 27, label: Translation.tr("Spatial audio") },
        { code: 29, label: Translation.tr("Mic on/off") }
    ]
    readonly property var rollerActions: [
        { code: 1, label: Translation.tr("No action") },
        { code: 10, label: Translation.tr("Noise control") },
        { code: 20, label: Translation.tr("ANC + Off") },
        { code: 21, label: Translation.tr("Transparency + Off") },
        { code: 22, label: Translation.tr("Transparency + ANC") }
    ]

    property var _pendingBands: ({})
    property var _pendingCustom: ({})

    // A switch must not snap back to the old value while its read-back is in
    // flight: keep the value the user just chose until the device's state
    // confirms it (or the request is refused and the timeout reverts it).
    property bool _advancedOptimistic: false
    property bool _advancedRequested: false
    property bool _bassOptimistic: false
    property bool _bassRequested: false

    function formatGain(value): string {
        const number = Number(value ?? 0);
        return (number > 0 ? "+" : "") + number.toFixed(1) + " dB";
    }

    function batteryIcon(level, charging): string {
        if (charging)
            return "battery_charging_full";
        if (level > 85) return "battery_full";
        if (level > 65) return "battery_5_bar";
        if (level > 45) return "battery_4_bar";
        if (level > 25) return "battery_2_bar";
        if (level > 10) return "battery_1_bar";
        return "battery_alert";
    }

    function formatFrequency(value): string {
        const hz = Number(value);
        if (!isFinite(hz))
            return "";
        if (hz >= 1000) {
            const kilo = hz / 1000;
            return (Math.abs(kilo - Math.round(kilo)) < 0.05 ? Math.round(kilo) : kilo.toFixed(1)) + " kHz";
        }
        return Math.round(hz) + " Hz";
    }

    function queueBand(index, gain): void {
        const next = Object.assign({}, dialog._pendingBands);
        next[index] = gain;
        dialog._pendingBands = next;
        bandFlush.restart();
    }

    function flushBands(): void {
        const pending = dialog._pendingBands;
        dialog._pendingBands = ({});
        for (const key in pending)
            NothingHeadphones.setAdvancedBand(Number(key), pending[key]);
    }

    function queueCustom(part, value): void {
        const next = Object.assign({}, dialog._pendingCustom);
        next[part] = value;
        dialog._pendingCustom = next;
        customFlush.restart();
    }

    function flushCustom(): void {
        const pending = dialog._pendingCustom;
        // Hiding an untouched card, or a debounce timer firing after a flush
        // that already sent the drag, must not rewrite the custom EQ.
        if (Object.keys(pending).length === 0)
            return;
        dialog._pendingCustom = ({});
        const base = dialog.state?.eq?.custom ?? ({});
        const merged = {
            bass: base.bass ?? 0,
            mid: base.mid ?? 0,
            treble: base.treble ?? 0
        };
        for (const key in pending)
            merged[key] = pending[key];
        NothingHeadphones.setCustomEq(merged.bass, merged.mid, merged.treble);
    }

    /** Send slider values still waiting on their debounce timer. */
    function flushPending(): void {
        if (!NothingHeadphones.ready) {
            // The session was released, failed or never finished opening while
            // a debounce was pending. Drop it: writing later could land on the
            // next session (or on a closed one) with stale values.
            bandFlush.stop();
            customFlush.stop();
            dialog._pendingBands = ({});
            dialog._pendingCustom = ({});
            return;
        }
        dialog.flushBands();
        dialog.flushCustom();
    }

    Timer {
        id: bandFlush
        interval: 250
        onTriggered: dialog.flushPending()
    }

    Timer {
        id: customFlush
        interval: 250
        onTriggered: dialog.flushPending()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 14

        // --- header -----------------------------------------------------------

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            MaterialShapeWrappedMaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                text: dialog.earbuds ? "earbuds" : "headphones"
                iconSize: 24
                padding: 10
                shape: MaterialShape.Shape.Cookie7Sided
                color: Appearance.colors.colPrimaryContainer
                colSymbol: Appearance.colors.colOnPrimaryContainer
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: NothingHeadphones.device?.name ?? (dialog.earbuds ? Translation.tr("CMF Buds Pro 2") : Translation.tr("Nothing Headphone (1)"))
                    font.family: Appearance.font.family.title
                    font.pixelSize: Appearance.font.pixelSize.title
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnSurface
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                    text: {
                        if (NothingHeadphones.failed)
                            return Translation.tr("Controls closed");
                        if (NothingHeadphones.connecting)
                            return Translation.tr("Connecting…");
                        if (NothingHeadphones.loading)
                            return Translation.tr("Reading settings…");
                        const parts = [];
                        if (dialog.state?.firmware)
                            parts.push(Translation.tr("Firmware %1").arg(dialog.state.firmware));
                        if (dialog.state?.codec)
                            parts.push(dialog.state.codec);
                        return parts.length > 0 ? parts.join(" · ") : Translation.tr("Bluetooth audio");
                    }
                }
            }

            // A dead session keeps its last state for context, but a stale
            // battery next to an error banner reads as still connected.
            RowLayout {
                visible: !NothingHeadphones.failed
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                Repeater {
                    model: dialog.batteryCells

                    Rectangle {
                        id: batteryPill
                        required property var modelData
                        readonly property var cell: dialog.earbuds
                            ? (dialog.state?.batteries?.[modelData.key] ?? ({}))
                            : (dialog.state?.battery ?? ({}))
                        visible: (cell.level ?? -1) >= 0
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredHeight: 26
                        implicitWidth: pillRow.implicitWidth + 12
                        radius: Appearance.rounding.full
                        color: Appearance.colors.colSecondaryContainer

                        RowLayout {
                            id: pillRow
                            anchors.centerIn: parent
                            spacing: 3

                            MaterialSymbol {
                                iconSize: 15
                                color: Appearance.colors.colOnSecondaryContainer
                                text: dialog.batteryIcon(batteryPill.cell.level ?? 0,
                                    batteryPill.cell.charging === true)
                            }

                            StyledText {
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.variableAxes: ({ "wght": 600 })
                                color: Appearance.colors.colOnSecondaryContainer
                                text: (batteryPill.modelData.label.length > 0
                                        ? batteryPill.modelData.label + " " : "")
                                    + (batteryPill.cell.level ?? 0) + "%"
                            }
                        }
                    }
                }
            }

            RippleButton {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 34
                implicitHeight: 34
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colLayer3
                colBackgroundHover: Appearance.colors.colLayer3Hover
                colRipple: Appearance.colors.colLayer3Active
                onClicked: NothingHeadphones.dismiss()

                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "close"
                    iconSize: 18
                    color: Appearance.colors.colOnLayer3
                }
            }
        }

        // --- error / connection banner ----------------------------------------

        Rectangle {
            visible: NothingHeadphones.error.length > 0
            Layout.fillWidth: true
            implicitHeight: errorRow.implicitHeight + 20
            radius: Appearance.rounding.normal
            color: Appearance.colors.colErrorContainer

            RowLayout {
                id: errorRow
                anchors {
                    fill: parent
                    leftMargin: 14
                    rightMargin: 10
                }
                spacing: 8

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: "error"
                    iconSize: 18
                    color: Appearance.colors.colOnErrorContainer
                }

                StyledText {
                    Layout.fillWidth: true
                    text: NothingHeadphones.error
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnErrorContainer
                    wrapMode: Text.WordWrap
                }

                DialogButton {
                    visible: NothingHeadphones.failed
                    buttonText: Translation.tr("Retry")
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    colRipple: Appearance.colors.colPrimaryActive
                    colText: Appearance.colors.colOnPrimary
                    onClicked: NothingHeadphones.retry()
                }
            }
        }

        Rectangle {
            visible: NothingHeadphones.loading && NothingHeadphones.error.length === 0
            Layout.fillWidth: true
            implicitHeight: 44
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer3

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 14
                    rightMargin: 14
                }
                spacing: 10

                MaterialSymbol {
                    text: "sync"
                    iconSize: 18
                    color: Appearance.colors.colPrimary

                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 1400
                        loops: Animation.Infinite
                        running: NothingHeadphones.loading
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: NothingHeadphones.connecting
                        ? Translation.tr("Opening the control channel…")
                        : dialog.earbuds
                            ? Translation.tr("Reading the earbud settings…")
                            : Translation.tr("Reading the headphone settings…")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer3
                }
            }
        }

        // --- scrollable body --------------------------------------------------

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 180
            // No control may be touched before the connect ack or after a
            // failure; the banner above owns Retry. The whole body dims, not
            // only the chips, so switches and sliders cannot look live.
            enabled: NothingHeadphones.ready
            opacity: enabled ? 1 : 0.5

            StyledFlickable {
                id: body
                anchors.fill: parent
                clip: true
                contentHeight: bodyColumn.implicitHeight
                interactive: contentHeight > height

                ColumnLayout {
                    id: bodyColumn
                    width: body.width
                    spacing: 14

                    // --- noise control ----------------------------------------
                    BrandSectionHeader {
                        title: Translation.tr("Noise control")
                        iconName: typeof dialog.state?.anc === "string"
                            ? (dialog.state.anc === "transparency"
                                ? "anc_transparent"
                                : dialog.ancActive ? "anc_on" : "anc_off")
                            : ""
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        AncChip {
                            buttonText: Translation.tr("Off")
                            iconName: "anc_off"
                            selected: dialog.state?.anc === "off"
                            onClicked: NothingHeadphones.setAnc("off")
                        }
                        AncChip {
                            buttonText: Translation.tr("Transparency")
                            iconName: "anc_transparent"
                            selected: dialog.state?.anc === "transparency"
                            onClicked: NothingHeadphones.setAnc("transparency")
                        }
                        AncChip {
                            buttonText: Translation.tr("ANC")
                            iconName: "anc_on"
                            selected: dialog.ancActive
                            // Clicking ANC while it is already on must not reset
                            // Adaptive/Low/Mid to High; it keeps the strength the
                            // device is in. From Off/Transparency, High is the
                            // default the app uses.
                            onClicked: NothingHeadphones.setAnc(
                                dialog.ancActive ? dialog.state.anc : "high")
                        }
                    }

                    RowLayout {
                        visible: dialog.ancActive
                        Layout.fillWidth: true
                        spacing: 10

                        StyledText {
                            text: Translation.tr("ANC strength")
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnSurfaceVariant
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: [
                                    { mode: "low", label: Translation.tr("Low") },
                                    { mode: "mid", label: Translation.tr("Mid") },
                                    { mode: "high", label: Translation.tr("High") },
                                    { mode: "adaptive", label: Translation.tr("Adaptive") }
                                ]

                                ChoiceChip {
                                    required property var modelData
                                    buttonText: modelData.label
                                    selected: dialog.state?.anc === modelData.mode
                                    onClicked: NothingHeadphones.setAnc(modelData.mode)
                                }
                            }
                        }
                    }

                    Divider {}

                    // --- equalizer --------------------------------------------
                    WindowDialogSectionHeader {
                        Layout.fillWidth: true
                        text: Translation.tr("Equalizer")
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: dialog.eqPresets

                            ChoiceChip {
                                required property var modelData
                                buttonText: modelData.label
                                selected: dialog.displayedPreset === modelData.code
                                onClicked: NothingHeadphones.setEqPreset(modelData.code)
                            }
                        }
                        ChoiceChip {
                            visible: !dialog.earbuds
                            buttonText: Translation.tr("Advanced")
                            // The advanced flag has one owner (0xC04C); the
                            // preset number must not decide this chip.
                            selected: dialog.advanced
                            onClicked: NothingHeadphones.setAdvancedEnabled(true)
                        }
                    }

                    ColumnLayout {
                        visible: dialog.customVisible
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: [
                                { part: "bass", label: Translation.tr("Bass") },
                                { part: "mid", label: Translation.tr("Mid") },
                                { part: "treble", label: Translation.tr("Treble") }
                            ]

                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10

                                StyledText {
                                    Layout.preferredWidth: 56
                                    text: modelData.label
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colOnSurfaceVariant
                                }

                                StyledSlider {
                                    id: customSlider
                                    Layout.fillWidth: true
                                    configuration: StyledSlider.Configuration.XS
                                    from: -6
                                    to: 6
                                    stepSize: 0.5
                                    usePercentTooltip: false
                                    property string part: modelData.part
                                    property real reportedGain: dialog.state?.eq?.custom?.[modelData.part] ?? 0

                                    Binding on value {
                                        value: customSlider.reportedGain
                                        restoreMode: Binding.RestoreNone
                                        when: !customSlider.pressed
                                    }

                                    onMoved: dialog.queueCustom(customSlider.part, customSlider.value)
                                }

                                StyledText {
                                    Layout.preferredWidth: 58
                                    horizontalAlignment: Text.AlignRight
                                    text: dialog.formatGain(modelData.part === "bass" ? (dialog.state?.eq?.custom?.bass ?? 0)
                                        : modelData.part === "mid" ? (dialog.state?.eq?.custom?.mid ?? 0)
                                        : (dialog.state?.eq?.custom?.treble ?? 0))
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnSurfaceVariant
                                }
                            }
                        }
                    }

                    Divider {
                        visible: !dialog.earbuds
                    }

                    // --- advanced EQ ------------------------------------------
                    RowLayout {
                        visible: !dialog.earbuds
                        Layout.fillWidth: true
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            WindowDialogSectionHeader {
                                Layout.fillWidth: true
                                text: Translation.tr("Advanced EQ")
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: dialog.spatialActive
                                text: Translation.tr("Turn Spatial audio off to use Advanced EQ.")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                                wrapMode: Text.WordWrap
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: dialog.advanced && !dialog.spatialActive
                                text: Translation.tr("Input gain %1").arg(dialog.formatGain(dialog.state?.advanced?.total ?? 0))
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                        }

                        StyledSwitch {
                            id: advancedSwitch
                            Layout.alignment: Qt.AlignVCenter
                            enabled: !dialog.spatialActive

                            Binding on checked {
                                value: dialog._advancedOptimistic
                                    ? dialog._advancedRequested
                                    : dialog.advanced
                                restoreMode: Binding.RestoreNone
                                when: !advancedSwitch.pressed
                            }

                            onToggled: {
                                dialog._advancedRequested = checked;
                                dialog._advancedOptimistic = true;
                                advancedOptimisticTimeout.restart();
                                NothingHeadphones.setAdvancedEnabled(checked);
                            }

                            Timer {
                                id: advancedOptimisticTimeout
                                interval: 1200
                                onTriggered: dialog._advancedOptimistic = false
                            }

                            Connections {
                                target: NothingHeadphones

                                function onStateChanged() {
                                    if (dialog._advancedOptimistic
                                            && dialog.advanced === dialog._advancedRequested)
                                        dialog._advancedOptimistic = false;
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: dialog.advanced && !dialog.earbuds
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: dialog.state?.advanced?.bands ?? []

                            RowLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 10

                                StyledText {
                                    Layout.preferredWidth: 62
                                    text: dialog.formatFrequency(modelData.frequency)
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnSurfaceVariant
                                }

                                StyledSlider {
                                    id: bandSlider
                                    Layout.fillWidth: true
                                    configuration: StyledSlider.Configuration.XS
                                    from: -12
                                    to: 12
                                    stepSize: 0.5
                                    usePercentTooltip: false
                                    property int bandIndex: index
                                    property real reportedGain: modelData.gain

                                    Binding on value {
                                        value: bandSlider.reportedGain
                                        restoreMode: Binding.RestoreNone
                                        when: !bandSlider.pressed
                                    }

                                    onMoved: dialog.queueBand(bandSlider.bandIndex, bandSlider.value)
                                }

                                StyledText {
                                    Layout.preferredWidth: 58
                                    horizontalAlignment: Text.AlignRight
                                    text: dialog.formatGain(modelData.gain)
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnSurfaceVariant
                                }
                            }
                        }
                    }

                    Divider {}

                    // --- bass enhance -----------------------------------------
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            BrandSectionHeader {
                                title: Translation.tr("Bass enhance")
                                iconName: typeof dialog.state?.bass?.enabled === "boolean"
                                    ? (dialog.state.bass.enabled ? "bass_on" : "bass_off")
                                    : ""
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: dialog.spatialActive
                                text: Translation.tr("Turn Spatial audio off to enable Bass enhance.")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                                wrapMode: Text.WordWrap
                            }
                        }

                        StyledSwitch {
                            id: bassSwitch
                            Layout.alignment: Qt.AlignVCenter
                            enabled: !dialog.spatialActive

                            Binding on checked {
                                value: dialog._bassOptimistic
                                    ? dialog._bassRequested
                                    : dialog.state?.bass?.enabled === true
                                restoreMode: Binding.RestoreNone
                                when: !bassSwitch.pressed
                            }

                            onToggled: {
                                dialog._bassRequested = checked;
                                dialog._bassOptimistic = true;
                                bassOptimisticTimeout.restart();
                                NothingHeadphones.setBass(checked, dialog.state?.bass?.level ?? 2);
                            }

                            Timer {
                                id: bassOptimisticTimeout
                                interval: 1200
                                onTriggered: dialog._bassOptimistic = false
                            }

                            Connections {
                                target: NothingHeadphones

                                function onStateChanged() {
                                    if (dialog._bassOptimistic
                                            && (dialog.state?.bass?.enabled === true) === dialog._bassRequested)
                                        dialog._bassOptimistic = false;
                                }
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        visible: dialog.state?.bass?.enabled === true
                        enabled: !dialog.spatialActive
                        spacing: 6

                        Repeater {
                            model: [1, 2, 3, 4, 5]

                                                            ChoiceChip {
                                    required property int modelData
                                    buttonText: "L" + modelData
                                    selected: dialog.state?.bass?.level === modelData
                                    onClicked: NothingHeadphones.setBass(true, modelData)
                                }
                        }
                    }

                    Divider {}

                    // --- spatial audio ----------------------------------------
                    WindowDialogSectionHeader {
                        Layout.fillWidth: true
                        text: Translation.tr("Spatial audio")
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: dialog.spatialBlocked
                        text: dialog.state?.bass?.enabled === true
                            ? Translation.tr("Turn off Bass enhance before enabling Spatial audio.")
                            : Translation.tr("Turn off Advanced EQ before enabling Spatial audio.")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        wrapMode: Text.WordWrap
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        ChoiceChip {
                            buttonText: Translation.tr("Off")
                            selected: dialog.state?.spatial === "off"
                            onClicked: NothingHeadphones.setSpatial("off")
                        }
                        ChoiceChip {
                            buttonText: Translation.tr("Fixed")
                            selected: dialog.state?.spatial === "fixed"
                            onClicked: NothingHeadphones.setSpatial("fixed")
                        }
                        ChoiceChip {
                            visible: !dialog.earbuds
                            buttonText: Translation.tr("Head tracked")
                            selected: dialog.state?.spatial === "head"
                            onClicked: NothingHeadphones.setSpatial("head")
                        }
                    }

                    Divider {}

                    // --- comfort toggles --------------------------------------
                    WindowDialogSectionHeader {
                        Layout.fillWidth: true
                        text: Translation.tr("Comfort")
                    }

                    ToggleRow {
                        label: Translation.tr("In-ear detection")
                        description: dialog.earbuds
                            ? Translation.tr("Pause when an earbud is taken out.")
                            : Translation.tr("Pause when the headphones are taken off.")
                        value: dialog.state?.inEar === true
                        onToggled: (enabled) => NothingHeadphones.setInEar(enabled)
                    }

                    ToggleRow {
                        label: Translation.tr("Low latency")
                        description: Translation.tr("Favour timing over stability.")
                        value: dialog.state?.latency === true
                        onToggled: (enabled) => NothingHeadphones.setLatency(enabled)
                    }

                    ToggleRow {
                        visible: !dialog.earbuds
                        label: Translation.tr("Personal sound")
                        description: Translation.tr("Adapt the sound to your hearing.")
                        value: dialog.state?.personalSound === true
                        onToggled: (enabled) => NothingHeadphones.setPersonalSound(enabled)
                    }

                    Divider {}

                    // --- gestures ---------------------------------------------
                    WindowDialogSectionHeader {
                        Layout.fillWidth: true
                        text: Translation.tr("Gestures")
                    }

                    ColumnLayout {
                        visible: !dialog.earbuds
                        Layout.fillWidth: true
                        spacing: 4

                            StyledText {
                                Layout.leftMargin: 4
                                text: Translation.tr("Single press")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnSurface
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: dialog.generalActions

                                    ChoiceChip {
                                        required property var modelData
                                        buttonText: modelData.label
                                        selected: dialog.state?.gestures?.single === modelData.code
                                        onClicked: NothingHeadphones.setGesture("single", modelData.code)
                                    }
                                }
                            }
                    }

                    ColumnLayout {
                        visible: !dialog.earbuds
                        Layout.fillWidth: true
                        spacing: 4

                            StyledText {
                                Layout.leftMargin: 4
                                text: Translation.tr("Press and hold")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnSurface
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: dialog.generalActions

                                    ChoiceChip {
                                        required property var modelData
                                        buttonText: modelData.label
                                        selected: dialog.state?.gestures?.hold === modelData.code
                                        onClicked: NothingHeadphones.setGesture("hold", modelData.code)
                                    }
                                }
                            }
                    }

                    ColumnLayout {
                        visible: !dialog.earbuds
                        Layout.fillWidth: true
                        spacing: 4

                            StyledText {
                                Layout.leftMargin: 4
                                text: Translation.tr("Roller press and hold")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnSurface
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                                                    Repeater {
                                    model: dialog.rollerActions

                                    ChoiceChip {
                                        required property var modelData
                                        buttonText: modelData.label
                                        selected: dialog.state?.gestures?.roller === modelData.code
                                        onClicked: NothingHeadphones.setGesture("roller", modelData.code)
                                    }
                                }
                            }
                    }

                    ColumnLayout {
                        visible: dialog.earbuds
                        Layout.fillWidth: true
                        spacing: 10

                        Repeater {
                            model: dialog.earbudGestureRows

                            ColumnLayout {
                                id: gestureRow
                                required property var modelData
                                readonly property string control: modelData.control
                                Layout.fillWidth: true
                                spacing: 4

                                StyledText {
                                    Layout.leftMargin: 4
                                    text: modelData.label
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colOnSurface
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: gestureRow.modelData.actions

                                        ChoiceChip {
                                            required property var modelData
                                            buttonText: modelData.label
                                            selected: dialog.state?.gestures?.[gestureRow.control] === modelData.code
                                            onClicked: NothingHeadphones.setGesture(gestureRow.control, modelData.code)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        text: Translation.tr("Closing this popup keeps the control channel open. It stops when Bluetooth disconnects or you release the controls.")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }

        // --- footer -----------------------------------------------------------

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            DialogButton {
                buttonText: Translation.tr("Release controls")
                onClicked: NothingHeadphones.release()
            }

            Item {
                Layout.fillWidth: true
            }

            DialogButton {
                buttonText: Translation.tr("Hide")
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                colRipple: Appearance.colors.colPrimaryActive
                colText: Appearance.colors.colOnPrimary
                onClicked: NothingHeadphones.dismiss()
            }
        }

        // --- small components -------------------------------------------------

        component Divider: Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            implicitHeight: 1
            color: Appearance.colors.colOutline
            opacity: 0.5
        }

        // A WindowDialogSectionHeader with an optional leading brand icon.
        component BrandSectionHeader: RowLayout {
            id: sectionHeader
            property string title
            property string iconName: ""

            Layout.fillWidth: true
            spacing: 6

            BrandIcon {
                Layout.alignment: Qt.AlignVCenter
                name: sectionHeader.iconName
                iconSize: 18
                color: Appearance.colors.colOnSurfaceVariant
            }

            WindowDialogSectionHeader {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: sectionHeader.title
            }
        }

        // A ChoiceChip with a leading brand icon. Kept separate from the
        // shared DialogButton-based ChoiceChip so the text-only chips keep
        // their existing behaviour.
        component AncChip: RippleButton {
            id: chip
            property bool selected: false
            required property string iconName

            padding: 12
            implicitHeight: 36
            implicitWidth: chipRow.implicitWidth + chip.padding * 2
            buttonRadius: Appearance?.rounding.full ?? 9999

            colBackground: chip.selected ? Appearance.colors.colPrimary : Appearance.colors.colLayer3
            colBackgroundHover: chip.selected ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer3Hover
            colRipple: chip.selected ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer3Active

            readonly property color chipTextColor: chip.selected
                ? Appearance.colors.colOnPrimary
                : Appearance.colors.colOnLayer3

            contentItem: RowLayout {
                id: chipRow
                anchors.fill: parent
                anchors.leftMargin: chip.padding
                anchors.rightMargin: chip.padding
                spacing: 6

                BrandIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: chip.iconName
                    iconSize: 16
                    color: chip.chipTextColor
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: chip.buttonText
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Appearance?.font.pixelSize.small ?? 12
                    color: chip.chipTextColor

                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                }
            }
        }

        component ChoiceChip: DialogButton {
            id: chip
            property bool selected: false

            padding: 12
            colBackground: chip.selected ? Appearance.colors.colPrimary : Appearance.colors.colLayer3
            colBackgroundHover: chip.selected ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer3Hover
            colRipple: chip.selected ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer3Active
            colText: chip.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
        }

        component ToggleRow: RowLayout {
            id: toggleRow
            property string label
            property string description
            property bool value
            signal toggled(bool enabled)

            property bool _optimistic: false
            property bool _requested: false
            readonly property bool shownValue: _optimistic ? _requested : value

            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: toggleRow.label
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: toggleRow.description.length > 0
                    text: toggleRow.description
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.WordWrap
                }
            }

            StyledSwitch {
                id: toggleSwitch
                Layout.alignment: Qt.AlignVCenter

                Binding on checked {
                    value: toggleRow.shownValue
                    restoreMode: Binding.RestoreNone
                    when: !toggleSwitch.pressed
                }

                onToggled: {
                    toggleRow._requested = checked;
                    toggleRow._optimistic = true;
                    toggleOptimisticTimeout.restart();
                    toggleRow.toggled(checked);
                }

                Timer {
                    id: toggleOptimisticTimeout
                    interval: 1200
                    onTriggered: toggleRow._optimistic = false
                }

                Connections {
                    target: NothingHeadphones

                    function onStateChanged() {
                        if (toggleRow._optimistic && toggleRow.value === toggleRow._requested)
                            toggleRow._optimistic = false;
                    }
                }
            }
        }
    }
}

