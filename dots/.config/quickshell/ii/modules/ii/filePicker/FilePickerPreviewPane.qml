import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

/**
 * Right-hand preview: a large look at the focused photo, its real dimensions
 * (read while the thumbnail was generated) and where it lives.
 */
Rectangle {
    id: root

    implicitWidth: 300
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    readonly property var entry: FilePickerService.focusedEntry
    readonly property var info: root.entry ? FilePickerService.thumbInfo(root.entry) : null
    readonly property string thumb: root.entry ? FilePickerService.thumbSource(root.entry) : ""
    readonly property bool isFolder: root.entry ? root.entry.isDir : false

    Connections {
        target: FilePickerService
        function onFocusPathChanged() {
            if (FilePickerService.focusedEntry) FilePickerService.requestThumb(FilePickerService.focusedEntry)
        }

    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        StyledText {
            text: Translation.tr("Preview")
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.DemiBold
            color: Appearance.colors.colSubtext
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 232
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer2
            clip: true

            Image {
                id: previewImage
                anchors.fill: parent
                anchors.margins: 6
                visible: root.thumb !== "" && status === Image.Ready
                source: root.thumb
                asynchronous: true
                cache: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(width * 2, height * 2)
            }

            Image {
                id: fallbackImage
                anchors.fill: parent
                anchors.margins: 6
                visible: root.info !== null && root.info.thumb === "" && status === Image.Ready
                source: root.info !== null && root.info.thumb === "" && root.entry ? "file://" + root.entry.path : ""
                asynchronous: true
                cache: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(width * 2, height * 2)
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: !previewImage.visible && !fallbackImage.visible
                text: root.entry ? FilePickerService.iconFor(root.entry) : "photo_library"
                iconSize: 64
                color: Appearance.colors.colOnLayer1Inactive
                opacity: 0.6
            }

            MaterialSymbol {
                visible: root.entry && root.entry.kind === "video"
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 10
                text: "play_circle"
                iconSize: 26
                fill: 1
                color: Appearance.colors.colPrimary
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: root.entry ? root.entry.name : Translation.tr("Nothing selected")
            elide: Text.ElideMiddle
            maximumLineCount: 1
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer1
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.entry !== null
            text: root.entry
                ? [FilePickerService.kindLabel(root.entry),
                   FilePickerService.formatSize(root.entry.size),
                   FilePickerService.dimensionsFor(root.entry),
                   FilePickerService.formatDuration(root.info?.duration || 0)]
                    .filter(part => part !== "").join(" · ")
                : ""
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.entry !== null && root.entry.mtime > 0
            text: root.entry ? FilePickerService.formatDate(root.entry.mtime) : ""
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.entry !== null
            text: root.entry ? root.entry.path : ""
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 3
            elide: Text.ElideMiddle
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.family: Appearance.font.family.monospace
            color: Appearance.colors.colSubtext
        }

        Item { Layout.fillHeight: true }

        Rectangle {
            Layout.fillWidth: true
            visible: FilePickerService.onPhone && root.entry !== null && !root.isFolder
            implicitHeight: phoneNote.implicitHeight + 20
            radius: Appearance.rounding.small
            color: Appearance.colors.colSecondaryContainer

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                MaterialSymbol {
                    text: "download_for_offline"
                    iconSize: 18
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledText {
                    id: phoneNote
                    Layout.fillWidth: true
                    text: Translation.tr("Lives on %1. A copy is saved here when you select it.").arg(FilePickerService.deviceName)
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
        }
    }
}
