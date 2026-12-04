import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * Places rail for the picker: local folders plus every paired KDE Connect
 * phone, its shared storages and the shortcuts that actually exist on the
 * device (Camera, Pictures, Downloads, …).
 */
Rectangle {
    id: root

    implicitWidth: 232
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    readonly property var rows: root._buildRows()

    function _buildRows() {
        const list = []
        list.push({ type: "header", label: Translation.tr("This computer") })
        const places = [
            { label: Translation.tr("Home"), icon: "home", path: FileUtils.trimFileProtocol(Directories.home) },
            { label: Translation.tr("Pictures"), icon: "image", path: FileUtils.trimFileProtocol(Directories.pictures) },
            { label: Translation.tr("Downloads"), icon: "download", path: FileUtils.trimFileProtocol(Directories.downloads) },
            { label: Translation.tr("Documents"), icon: "docs", path: FileUtils.trimFileProtocol(Directories.documents) },
            { label: Translation.tr("Videos"), icon: "movie", path: FileUtils.trimFileProtocol(Directories.videos) },
            { label: Translation.tr("Music"), icon: "music_note", path: FileUtils.trimFileProtocol(Directories.music) },
            { label: Translation.tr("File system"), icon: "hard_drive", path: "/" }
        ]
        for (const place of places) list.push({ type: "place", label: place.label, icon: place.icon, path: place.path })

        if (!FilePickerService.phoneAvailable) {
            list.push({ type: "header", label: Translation.tr("Phone") })
            list.push({
                type: "status",
                label: FilePickerService.phoneError || Translation.tr("KDE Connect unavailable"),
                icon: "cloud_off"
            })
            return list
        }
        if (FilePickerService.devices.length === 0) {
            list.push({ type: "header", label: Translation.tr("Phone") })
            list.push({ type: "status", label: Translation.tr("No paired phones"), icon: "phonelink_erase" })
            return list
        }

        const mountingId = FilePickerService.mountingId
        list.push({ type: "header", label: Translation.tr("Phone") })
        for (const device of FilePickerService.devices) {
            list.push({ type: "device", label: device.name, icon: "smartphone", device: device })
            if (!device.reachable) {
                list.push({ type: "status", label: Translation.tr("Offline"), icon: "cloud_off", device: device })
                continue
            }
            if (!device.mounted) {
                list.push({
                    type: "mount",
                    label: mountingId === device.id
                        ? Translation.tr("Mounting…")
                        : (device.error ? Translation.tr("Reconnect") : Translation.tr("Mount storage")),
                    icon: mountingId === device.id ? "hourglass" : "refresh",
                    device: device
                })
                continue
            }
            list.push({ type: "recent", label: Translation.tr("Recent photos"), icon: "photo_library", device: device })
            for (const storage of (device.storages || [])) {
                for (const shortcut of (storage.shortcuts || [])) {
                    list.push({
                        type: "phonePlace",
                        label: shortcut.label,
                        icon: root._iconForShortcut(shortcut.label),
                        path: shortcut.path,
                        device: device
                    })
                }
            }
        }
        return list
    }

    function _iconForShortcut(label) {
        switch (String(label).toLowerCase()) {
        case "camera": return "photo_camera"
        case "screenshots": return "screenshot_monitor"
        case "pictures": return "image"
        case "downloads": return "download"
        case "movies": return "movie"
        case "recordings": return "mic"
        case "whatsapp images": return "chat"
        default: return "folder"
        }
    }

    function _isCurrent(row) {
        if (row.type === "recent")
            return FilePickerService.virtualRecent && FilePickerService.deviceId === row.device.id
        if (row.type === "device")
            return FilePickerService.deviceId === row.device.id && !FilePickerService.virtualRecent
        if (row.type === "phonePlace")
            return !FilePickerService.virtualRecent
                && FilePickerService.deviceId === row.device.id
                && FilePickerService.currentPath === row.path
        if (row.type === "place")
            return !FilePickerService.onPhone && FilePickerService.currentPath === row.path
        return false
    }

    function _activate(row) {
        switch (row.type) {
        case "place": FilePickerService.navigate(row.path); break
        case "phonePlace": FilePickerService.openStorage(row.device.id, row.path); break
        case "device": FilePickerService.openDevice(row.device.id); break
        case "recent": FilePickerService.openRecent(row.device.id); break
        case "mount": FilePickerService.mountDevice(row.device.id); break
        }
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 8
        clip: true
        contentHeight: rail.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: StyledScrollBar { visible: parent.interactive }

        Column {
            id: rail
            width: parent.width
            spacing: 2

            Repeater {
                model: root.rows

                delegate: Item {
                    id: rowItem
                    required property var modelData
                    width: rail.width
                    height: modelData.type === "header" ? 34 : 36

                    StyledText {
                        visible: rowItem.modelData.type === "header"
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: rowItem.modelData.label
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colSubtext
                    }

                    Rectangle {
                        id: rowBackground
                        visible: rowItem.modelData.type !== "header"
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: Appearance.rounding.small
                        color: root._isCurrent(rowItem.modelData)
                            ? Appearance.colors.colSecondaryContainer
                            : (rowMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 10

                            MaterialSymbol {
                                text: rowItem.modelData.icon || "folder"
                                iconSize: 19
                                fill: root._isCurrent(rowItem.modelData) ? 1 : 0
                                color: root._isCurrent(rowItem.modelData)
                                    ? Appearance.colors.colOnSecondaryContainer
                                    : Appearance.colors.colOnLayer1Inactive
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: rowItem.modelData.label
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: root._isCurrent(rowItem.modelData)
                                    ? Appearance.colors.colOnSecondaryContainer
                                    : Appearance.colors.colOnLayer1
                            }

                            MaterialSymbol {
                                visible: rowItem.modelData.type === "device" && rowItem.modelData.device.mounted
                                    && rowItem.modelData.device.reachable
                                text: "check_circle"
                                iconSize: 14
                                fill: 1
                                color: Appearance.colors.colPrimary
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: rowItem.modelData.type !== "status"
                            enabled: rowItem.modelData.type !== "status"
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._activate(rowItem.modelData)
                        }
                    }
                }
            }
        }
    }
}
