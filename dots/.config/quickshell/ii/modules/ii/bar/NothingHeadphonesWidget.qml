import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * Bar presence for a connected Nothing Headphone (1) or CMF Buds Pro 2.
 *
 * The widget only reads the normal Bluetooth link — it never opens the vendor
 * RFCOMM channel by itself, because doing so pauses playback on the device.
 * Clicking it is the explicit action that may start the control helper; the
 * controls then show in a popup anchored here, not in a full-screen dialog.
 *
 * Once the helper exists, hovering the icon peeks at the controls again without
 * reopening the socket. The widget collapses its whole bar group while no
 * supported device is connected, so the bar reflows instead of leaving an
 * empty pill behind.
 */
MouseArea {
    id: root
    property bool vertical: false

    readonly property var device: NothingHeadphones.mock
        ? NothingHeadphones.mockDevice
        : (BluetoothStatus.connectedDevices.find(device => NothingHeadphones.isTarget(device)) ?? null)
    readonly property bool present: root.device !== null
    readonly property bool batteryKnown: root.device?.batteryAvailable === true
    readonly property int batteryPercent: Math.round((root.device?.battery ?? 0) * 100)
    readonly property bool earbuds: NothingHeadphones.modelFor(root.device) === "B172"

    visible: root.present
    implicitWidth: root.present
        ? (root.vertical ? Appearance.sizes.verticalBarWidth : horizontalRow.implicitWidth + 10)
        : 0
    implicitHeight: root.present ? Appearance.sizes.barHeight : 0
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    Component.onCompleted: root.updateVisibility()
    onPresentChanged: root.updateVisibility()

    // Re-show a live, dismissed or failed session. None of those phases can
    // start a process, so hovering never opens RFCOMM. A "closed" phase does
    // start one, so hover leaves it alone.
    onEntered: {
        if (!root.present)
            return;
        const phase = NothingHeadphones.phase;
        if (phase === "open" || phase === "dismissed" || phase === "error")
            NothingHeadphones.openFor(root.device);
    }

    onClicked: {
        if (!root.device)
            return;
        // A failed session stays put: clicking the icon brings the error card
        // and its Retry back instead of hiding it behind a second click.
        if (NothingHeadphones.open && NothingHeadphones.phase !== "error")
            NothingHeadphones.dismiss();
        else
            NothingHeadphones.openFor(root.device);
    }

    function updateVisibility(): void {
        // The bar item wrapper owns the pill; hiding only this item would leave
        // an empty group behind.
        if (typeof rootItem !== "undefined")
            rootItem.toggleVisible(root.present);
        root.visible = root.present;
    }

    RowLayout {
        id: horizontalRow
        anchors.centerIn: parent
        spacing: 4
        visible: !root.vertical

        MaterialSymbol {
            Layout.alignment: Qt.AlignVCenter
            text: root.earbuds ? "earbuds" : "headphones"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer1
        }

        StyledText {
            Layout.alignment: Qt.AlignVCenter
            visible: root.batteryKnown
            text: root.batteryPercent + "%"
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 0
        visible: root.vertical

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: root.earbuds ? "earbuds" : "headphones"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer1
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            visible: root.batteryKnown
            text: root.batteryPercent + "%"
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colOnLayer1
        }
    }

    NothingHeadphonesPopup {
        hoverTarget: root
    }
}
