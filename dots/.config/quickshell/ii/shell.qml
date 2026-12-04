//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Remove two slashes below and adjust the value to change the UI scale
////@ pragma Env QT_SCALE_FACTOR=1

import "modules/common"
import "services"
import "panelFamilies"
import "modules/ii/filePicker"

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: root

    

    // Stuff for every panel family
    ReloadPopup {}
    // The picker belongs to the shell, not to a bar family: Super+Shift+F and
    // `qs -c ii ipc call filepicker` must keep working after a family switch.
    FilePicker {}

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Hyprsunset.load()
        FirstRunExperience.load()
        ConflictKiller.load()
        Cliphist.refresh()
        Wallpapers.load()
        Updates.load()
        // Calendar sync runs in the background, even before a calendar widget
        // or the cheat sheet timetable is opened.
        CalendarService.syncEnabled
        // Touch BluetoothAgent so the BlueZ pairing agent registers
        // immediately, not on first pairing prompt.
        BluetoothAgent.ready
        // Peripheral battery notifications must run even when the bar's
        // SystemIcons widget isn't in the layout.
        PeripheralBattery.devices
        // Touch PolkitService so the agent registers immediately,
        // not on first FullscreenPolkitWindow construction.
        PolkitService.agent
        LocalTranslator.initOnce()
    }


    // Panel families
    property list<string> families: ["ii", "waffle"]
    function cyclePanelFamily() {
        const currentIndex = families.indexOf(Config.options.panelFamily)
        const nextIndex = (currentIndex + 1) % families.length
        Config.options.panelFamily = families[nextIndex]
    }

    component PanelFamilyLoader: LazyLoader {
        required property string identifier
        property bool extraCondition: true
        active: Config.ready && Config.options.panelFamily === identifier && extraCondition
    }
    
    PanelFamilyLoader {
        identifier: "ii"
        component: IllogicalImpulseFamily {}
    }

    PanelFamilyLoader {
        identifier: "waffle"
        component: WaffleFamily {}
    }


    // Shortcuts
    IpcHandler {
        target: "panelFamily"

        function cycle(): void {
            root.cyclePanelFamily()
        }
    }

    GlobalShortcut {
        name: "panelFamilyCycle"
        description: "Cycles panel family"

        onPressed: root.cyclePanelFamily()
    }
}

