pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Provides access to some Hyprland data not available in Quickshell.Hyprland.
 */
Singleton {
    id: root
    property var windowList: []
    property var addresses: []
    property var windowByAddress: ({})
    property var workspaces: []
    property var workspaceIds: []
    property var workspaceById: ({})
    property var activeWorkspace: null
    property var monitors: []
    property var layers: ({})

    // Convenient stuff

    function toplevelsForWorkspace(workspace) {
        return ToplevelManager.toplevels.values.filter(toplevel => {
            const address = `0x${toplevel.HyprlandToplevel?.address}`;
            var win = HyprlandData.windowByAddress[address];
            return win?.workspace?.id === workspace;
        })
    }

    function hyprlandClientsForWorkspace(workspace) {
        return root.windowList.filter(win => win.workspace.id === workspace);
    }

    function clientForToplevel(toplevel) {
        if (!toplevel || !toplevel.HyprlandToplevel) {
            return null;
        }
        const address = `0x${toplevel?.HyprlandToplevel?.address}`;
        return root.windowByAddress[address];
    }

    // Internals

    function updateWindowList() {
        getClients.running = true;
    }

    function updateLayers() {
        getLayers.running = true;
    }

    function updateMonitors() {
        getMonitors.running = true;
    }

    function updateWorkspaces() {
        getWorkspaces.running = true;
        getActiveWorkspace.running = true;
    }

    function updateAll() {
        updateWindowList();
        updateMonitors();
        updateLayers();
        updateWorkspaces();
    }

    function biggestWindowForWorkspace(workspaceId) {
        const windowsInThisWorkspace = HyprlandData.windowList.filter(w => w.workspace.id == workspaceId);
        return windowsInThisWorkspace.reduce((maxWin, win) => {
            const maxArea = (maxWin?.size?.[0] ?? 0) * (maxWin?.size?.[1] ?? 0);
            const winArea = (win?.size?.[0] ?? 0) * (win?.size?.[1] ?? 0);
            return winArea > maxArea ? win : maxWin;
        }, null);
    }

    Component.onCompleted: {
        updateAll();
    }

    // Hyprland emits a raw event for every title, focus, geometry and workspace
    // change. Refreshing all five queries on each one forked five `hyprctl`
    // processes per event (~25 ms of child CPU), and window titles change often.
    // Collect what the burst can actually have changed and query once per burst.
    property bool _needClients: false
    property bool _needWorkspaces: false
    property bool _needMonitors: false
    property bool _needLayers: false

    function _requestRefresh(clients, workspaces, monitors) {
        if (clients) root._needClients = true;
        if (workspaces) root._needWorkspaces = true;
        if (monitors) root._needMonitors = true;
        refreshDebounce.restart();
    }

    function _flushRefreshes() {
        if (root._needClients) {
            root._needClients = false;
            getClients.running = false;
            getClients.running = true;
        }
        if (root._needWorkspaces) {
            root._needWorkspaces = false;
            getWorkspaces.running = false;
            getWorkspaces.running = true;
            getActiveWorkspace.running = false;
            getActiveWorkspace.running = true;
        }
        if (root._needMonitors) {
            root._needMonitors = false;
            getMonitors.running = false;
            getMonitors.running = true;
        }
        if (root._needLayers) {
            root._needLayers = false;
            getLayers.running = false;
            getLayers.running = true;
        }
    }

    Timer {
        id: refreshDebounce
        interval: 120
        onTriggered: root._flushRefreshes()
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            const name = event.name;
            // Layer shells only change the layer stack (the region selector reads it
            // to avoid grabbing our own panels); screen casts change nothing here.
            if (name === "openlayer" || name === "closelayer") {
                root._needLayers = true;
                refreshDebounce.restart();
                return;
            }
            if (name === "screencast") return;
            // Workspace changes also move the monitors' activeWorkspace, which the
            // bar and background read.
            if (name === "workspace" || name === "workspacev2" || name === "createworkspace"
                || name === "destroyworkspace" || name === "moveworkspace" || name === "moveworkspacev2"
                || name === "renameworkspace" || name === "activespecial" || name === "togglespecialworkspace") {
                root._requestRefresh(false, true, true);
                return;
            }
            if (name === "monitoradded" || name === "monitoraddedv2" || name === "monitorremoved"
                || name === "focusedmon" || name === "focusedmonv2") {
                root._requestRefresh(false, true, true);
                return;
            }
            if (name === "configreloaded") {
                root._requestRefresh(true, true, true);
                return;
            }
            // Windows, titles, focus, fullscreen, floating and anything else.
            root._requestRefresh(true, false, false);
        }
    }

    Process {
        id: getClients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            id: clientsCollector
            onStreamFinished: {
                root.windowList = JSON.parse(clientsCollector.text)
                let tempWinByAddress = {};
                for (var i = 0; i < root.windowList.length; ++i) {
                    var win = root.windowList[i];
                    tempWinByAddress[win.address] = win;
                }
                root.windowByAddress = tempWinByAddress;
                root.addresses = root.windowList.map(win => win.address);
            }
        }
    }

    Process {
        id: getMonitors
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            id: monitorsCollector
            onStreamFinished: {
                root.monitors = JSON.parse(monitorsCollector.text);
            }
        }
    }

    Process {
        id: getLayers
        command: ["hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            id: layersCollector
            onStreamFinished: {
                root.layers = JSON.parse(layersCollector.text);
            }
        }
    }

    Process {
        id: getWorkspaces
        command: ["hyprctl", "workspaces", "-j"]
        stdout: StdioCollector {
            id: workspacesCollector
            onStreamFinished: {
                var rawWorkspaces = JSON.parse(workspacesCollector.text);
                // Filter out invalid workspace ids (e.g. lock-screen temp workspace 2147483647 - N)
                root.workspaces = rawWorkspaces.filter(ws => ws.id >= 1 && ws.id <= 100);
                let tempWorkspaceById = {};
                for (var i = 0; i < root.workspaces.length; ++i) {
                    var ws = root.workspaces[i];
                    tempWorkspaceById[ws.id] = ws;
                }
                root.workspaceById = tempWorkspaceById;
                root.workspaceIds = root.workspaces.map(ws => ws.id);
            }
        }
    }

    Process {
        id: getActiveWorkspace
        command: ["hyprctl", "activeworkspace", "-j"]
        stdout: StdioCollector {
            id: activeWorkspaceCollector
            onStreamFinished: {
                root.activeWorkspace = JSON.parse(activeWorkspaceCollector.text);
            }
        }
    }
}
