import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: root

    property real buttonSize: Appearance.sizes.dockButtonSize

    width: buttonSize
    height: buttonSize
    buttonRadius: Appearance.rounding.normal
    background.implicitWidth: buttonSize
    background.implicitHeight: buttonSize
    padding: 0

    rippleEnabled: false
    colBackground: "transparent"
    colBackgroundHover: "transparent"
    colBackgroundToggled: "transparent"
    colBackgroundToggledHover: "transparent"

    // Windows that scrolling on this button cycles through (app buttons only).
    property var scrollWindows: []
    property real wheelAccum: 0

    WheelHandler {
        enabled: (Config.options.dock.scrollToCycleWindows ?? true) && (root.scrollWindows?.length ?? 0) > 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            // Touchpads send many small deltas; step once per mouse-wheel notch (120).
            root.wheelAccum += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            if (Math.abs(root.wheelAccum) < 120)
                return;
            const step = root.wheelAccum > 0 ? -1 : 1; // scroll down = next window
            root.wheelAccum = 0;
            const list = root.scrollWindows;
            const current = list.findIndex(t => t.activated);
            const next = current < 0
                ? (step > 0 ? 0 : list.length - 1)
                : (current + step + list.length) % list.length;
            list[next].activate();
        }
    }
}
