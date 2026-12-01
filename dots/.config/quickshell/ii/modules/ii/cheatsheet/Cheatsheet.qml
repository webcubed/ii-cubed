import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "commands"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.synchronizer
import Qt5Compat.GraphicalEffects
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
Scope { // Scope
    id: root

    // Load the panel once (on first open) and keep it alive, toggling visibility
    // instead of destroying it — avoids re-creation rendering bugs with async
    // extension pages.
    property bool shown: false
    onShownChanged: if (root.shown) cheatsheetLoader.active = true

    // cheatsheet contribution point: external extension tabs
    property var extensionPages: ExtensionManager.ready ? ExtensionManager.getContributionPoint("cheatsheet") : []
    Connections {
        target: ExtensionManager
        function onRefreshExtensions() { root.extensionPages = ExtensionManager.getContributionPoint("cheatsheet") }
        function onExtensionInstalled() { root.extensionPages = ExtensionManager.getContributionPoint("cheatsheet") }
        function onExtensionRemoved() { root.extensionPages = ExtensionManager.getContributionPoint("cheatsheet") }
        function onExtensionToggled() { root.extensionPages = ExtensionManager.getContributionPoint("cheatsheet") }
    }
    readonly property var extensionTabs: root.extensionPages.map(p => ({
        key: "ext:" + p.extensionId + ":" + p.identifier,
        icon: p.icon || "extension",
        name: p.title || p.identifier,
        identifier: p.identifier,
        component: ExtensionManager.loadExtensionQmlComponent(p.fullPath),
        extensionId: p.extensionId
    }))

    property int _pageLoadTick: 0
    Component {
        id: emptyPlaceholderComponent
        Item {
            implicitWidth: 420
            implicitHeight: 260
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 10
                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "extension_off"
                    iconSize: 56
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Translation.tr("No cheat sheet pages")
                    font.pixelSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 360
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: Translation.tr("Enable a cheat sheet extension in Settings → Extensions to add pages here.")
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    Component {
        id: cheatsheetCommandsComponent
        CheatsheetCommands {}
    }

    Component {
        id: cheatsheetKeybindsComponent
        CheatsheetKeybinds {}
    }

    Component {
        id: cheatsheetTimetableComponent
        CheatsheetTimetable {}
    }

    Component {
        id: cheatsheetWeatherComponent
        CheatsheetWeather {}
    }

    Component {
        id: cheatsheetPeriodicTableComponent
        CheatsheetPeriodicTable {}
    }

    readonly property var builtInTabs: [
        { key: "commands", icon: "terminal", name: Translation.tr("Commands"), component: cheatsheetCommandsComponent },
        { key: "timetable", icon: "calendar_month", name: Translation.tr("Timetable"), component: cheatsheetTimetableComponent },
        { key: "weather", icon: "partly_cloudy_day", name: Translation.tr("Weather"), component: cheatsheetWeatherComponent },
        { key: "periodicTable", icon: "science", name: Translation.tr("Periodic table"), component: cheatsheetPeriodicTableComponent },
        // Built in, so the ii-eve-cheatsheet-keybinds extension is deduped by
        // identifier and stops overriding it with an unpatched copy.
        { key: "keybinds", icon: "keyboard", name: Translation.tr("Keybinds"), component: cheatsheetKeybindsComponent }
    ]

    // Built-in tabs first, then extension pages. An installed extension can
    // re-supply a page the shell already builds in (ii-eve-cheatsheet-commands
    // next to the built-in Commands tab), so only the first copy is kept —
    // otherwise the tab bar shows that page twice.
    readonly property var visibleTabs: {
        const tabs = root.builtInTabs.slice();
        const keys = tabs.map(tab => root._tabKey(tab.key));
        const names = tabs.map(tab => root._tabKey(tab.name));
        for (const page of root.extensionTabs) {
            const identifier = root._tabKey(page.identifier);
            const duplicate = keys.some(key => root._sameTab(key, root._tabKey(page.key)) || root._sameTab(key, identifier))
                || names.some(name => root._sameTab(name, root._tabKey(page.name)) || root._sameTab(name, identifier));
            if (duplicate)
                continue;
            tabs.push(page);
            keys.push(root._tabKey(page.key));
            names.push(root._tabKey(page.name));
        }
        // Only a tab bar with nothing else in it needs the placeholder.
        if (tabs.length === 0)
            tabs.push({ key: "empty", icon: "extension_off", name: Translation.tr("Cheat sheet"), component: emptyPlaceholderComponent });
        return tabs;
    }

    function _tabKey(value) {
        return String(value ?? "").toLowerCase().replace(/[^a-z0-9]/g, "");
    }

    /// Same tab under different spellings: "commands" and "ii-eve-cheatsheet-commands".
    function _sameTab(a, b) {
        if (!a || !b)
            return false;
        if (a === b)
            return true;
        const shorter = a.length <= b.length ? a : b;
        const longer = a.length <= b.length ? b : a;
        return shorter.length >= 5 && longer.includes(shorter);
    }

    readonly property var tabButtonList: root.visibleTabs.map(t => ({ icon: t.icon, name: t.name }))

    Loader {
        id: cheatsheetLoader
        active: false

        sourceComponent: PanelWindow { // Window
            id: cheatsheetRoot
            visible: root.shown

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            function hide() {
                root.shown = false;
            }
            exclusiveZone: 0
            implicitWidth: cheatsheetBackground.width + Appearance.sizes.elevationMargin * 2
            implicitHeight: cheatsheetBackground.height + Appearance.sizes.elevationMargin * 2
            WlrLayershell.namespace: "quickshell:cheatsheet"
            // OnDemand at map time hangs the surface for ~5s on some compositors.
            // Map with None first, then upgrade to OnDemand after the panel is visible,
            // and only on tabs that actually need text input (Commands).
            property bool _focusReady: false
            // Two keyboard states. In tab navigation the tab bar is ringed and
            // ←/→ switch tabs; Enter locks the current tab in, handing the
            // keyboard to the page; Escape comes back here.
            property bool pageMode: false
            WlrLayershell.keyboardFocus: {
                if (!_focusReady) return WlrKeyboardFocus.None;
                return WlrKeyboardFocus.OnDemand;
            }
            Timer {
                id: focusUpgradeTimer
                interval: 80
                repeat: false
                onTriggered: {
                    cheatsheetRoot._focusReady = true;
                    cheatsheetRoot.enterTabNavigation();
                }
            }
            function focusCurrentTab() {
                const loader = swipeView.itemAt(swipeView.currentIndex);
                if (loader && loader.item) loader.item.forceActiveFocus();
            }
            function focusTabBar() {
                cheatsheetBackground.forceActiveFocus();
            }
            /** Back to tab navigation, with the tab bar highlighted. */
            function enterTabNavigation() {
                pageMode = false;
                focusTabBar();
            }
            /** Lock the current tab in: the page takes the keyboard. */
            function enterPage() {
                pageMode = true;
                focusCurrentTab();
            }
            onVisibleChanged: {
                if (visible) {
                    GlobalFocusGrab.addDismissable(cheatsheetRoot);
                    focusUpgradeTimer.start();
                } else {
                    GlobalFocusGrab.removeDismissable(cheatsheetRoot);
                    _focusReady = false;
                    pageMode = false;
                }
            }
            color: "transparent"

            mask: Region {
                item: cheatsheetBackground
            }

            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(cheatsheetRoot);
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    cheatsheetRoot.hide();
                }
            }

            // Background
            StyledRectangularShadow {
                target: cheatsheetBackground
            }
            Rectangle {
                id: cheatsheetBackground
                anchors.centerIn: parent
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                radius: Appearance.rounding.windowRounding
                property real padding: 20
                implicitWidth: cheatsheetColumnLayout.implicitWidth + padding * 2
                implicitHeight: cheatsheetColumnLayout.implicitHeight + padding * 2
                // Never taller than the screen. Pages that need more scroll
                // inside their own Flickable instead of running off the edge.
                height: Math.min(implicitHeight, cheatsheetRoot.height - Appearance.sizes.elevationMargin * 2)
                width: implicitWidth

                Keys.onPressed: event => {
                    const pageLoader = swipeView.itemAt(swipeView.currentIndex);
                    const page = pageLoader && pageLoader.item ? pageLoader.item : null;
                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                    const shift = (event.modifiers & Qt.ShiftModifier) !== 0;

                    // Only a locked-in page owns the keyboard. While the tab
                    // bar is ringed, ← and → must keep switching tabs even if
                    // the periodic table is the current page.
                    if (cheatsheetRoot.pageMode && page && typeof page.handleKey === "function"
                            && page.handleKey(event)) {
                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Escape) {
                        if (cheatsheetRoot.pageMode)
                            cheatsheetRoot.enterTabNavigation();
                        else
                            cheatsheetRoot.hide();
                        event.accepted = true;
                    } else if (!cheatsheetRoot.pageMode
                            && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                        cheatsheetRoot.enterPage();
                        event.accepted = true;
                    } else if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                        // Ctrl+Shift+Tab arrives as Key_Backtab, and it carries
                        // the Shift modifier, so test the bits instead of
                        // comparing the whole modifier value.
                        if (shift || event.key === Qt.Key_Backtab)
                            tabBar.decrementCurrentIndex();
                        else
                            tabBar.incrementCurrentIndex();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageDown) {
                        tabBar.incrementCurrentIndex();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageUp) {
                        tabBar.decrementCurrentIndex();
                        event.accepted = true;
                    } else if (!cheatsheetRoot.pageMode && event.key === Qt.Key_Left) {
                        tabBar.decrementCurrentIndex();
                        event.accepted = true;
                    } else if (!cheatsheetRoot.pageMode && event.key === Qt.Key_Right) {
                        tabBar.incrementCurrentIndex();
                        event.accepted = true;
                    }
                }

                RippleButton { // Close button
                    id: closeButton
                    focusPolicy: Qt.NoFocus
                    implicitWidth: 40
                    implicitHeight: 40
                    buttonRadius: Appearance.rounding.full
                    anchors {
                        top: parent.top
                        right: parent.right
                        topMargin: 20
                        rightMargin: 20
                    }

                    onClicked: {
                        cheatsheetRoot.hide();
                    }

                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Appearance.font.pixelSize.title
                        text: "close"
                    }
                }

                ColumnLayout { // Real content
                    id: cheatsheetColumnLayout
                    anchors.centerIn: parent
                    spacing: 10
                    // Capped so the SwipeView hands pages a viewport they can
                    // scroll when the content is taller than the screen.
                    height: Math.min(implicitHeight, cheatsheetBackground.height - cheatsheetBackground.padding * 2)

                    Item {
                        id: tabBarWrap
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: tabBarToolbar.implicitWidth + 12
                        implicitHeight: tabBarToolbar.implicitHeight + 12

                        Toolbar {
                            id: tabBarToolbar
                            anchors.centerIn: parent
                            enableShadow: false
                            ToolbarTabBar {
                                id: tabBar
                                tabButtonList: root.tabButtonList

                                Synchronizer on currentIndex {
                                    property alias source: swipeView.currentIndex
                                }
                            }
                        }

                        // The ring is the mode cue: while it is visible the
                        // arrows switch tabs instead of moving inside a page.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: "transparent"
                            border.width: 2
                            border.color: Appearance.colors.colPrimary
                            opacity: cheatsheetRoot.pageMode ? 0 : 1
                            visible: opacity > 0

                            Behavior on opacity {
                                NumberAnimation { duration: Appearance.animation.elementMoveFast.duration }
                            }
                        }
                    }

                    SwipeView { // Content pages
                        id: swipeView
                        Layout.topMargin: 5
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10
                        currentIndex: Persistent.states.cheatsheet.tabIndex
                        onCurrentIndexChanged: {
                            Persistent.states.cheatsheet.tabIndex = currentIndex;
                            // Deferred: the tab button that triggered the change
                            // takes focus during its own click handling. In tab
                            // navigation the tab bar keeps the keyboard.
                            if (cheatsheetRoot._focusReady) {
                                if (cheatsheetRoot.pageMode)
                                    Qt.callLater(cheatsheetRoot.focusCurrentTab);
                                else
                                    Qt.callLater(cheatsheetRoot.focusTabBar);
                            }
                        }

                        Connections {
                            target: root
                            function onTabButtonListChanged() {
                                if (swipeView.currentIndex >= root.tabButtonList.length) {
                                    swipeView.currentIndex = Math.max(0, root.tabButtonList.length - 1);
                                }
                            }
                        }

                        implicitWidth: {
                            root._pageLoadTick; // re-evaluate when an (async) extension page loads
                            const w = Math.max.apply(null, contentChildren.map(child => child.implicitWidth || 0));
                            return (isFinite(w) && w > 0) ? w : 420;
                        }
                        implicitHeight: {
                            root._pageLoadTick;
                            const h = Math.max.apply(null, contentChildren.map(child => child.implicitHeight || 0));
                            return (isFinite(h) && h > 0) ? h : 260;
                        }

                        clip: true
                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: swipeView.width
                                height: swipeView.height
                                radius: Appearance.rounding.small
                            }
                        }

                        Repeater {
                            model: root.visibleTabs
                            delegate: Loader {
                                required property var modelData
                                required property int index
                                sourceComponent: modelData.component
                                onLoaded: {
                                    if (item && "tabIndex" in item)
                                        item.tabIndex = index;
                                    if (item && "keyNavTarget" in item)
                                        item.keyNavTarget = cheatsheetBackground;
                                    // Pages gate their window-wide shortcuts on
                                    // this so they only own the keyboard once the
                                    // tab has been locked in with Enter.
                                    if (item && "pageMode" in item)
                                        item.pageMode = Qt.binding(() => cheatsheetRoot.pageMode);
                                    if (modelData.extensionId && item) {
                                        if ("extensionId" in item) {
                                            item.extensionId = modelData.extensionId;
                                        } else {
                                            Object.defineProperty(item, "extensionId", {
                                                value: modelData.extensionId,
                                                writable: true,
                                                configurable: true,
                                                enumerable: true
                                            });
                                        }
                                    }
                                    root._pageLoadTick++; // force SwipeView implicit-size recompute
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "cheatsheet"

        function toggle(): void {
            root.shown = !root.shown;
        }

        function close(): void {
            root.shown = false;
        }

        function open(): void {
            root.shown = true;
        }
    }

    GlobalShortcut {
        name: "cheatsheetToggle"
        description: "Toggles cheatsheet on press"

        onPressed: {
            root.shown = !root.shown;
        }
    }

    GlobalShortcut {
        name: "cheatsheetOpen"
        description: "Opens cheatsheet on press"

        onPressed: {
            root.shown = true;
        }
    }

    GlobalShortcut {
        name: "cheatsheetClose"
        description: "Closes cheatsheet on press"

        onPressed: {
            root.shown = false;
        }
    }
}
