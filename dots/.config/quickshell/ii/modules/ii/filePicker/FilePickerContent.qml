import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * The picker window content: places rail, thumbnail grid, preview and the
 * Select/Cancel actions. Layout mirrors a photo picker rather than a file
 * manager — previews are the point.
 */
FocusScope {
    id: root

    implicitWidth: Math.min(1200, Math.max(720, (parent ? parent.width : 1400) - 96))
    implicitHeight: Math.min(780, Math.max(520, (parent ? parent.height : 900) - 96))
    focus: true

    readonly property bool showPreview: width > 1010
    readonly property bool showSidebar: width > 760
    readonly property int columns: grid.cellWidth > 0 ? Math.max(1, Math.floor(grid.width / grid.cellWidth)) : 1

    Component.onCompleted: Qt.callLater(() => root.forceActiveFocus())

    opacity: 0
    NumberAnimation on opacity {
        from: 0
        to: 1
        duration: 160
        easing.type: Easing.OutCubic
        running: true
    }

    Keys.onPressed: event => root.handleKey(event)

    function handleKey(event) {
        if (event.key === Qt.Key_Escape) {
            if (FilePickerService.query.length > 0) FilePickerService.setQuery("")
            else FilePickerService.cancel()
            event.accepted = true
            return
        }
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_A) {
                FilePickerService.selectAllVisible()
                event.accepted = true
            } else if (event.key === Qt.Key_L) {
                searchField.forceActiveFocus()
                searchField.selectAll()
                event.accepted = true
            }
            return
        }
        if (event.modifiers & Qt.AltModifier) {
            if (event.key === Qt.Key_Left) { FilePickerService.goBack(); event.accepted = true }
            else if (event.key === Qt.Key_Right) { FilePickerService.goForward(); event.accepted = true }
            else if (event.key === Qt.Key_Up) { FilePickerService.goUp(); event.accepted = true }
            return
        }
        switch (event.key) {
        case Qt.Key_Left: grid.moveCurrent(-1); event.accepted = true; return
        case Qt.Key_Right: grid.moveCurrent(1); event.accepted = true; return
        case Qt.Key_Up: grid.moveCurrent(-root.columns); event.accepted = true; return
        case Qt.Key_Down: grid.moveCurrent(root.columns); event.accepted = true; return
        case Qt.Key_Return:
        case Qt.Key_Enter: {
            const entry = grid.currentEntry()
            // Enter confirms the selection the user built up; only a focused
            // folder (or a lone file) takes the navigate/pick shortcut.
            if (entry && entry.isDir) FilePickerService.activateEntry(entry)
            else if (FilePickerService.selectedCount > 0) FilePickerService.confirm()
            else if (entry) FilePickerService.activateEntry(entry)
            event.accepted = true
            return
        }
        case Qt.Key_Space: {
            const entry = grid.currentEntry()
            if (entry && !entry.isDir) FilePickerService.toggleSelect(entry)
            event.accepted = true
            return
        }
        case Qt.Key_Backspace: FilePickerService.goUp(); event.accepted = true; return
        case Qt.Key_Slash:
            searchField.forceActiveFocus()
            event.accepted = true
            return
        }
        if (event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
            searchField.forceActiveFocus()
            searchField.text += event.text
            searchField.cursorPosition = searchField.text.length
            event.accepted = true
        }
    }

    component Chip: Rectangle {
        id: chip
        property string label
        property string icon: ""
        property bool selected: false
        signal clicked

        implicitHeight: 32
        implicitWidth: chipRow.implicitWidth + 22
        radius: Appearance.rounding.full
        color: chip.selected
            ? Appearance.colors.colSecondaryContainer
            : (chipMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent")
        border.width: chip.selected ? 0 : 1
        border.color: Appearance.colors.colOutlineVariant

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5

            MaterialSymbol {
                visible: chip.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: chip.icon
                iconSize: 15
                color: chip.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1Inactive
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: chip.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
            }
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component IconButton: RippleButton {
        id: iconButton
        // `icon` is a FINAL AbstractButton property; glyph avoids shadowing it.
        property string glyph
        property string hint
        // The picker is driven by arrow/Enter/Escape; chrome must not steal
        // focus from the grid when it is clicked.
        focusPolicy: Qt.NoFocus
        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer1Hover
        colBackgroundActive: Appearance.colors.colLayer1Active
        colRipple: Appearance.colors.colLayer1Active
        contentItem: MaterialSymbol {
            text: iconButton.glyph
            iconSize: 20
            anchors.centerIn: parent
            color: iconButton.enabled ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnLayer1Inactive
        }
        ToolTip.visible: iconButton.hovered && iconButton.hint.length > 0
        ToolTip.text: iconButton.hint
        ToolTip.delay: 500
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Appearance.rounding.screenRounding
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colLayer0Border

        // Without this, a click on any empty part of the card falls through to
        // the scrim behind it and closes the picker.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: root.forceActiveFocus()
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ─── Header ────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.rightMargin: 14
                Layout.topMargin: 12
                Layout.bottomMargin: 4
                spacing: 12

                ColumnLayout {
                    spacing: 1
                    StyledText {
                        text: Translation.tr("Files")
                        font.pixelSize: Appearance.font.pixelSize.huge
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        text: FilePickerService.onPhone
                            ? Translation.tr("Browsing %1 with previews").arg(FilePickerService.deviceName)
                            : Translation.tr("Pick files with real previews")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtext
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: 252
                    implicitHeight: 38
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colLayer2

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 6

                        MaterialSymbol {
                            text: "search"
                            iconSize: 18
                            color: Appearance.colors.colOnLayer1Inactive
                        }

                        TextField {
                            id: searchField
                            Layout.fillWidth: true
                            placeholderText: Translation.tr("Search this folder")
                            background: Item {}
                            color: Appearance.colors.colOnLayer1
                            placeholderTextColor: Appearance.colors.colSubtext
                            selectionColor: Appearance.colors.colSecondaryContainer
                            selectedTextColor: Appearance.colors.colOnSecondaryContainer
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.small
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            onTextChanged: {
                                if (FilePickerService.query !== text) FilePickerService.setQuery(text)
                            }
                            onAccepted: {
                                if (FilePickerService.entries.length === 1)
                                    FilePickerService.activateEntry(FilePickerService.entries[0])
                                else root.forceActiveFocus()
                            }
                            Keys.onDownPressed: root.forceActiveFocus()
                            Keys.onEscapePressed: {
                                if (text.length > 0) {
                                    text = ""
                                    FilePickerService.setQuery("")
                                } else {
                                    FilePickerService.cancel()
                                }
                            }
                        }

                        IconButton {
                            visible: searchField.text.length > 0
                            glyph: "close"
                            implicitWidth: 24
                            implicitHeight: 24
                            onClicked: {
                                searchField.text = ""
                                FilePickerService.setQuery("")
                            }
                        }
                    }
                }

                IconButton {
                    glyph: "close"
                    hint: Translation.tr("Close")
                    onClicked: FilePickerService.cancel()
                }
            }

            // ─── Navigation + filters ──────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 16
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                IconButton {
                    glyph: "arrow_back"
                    enabled: FilePickerService.canGoBack
                    onClicked: FilePickerService.goBack()
                }
                IconButton {
                    glyph: "arrow_forward"
                    enabled: FilePickerService.canGoForward
                    onClicked: FilePickerService.goForward()
                }
                IconButton {
                    glyph: "arrow_upward"
                    hint: Translation.tr("Up one folder")
                    enabled: FilePickerService.canGoUp
                    onClicked: FilePickerService.goUp()
                }
                IconButton {
                    glyph: "refresh"
                    hint: Translation.tr("Refresh")
                    onClicked: FilePickerService.reload()
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colLayer1
                    clip: true

                    Flickable {
                        id: breadcrumbFlick
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        clip: true
                        contentWidth: breadcrumbRow.implicitWidth
                        interactive: contentWidth > width
                        boundsBehavior: Flickable.StopAtBounds

                        Row {
                            id: breadcrumbRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0

                            Repeater {
                                id: crumbRepeater
                                model: FilePickerService.breadcrumbs()

                                delegate: Row {
                                    id: crumbItem
                                    required property var modelData
                                    required property int index
                                    readonly property bool isLast: crumbItem.index === crumbRepeater.count - 1

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        implicitHeight: 26
                                        implicitWidth: crumbLabel.implicitWidth + (crumbItem.index === 0 ? 24 : 16)
                                        radius: Appearance.rounding.full
                                        color: crumbMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 4

                                            MaterialSymbol {
                                                visible: crumbItem.modelData.icon !== ""
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: crumbItem.modelData.icon
                                                iconSize: 15
                                                color: Appearance.colors.colOnLayer1Inactive
                                            }
                                            StyledText {
                                                id: crumbLabel
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: crumbItem.modelData.label
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                font.weight: crumbItem.isLast ? Font.DemiBold : Font.Normal
                                                color: crumbItem.isLast ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnLayer1Inactive
                                            }
                                        }

                                        MouseArea {
                                            id: crumbMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: FilePickerService.navigate(crumbItem.modelData.path)
                                        }
                                    }

                                    MaterialSymbol {
                                        visible: !crumbItem.isLast
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "chevron_right"
                                        iconSize: 16
                                        color: Appearance.colors.colOnLayer1Inactive
                                    }
                                }
                            }
                        }
                    }
                }

                Row {
                    Layout.leftMargin: 8
                    spacing: 6

                    Chip {
                        label: Translation.tr("All")
                        selected: FilePickerService.filter === "all"
                        onClicked: FilePickerService.setFilter("all")
                    }
                    Chip {
                        label: Translation.tr("Photos")
                        icon: "image"
                        selected: FilePickerService.filter === "photos"
                        onClicked: FilePickerService.setFilter("photos")
                    }
                    Chip {
                        label: Translation.tr("Videos")
                        icon: "movie"
                        selected: FilePickerService.filter === "videos"
                        onClicked: FilePickerService.setFilter("videos")
                    }
                    Chip {
                        icon: FilePickerService.sortMode === "date" ? "schedule" : "sort_by_alpha"
                        label: FilePickerService.sortMode === "date" ? Translation.tr("Newest") : Translation.tr("Name")
                        onClicked: FilePickerService.setSortMode(FilePickerService.sortMode === "date" ? "name" : "date")
                    }
                }
            }

            // ─── Body ──────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                spacing: 8

                FilePickerSidebar {
                    visible: root.showSidebar
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.showSidebar ? 224 : 0
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    GridView {
                        id: grid
                        anchors.fill: parent
                        anchors.margins: 4
                        clip: true
                        model: FilePickerService.entries
                        cellWidth: Math.max(132, Math.floor(width / Math.max(3, Math.floor(width / 168))))
                        cellHeight: grid.cellWidth + 54
                        currentIndex: -1
                        keyNavigationWraps: false
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: StyledScrollBar {}
                        onCountChanged: grid.syncCurrent(false)

                        function currentEntry() {
                            if (count === 0) return null
                            const index = currentIndex >= 0 ? currentIndex : 0
                            return FilePickerService.entries[index] || null
                        }

                        function moveCurrent(delta) {
                            if (count === 0) return
                            let index = currentIndex < 0 ? 0 : currentIndex + delta
                            index = Math.max(0, Math.min(count - 1, index))
                            currentIndex = index
                            positionViewAtIndex(index, GridView.Contain)
                            const entry = FilePickerService.entries[index]
                            if (entry) FilePickerService.focusPath = entry.path
                        }

                        function syncCurrent(reveal) {
                            if (count === 0) {
                                currentIndex = -1
                                return
                            }
                            const wanted = FilePickerService.focusPath
                            if (!wanted) {
                                if (currentIndex < 0 || currentIndex >= count) currentIndex = 0
                                return
                            }
                            for (let index = 0; index < count; index++) {
                                const entry = FilePickerService.entries[index]
                                if (entry && entry.path === wanted) {
                                    currentIndex = index
                                    if (reveal) positionViewAtIndex(index, GridView.Contain)
                                    return
                                }
                            }
                        }

                        delegate: FilePickerTile {
                            required property var modelData
                            width: GridView.view.cellWidth
                            height: GridView.view.cellHeight
                            entry: modelData
                            onActivated: FilePickerService.activateEntry(modelData)
                        }
                    }

                    StyledIndeterminateProgressBar {
                        visible: FilePickerService.folderLoading || FilePickerService.recentLoading
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 4
                    }

                    ColumnLayout {
                        visible: !FilePickerService.folderLoading && !FilePickerService.recentLoading
                            && FilePickerService.entries.length === 0
                        anchors.centerIn: parent
                        spacing: 10
                        width: Math.min(parent.width - 60, 420)

                        MaterialSymbol {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                if (FilePickerService.onPhone && (FilePickerService.folderUnreadable || FilePickerService.mountError !== ""))
                                    return "smartphone"
                                if (FilePickerService.folderUnreadable)
                                    return "lock"
                                if (FilePickerService.query !== "" || FilePickerService.filter !== "all")
                                    return "image_search"
                                return "folder_open"
                            }
                            iconSize: 46
                            color: Appearance.colors.colOnLayer1Inactive
                            opacity: 0.7
                        }

                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer1
                            text: {
                                if (FilePickerService.onPhone && !FilePickerService.phoneAvailable)
                                    return Translation.tr("KDE Connect is not available: %1").arg(FilePickerService.phoneError)
                                if (FilePickerService.mountError !== "")
                                    return FilePickerService.mountError
                                if (FilePickerService.recentError !== "")
                                    return FilePickerService.recentError
                                if (FilePickerService.onPhone && FilePickerService.phoneError !== "")
                                    return FilePickerService.phoneError
                                if (FilePickerService.onPhone && FilePickerService.folderUnreadable)
                                    return Translation.tr("The phone is not sharing this folder. Reconnect it to keep browsing.")
                                if (FilePickerService.folderUnreadable)
                                    return Translation.tr("You don't have permission to open this folder.")
                                if (FilePickerService.query !== "")
                                    return Translation.tr("No files match “%1”.").arg(FilePickerService.query)
                                if (FilePickerService.filter !== "all")
                                    return Translation.tr("No supported files in this view.")
                                return Translation.tr("This folder is empty.")
                            }
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8

                            RippleButton {
                                focusPolicy: Qt.NoFocus
                                visible: FilePickerService.onPhone
                                    && (FilePickerService.folderUnreadable || FilePickerService.mountError !== ""
                                        || FilePickerService.recentError !== "")
                                buttonText: Translation.tr("Reconnect")
                                implicitHeight: 34
                                colBackground: Appearance.colors.colPrimaryContainer
                                colBackgroundHover: Appearance.colors.colPrimaryContainerHover
                                colRipple: Appearance.colors.colPrimaryContainerActive
                                contentItem: StyledText {
                                    text: Translation.tr("Reconnect")
                                    color: Appearance.colors.colOnPrimaryContainer
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                }
                                onClicked: FilePickerService.reconnect()
                            }

                            RippleButton {
                                focusPolicy: Qt.NoFocus
                                visible: FilePickerService.query !== "" || FilePickerService.filter !== "all"
                                buttonText: Translation.tr("Clear filters")
                                implicitHeight: 34
                                colBackground: Appearance.colors.colSecondaryContainer
                                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                                colRipple: Appearance.colors.colSecondaryContainerActive
                                contentItem: StyledText {
                                    text: Translation.tr("Clear filters")
                                    color: Appearance.colors.colOnSecondaryContainer
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                }
                                onClicked: {
                                    FilePickerService.setQuery("")
                                    FilePickerService.setFilter("all")
                                }
                            }
                        }
                    }
                }

                FilePickerPreviewPane {
                    visible: root.showPreview
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.showPreview ? 292 : 0
                }
            }

            // ─── Footer ────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.rightMargin: 16
                Layout.topMargin: 8
                Layout.bottomMargin: 12
                spacing: 10

                MaterialSymbol {
                    visible: FilePickerService.staging
                    text: "download_for_offline"
                    iconSize: 18
                    color: Appearance.colors.colPrimary
                }

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: FilePickerService.stagingError !== ""
                        ? Appearance.colors.colError
                        : Appearance.colors.colSubtext
                    text: {
                        if (FilePickerService.staging)
                            return Translation.tr("Copying %1 of %2 from the phone…")
                                .arg(FilePickerService.stagingDone).arg(FilePickerService.stagingTotal)
                        if (FilePickerService.stagingError !== "")
                            return FilePickerService.stagingError
                        if (FilePickerService.mountError !== "")
                            return FilePickerService.mountError
                        if (FilePickerService.mountingId !== "")
                            return Translation.tr("Mounting phone storage…")
                        const remoteSelected = FilePickerService.selectedList.some(entry => entry.remote)
                        if (FilePickerService.selectedCount > 0) {
                            const base = Translation.tr("%1 selected · %2")
                                .arg(FilePickerService.selectedCount)
                                .arg(FilePickerService.formatSize(FilePickerService.selectedBytes))
                            return remoteSelected
                                ? base + Translation.tr(" · will be copied from the phone")
                                : base
                        }
                        if (FilePickerService.entries.length === 0) return ""
                        const suffix = FilePickerService.truncated
                            ? Translation.tr(" (showing the first %1)").arg(FilePickerService.entryLimit)
                            : ""
                        return Translation.tr("%1 items").arg(FilePickerService.entries.length) + suffix
                    }
                }

                RippleButton {
                    buttonText: Translation.tr("Cancel")
                    implicitHeight: 38
                    implicitWidth: 92
                    colBackground: Appearance.colors.colLayer2
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    colRipple: Appearance.colors.colLayer2Active
                    contentItem: StyledText {
                        text: Translation.tr("Cancel")
                        color: Appearance.colors.colOnLayer2
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: FilePickerService.cancel()
                }

                RippleButton {
                    id: selectButton
                    enabled: FilePickerService.selectedCount > 0 && !FilePickerService.staging
                    implicitHeight: 38
                    implicitWidth: FilePickerService.resultFile !== "" ? 120 : 148
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    colBackgroundActive: Appearance.colors.colPrimaryActive
                    colRipple: Appearance.colors.colPrimaryActive
                    contentItem: StyledText {
                        text: FilePickerService.selectedCount > 0
                            ? (FilePickerService.resultFile !== ""
                                ? Translation.tr("Select %1").arg(FilePickerService.selectedCount)
                                : Translation.tr("Copy %1 paths").arg(FilePickerService.selectedCount))
                            : (FilePickerService.resultFile !== ""
                                ? Translation.tr("Select")
                                : Translation.tr("Copy paths"))
                        color: Appearance.colors.colOnPrimary
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: FilePickerService.confirm()
                }
            }
        }
    }

    Connections {
        target: FilePickerService
        function onQueryChanged() {
            if (searchField.text !== FilePickerService.query)
                searchField.text = FilePickerService.query
        }
        function onEntriesChanged() {
            Qt.callLater(() => grid.syncCurrent(true))
        }
        function onFocusPathChanged() {
            // Keep keyboard activation on the tile the mouse last touched.
            grid.syncCurrent(false)
        }
    }
}
