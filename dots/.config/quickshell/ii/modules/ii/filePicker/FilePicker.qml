import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

/**
 * A modal, thumbnail-first file picker.
 *
 * Opens over the focused monitor with Super+Shift+F, from the Phone tab of the
 * sidebar, or through `qs -c ii ipc call filepicker openAt`. Phone storage comes
 * from KDE Connect; see FilePickerService for the mount/thumb/stage details.
 */
Scope {
    id: root

    // Touch the service while this module loads so its IPC handler exists
    // before the first window is opened (scripts/filepicker/pick relies on it).
    readonly property bool serviceReady: FilePickerService.open

    // The modal stays on the monitor it was opened on: following the focused
    // monitor would tear it down and rebuild it mid-pick as soon as focus
    // moves, and a momentarily null focusedMonitor would leave it "open"
    // with no window at all.
    property string openMonitor: ""

    function captureMonitor() {
        const focused = Hyprland.focusedMonitor?.name ?? ""
        openMonitor = focused !== "" ? focused
            : (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")
    }

    Connections {
        target: GlobalStates
        function onFilePickerOpenChanged() {
            if (GlobalStates.filePickerOpen) root.captureMonitor()
        }
    }

    // A screen that disappears while the picker is up would leave it "open"
    // with no surface, so the next toggle would cancel instead of opening.
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.openMonitor === "") return
            if (Quickshell.screens.some(screen => screen.name === root.openMonitor)) return
            root.openMonitor = ""
            // Go through cancel(), not the flag: it stops a staging copy and
            // writes the empty result a waiting `pick` is blocked on.
            FilePickerService.cancel()
        }
    }

    // The in-shell picker has no native caller to return to. Give its picks a
    // real destination: the (staged, for phone files) paths go to the system
    // clipboard so they can be pasted into an app, terminal or AI composer.
    // CLI callers use the result file instead and must not touch the clipboard.
    Connections {
        target: FilePickerService
        function onPicked(paths, forCaller) {
            if (forCaller || !paths || paths.length === 0) return
            Quickshell.clipboardText = paths.join("\n")
            const message = paths.length === 1
                ? Translation.tr("File path copied to the clipboard")
                : Translation.tr("%1 file paths copied to the clipboard").arg(paths.length)
            Quickshell.execDetached(["notify-send", "-a", "ii",
                Translation.tr("Files selected"), message])
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: LazyLoader {
            id: pickerLoader
            required property var modelData
            // Until a monitor is captured, fall back to following focus.
            readonly property bool onOpenMonitor: root.openMonitor === ""
                ? Hyprland.focusedMonitor?.name === modelData?.name
                : modelData?.name === root.openMonitor
            active: GlobalStates.filePickerOpen && onOpenMonitor

            component: PanelWindow {
                id: window

                WlrLayershell.namespace: "quickshell:filePicker"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.colors.colScrim

                    MouseArea {
                        anchors.fill: parent
                        onClicked: FilePickerService.cancel()
                    }
                }

                FilePickerContent {
                    id: content
                    anchors.centerIn: parent
                }

                Component.onCompleted: {
                    GlobalFocusGrab.addDismissable(window)
                    Qt.callLater(() => content.forceActiveFocus())
                }
                Component.onDestruction: GlobalFocusGrab.removeDismissable(window)

                Connections {
                    target: GlobalFocusGrab
                    function onDismissed() {
                        FilePickerService.cancel()
                    }
                }
            }
        }
    }

    GlobalShortcut {
        name: "filePickerToggle"
        description: "Opens the thumbnail file picker"

        onPressed: {
            if (GlobalStates.filePickerOpen) FilePickerService.cancel()
            else GlobalStates.filePickerOpen = true
        }
    }
}
