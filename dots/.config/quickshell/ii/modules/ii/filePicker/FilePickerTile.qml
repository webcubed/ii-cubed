import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

/**
 * One file or folder in the picker grid.
 *
 * Photos and videos show a cached thumbnail; everything else gets a kind icon.
 * A single click selects a file (photo-picker style, no modifier needed) or
 * enters a folder; a double click picks that one file immediately.
 */
Item {
    id: root
    required property var entry

    readonly property bool isFolder: root.entry ? root.entry.isDir : false
    readonly property bool selected: root.entry ? FilePickerService.isSelected(root.entry.path) : false
    readonly property bool focused: root.entry ? FilePickerService.focusPath === root.entry.path : false
    readonly property var thumbInfo: root.entry ? FilePickerService.thumbInfo(root.entry) : null
    readonly property string thumbSource: root.entry ? FilePickerService.thumbSource(root.entry) : ""
    readonly property bool hasThumb: root.thumbSource !== "" && thumbnail.status === Image.Ready
    readonly property bool wantsThumb: root.entry && !root.isFolder
        && (root.entry.kind === "image" || root.entry.kind === "video")
    readonly property bool thumbPending: root.wantsThumb && !root.hasThumb
        && FilePickerService.thumbPending(root.entry)
    readonly property bool thumbFailed: root.thumbInfo !== null && root.thumbInfo.thumb === ""
        && (root.entry.kind === "image" || root.entry.kind === "video")

    signal activated

    implicitWidth: 160
    implicitHeight: 214

    Component.onCompleted: if (root.entry) FilePickerService.requestThumb(root.entry)

    onEntryChanged: {
        if (root.entry) FilePickerService.requestThumb(root.entry)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.margins: 4
        radius: Appearance.rounding.normal
        color: root.selected
            ? Appearance.colors.colPrimaryContainer
            : (mouseArea.containsMouse || root.focused ? Appearance.colors.colLayer1Hover : "transparent")
        border.width: root.focused ? 1 : 0
        border.color: Appearance.colors.colPrimary
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6

            Rectangle {
                id: thumbBox
                Layout.fillWidth: true
                Layout.preferredHeight: width
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                clip: true

                Rectangle {
                    id: pendingWash
                    anchors.fill: parent
                    color: Appearance.colors.colLayer2Hover
                    visible: root.thumbPending
                    opacity: 0.1
                    SequentialAnimation on opacity {
                        running: root.thumbPending
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 850; easing.type: Easing.InOutQuad }
                        NumberAnimation { to: 0.1; duration: 850; easing.type: Easing.InOutQuad }
                    }
                }

                Image {
                    id: thumbnail
                    anchors.fill: parent
                    source: root.thumbSource
                    visible: root.hasThumb
                    asynchronous: true
                    cache: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(Math.ceil(thumbBox.width * 2), Math.ceil(thumbBox.height * 2))
                    layer.enabled: root.hasThumb
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: thumbBox.width
                            height: thumbBox.height
                            radius: thumbBox.radius
                        }
                    }
                }

                // Formats ImageMagick cannot decode (some HEIC/AVIF builds) still
                // deserve a look: let Qt try the original once, at tile size.
                Image {
                    anchors.fill: parent
                    visible: root.thumbFailed && status === Image.Ready
                    source: root.thumbFailed && root.entry ? "file://" + root.entry.path : ""
                    asynchronous: true
                    cache: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(Math.ceil(thumbBox.width * 2), Math.ceil(thumbBox.height * 2))
                    layer.enabled: visible
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: thumbBox.width
                            height: thumbBox.height
                            radius: thumbBox.radius
                        }
                    }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: !root.hasThumb
                    text: root.entry ? FilePickerService.iconFor(root.entry) : "draft"
                    iconSize: Math.round(thumbBox.width * 0.28)
                    color: root.isFolder ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1Inactive
                    opacity: root.thumbPending ? 0.55 : 1
                }

                // Video length badge
                Rectangle {
                    visible: root.entry && root.entry.kind === "video" && (root.thumbInfo?.duration || 0) > 0
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.margins: 8
                    height: 20
                    width: durationLabel.implicitWidth + 18
                    radius: Appearance.rounding.verysmall
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0Base, 0.15)

                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "play_arrow"
                            iconSize: 14
                            fill: 1
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            id: durationLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: FilePickerService.formatDuration(root.thumbInfo?.duration)
                            color: Appearance.colors.colOnLayer0
                            font.pixelSize: Appearance.font.pixelSize.smallest
                        }
                    }
                }

                // Selection check
                Rectangle {
                    visible: root.selected
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 6
                    width: 24
                    height: 24
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colPrimary

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: 16
                        fill: 1
                        color: Appearance.colors.colOnPrimary
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.entry ? root.entry.name : ""
                elide: Text.ElideMiddle
                maximumLineCount: 1
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer1
                horizontalAlignment: Text.AlignLeft
            }

            StyledText {
                Layout.fillWidth: true
                text: {
                    if (!root.entry || root.entry.isDir) return ""
                    const dimensions = FilePickerService.dimensionsFor(root.entry)
                    const size = FilePickerService.formatSize(root.entry.size)
                    return dimensions !== "" ? `${size} · ${dimensions}` : size
                }
                elide: Text.ElideRight
                maximumLineCount: 1
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onEntered: if (root.entry) FilePickerService.focusPath = root.entry.path
        onClicked: {
            if (!root.entry) return
            FilePickerService.focusPath = root.entry.path
            if (root.entry.isDir) FilePickerService.navigate(root.entry.path)
            else FilePickerService.toggleSelect(root.entry)
        }
        onDoubleClicked: if (root.entry && !root.entry.isDir) root.activated()
    }
}
