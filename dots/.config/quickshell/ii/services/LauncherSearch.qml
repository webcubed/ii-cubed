pragma Singleton

import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property string query: ""

    readonly property var knownPrefixes: [
        Config.options.search.prefix.action, Config.options.search.prefix.app,
        Config.options.search.prefix.clipboard, Config.options.search.prefix.emojis,
        Config.options.search.prefix.math, Config.options.search.prefix.shellCommand,
        Config.options.search.prefix.webSearch, Config.options.search.prefix.fileSearch,
        Config.options.search.prefix.authenticator, Config.options.search.prefix.dictionary + " ",
        Config.options.search.prefix.urban + " ", Config.options.search.prefix.translation + " "
    ]

    function ensurePrefix(prefix) {
        const matched = root.knownPrefixes.find(item => item.length > 0 && root.query.startsWith(item));
        root.query = prefix + (matched ? root.query.slice(matched.length) : root.query);
    }

    /// "d word" style prefixes only count when followed by a space.
    function _wordPrefixQuery(prefix) {
        if (root.query === prefix)
            return "";
        if (root.query.startsWith(prefix + " "))
            return root.query.slice(prefix.length + 1);
        return null;
    }

    // File search is deliberately bounded: fd only starts once typing settles,
    // and depth/count caps keep a short query from allocating an object per
    // file in $HOME. Paths starting with / or ~ use directory completion
    // instead of a recursive fd run.
    function fileQueryWithoutPrefix() {
        const prefix = Config.options.search.prefix.fileSearch;
        return root.query.startsWith(prefix) ? root.query.slice(prefix.length) : "";
    }

    function _isPathQuery(query) {
        return query.startsWith("/") || query === "~" || query.startsWith("~/");
    }

    function _expandedPath(query) {
        if (query === "~")
            return Directories.home;
        if (query.startsWith("~/"))
            return Directories.home + query.slice(1);
        return query;
    }

    function _setPathCompletion(query) {
        const expanded = root._expandedPath(query);
        let dir = expanded;
        let partial = "";
        if (query !== "~" && !expanded.endsWith("/")) {
            const slash = expanded.lastIndexOf("/");
            dir = slash <= 0 ? "/" : expanded.slice(0, slash);
            partial = slash < 0 ? expanded : expanded.slice(slash + 1);
        }
        if (dir.length === 0)
            dir = "/";
        root.pathCompletionDir = dir;
        root.pathCompletionPartial = partial;
        root._updatePathResults();
    }

    function _updatePathResults() {
        if (!root.pathCompletionActive || pathFolderModel.status !== FolderListModel.Ready) {
            root.pathResults = [];
            return;
        }
        const partial = root.pathCompletionPartial.toLowerCase();
        const results = [];
        for (let i = 0; i < pathFolderModel.count && results.length < root.pathCompletionLimit; i++) {
            const name = pathFolderModel.get(i, "fileName");
            if (!name || (partial.length > 0 && !name.toLowerCase().includes(partial)))
                continue;
            const filePath = pathFolderModel.get(i, "filePath");
            if (!filePath)
                continue;
            results.push({
                name: name,
                path: FileUtils.trimFileProtocol(filePath.toString()),
                isDir: pathFolderModel.get(i, "fileIsDir") === true
            });
        }
        root.pathResults = results;
    }

    function revealInFileManager(path) {
        Quickshell.execDetached(["dolphin", "--select", path]);
    }

    function _fileUrl(path) {
        // Encode each segment: a literal # or ? in a directory name would
        // otherwise become a URL fragment or query and open the wrong folder.
        return "file://" + String(path).split("/").map(encodeURIComponent).join("/");
    }

    // https://specifications.freedesktop.org/menu/latest/category-registry.html
    property list<string> mainRegisteredCategories: ["AudioVideo", "Development", "Education", "Game", "Graphics", "Network", "Office", "Science", "Settings", "System", "Utility"]
    property list<string> appCategories: DesktopEntries.applications.values.reduce((acc, entry) => {
        for (const category of entry.categories) {
            if (!acc.includes(category) && mainRegisteredCategories.includes(category)) {
                acc.push(category);
            }
        }
        return acc;
    }, []).sort()

    // Load user action scripts from ~/.config/illogical-impulse/actions/
    // Uses FolderListModel to auto-reload when scripts are added/removed
    property var userActionScripts: {
        const actions = [];
        for (let i = 0; i < userActionsFolder.count; i++) {
            const fileName = userActionsFolder.get(i, "fileName");
            const filePath = userActionsFolder.get(i, "filePath");
            if (fileName && filePath) {
                const actionName = fileName.replace(/\.[^/.]+$/, ""); // strip extension
                actions.push({
                    action: actionName,
                    execute: ((path) => (args) => {
                        Quickshell.execDetached([path, ...(args ? args.split(" ") : [])]);
                    })(FileUtils.trimFileProtocol(filePath.toString()))
                });
            }
        }
        return actions;
    }

    FolderListModel {
        id: userActionsFolder
        folder: Qt.resolvedUrl(Directories.userActions)
        showDirs: false
        showHidden: false
        sortField: FolderListModel.Name
    }

    property var searchActions: [
        {
            action: "accentcolor",
            execute: args => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--noswitch", "--color", ...(args != '' ? [`${args}`] : [])]);
            }
        },
        {
            action: "dark",
            execute: () => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "dark", "--noswitch"]);
            }
        },
        {
            action: "konachanwallpaper",
            execute: () => {
                Quickshell.execDetached([Quickshell.shellPath("scripts/colors/random/random_konachan_wall.sh")]);
            }
        },
        {
            action: "light",
            execute: () => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "light", "--noswitch"]);
            }
        },
        {
            action: "superpaste",
            execute: args => {
                if (!/^(\d+)/.test(args.trim())) {
                    // Invalid if doesn't start with numbers
                    Quickshell.execDetached(["notify-send", Translation.tr("Superpaste"), Translation.tr("Usage: <tt>%1superpaste NUM_OF_ENTRIES[i]</tt>\nSupply <tt>i</tt> when you want images\nExamples:\n<tt>%1superpaste 4i</tt> for the last 4 images\n<tt>%1superpaste 7</tt> for the last 7 entries").arg(Config.options.search.prefix.action), "-a", "Shell"]);
                    return;
                }
                const syntaxMatch = /^(?:(\d+)(i)?)/.exec(args.trim());
                const count = syntaxMatch[1] ? parseInt(syntaxMatch[1]) : 1;
                const isImage = !!syntaxMatch[2];
                Cliphist.superpaste(count, isImage);
            }
        },
        {
            action: "auth",
            execute: args => {
                Authenticator.handleCommand(args);
            }
        },
        {
            action: "todo",
            execute: args => {
                Todo.addTask(args);
            }
        },
        {
            action: "wallpaper",
            execute: () => {
                Hyprland.dispatch(`hl.dsp.global("quickshell:wallpaperSelectorToggle")`)
            }
        },
        {
            action: "wipeclipboard",
            execute: () => {
                Cliphist.wipe();
            }
        },
        {
            action: "genius",
            execute: args => {
                if (!args || args.trim().length === 0) {
                    Quickshell.execDetached(["notify-send", "Genius API", 
                        Translation.tr("Usage: /genius YOUR_API_KEY"), "-a", "Shell"]);
                    return;
                }
                KeyringStorage.setNestedField(["apiKeys", "genius"], args.trim());
                Quickshell.execDetached(["notify-send", "Genius API", Translation.tr("API key saved!"), "-a", "Shell"]);
            }
        },
        // System commands (require confirmation for destructive actions)
        {
            action: "lock",
            execute: () => {
                Quickshell.execDetached(["loginctl", "lock-session"]);
            }
        },
        {
            action: "logout",
            execute: () => {
                root._requestConfirmation("logout", Translation.tr("Log out?"), Translation.tr("This will close all your applications."), () => {
                    Hyprland.dispatch("exit");
                });
            }
        },
        {
            action: "suspend",
            execute: () => {
                root._requestConfirmation("suspend", Translation.tr("Suspend?"), Translation.tr("This will suspend your system to RAM."), () => {
                    Quickshell.execDetached(["systemctl", "suspend"]);
                });
            }
        },
        {
            action: "reboot",
            execute: () => {
                root._requestConfirmation("reboot", Translation.tr("Reboot?"), Translation.tr("This will restart your system."), () => {
                    Quickshell.execDetached(["systemctl", "reboot"]);
                });
            }
        },
        {
            action: "poweroff",
            execute: () => {
                root._requestConfirmation("poweroff", Translation.tr("Power off?"), Translation.tr("This will shut down your system."), () => {
                    Quickshell.execDetached(["systemctl", "poweroff"]);
                });
            }
        },
        {
            action: "hypridle",
            execute: () => {
                Quickshell.execDetached(["hypridle"]);
            }
        },
    ]

    // Combined built-in and user actions, enriched with palette metadata
    property var allActions: searchActions.concat(userActionScripts).map(action => Object.assign({
        "icon": "settings_suggest",
        "description": Translation.tr("Custom action")
    }, root.actionMeta[action.action] ?? {}, action))

    /// Turns a LauncherMenu descriptor into a launcher result object.
    function _resultFromDescriptor(descriptor) {
        if (!descriptor)
            return null;
        const iconType = descriptor.iconType === "system" ? LauncherSearchResult.IconType.System
            : descriptor.iconType === "text" ? LauncherSearchResult.IconType.Text
            : descriptor.iconType === "none" ? LauncherSearchResult.IconType.None
            : LauncherSearchResult.IconType.Material;
        const result = resultComp.createObject(null, {
            "type": descriptor.type ?? "",
            "name": descriptor.name ?? "",
            "verb": descriptor.verb ?? "",
            "iconName": descriptor.icon ?? "",
            "iconType": iconType,
            "fontType": descriptor.fontType === "monospace" ? LauncherSearchResult.FontType.Monospace : LauncherSearchResult.FontType.Normal,
            "maxLines": descriptor.maxLines ?? 1,
            "liveAuthenticatorId": descriptor.liveAuthenticatorId ?? "",
            "liveUpcomingIndex": descriptor.liveUpcomingIndex ?? -1,
            "drillQuery": descriptor.drill ?? "",
            "execute": descriptor.execute ?? (() => {}),
            "actions": (descriptor.actions ?? []).map(action => resultComp.createObject(null, {
                "name": action.name ?? "",
                "iconName": action.icon ?? "",
                "iconType": LauncherSearchResult.IconType.Material,
                "execute": action.execute ?? (() => {})
            }))
        });
        return result;
    }

    property string mathResult: ""

    // Confirmation dialog support for destructive system commands
    signal confirmationRequested(string actionId, string title, string message, var callback)
    property var _pendingCallbacks: ({})

    function _requestConfirmation(actionId, title, message, callback) {
        _pendingCallbacks[actionId] = callback
        confirmationRequested(actionId, title, message, callback)
    }

    function confirmAction(actionId) {
        if (_pendingCallbacks[actionId]) {
            _pendingCallbacks[actionId]()
            delete _pendingCallbacks[actionId]
        }
    }

    function cancelAction(actionId) {
        delete _pendingCallbacks[actionId]
    }

    property bool clipboardWorkSafetyActive: {
        const enabled = Config.options.workSafety.enable.clipboard;
        const sensitiveNetwork = (StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), Config.options.workSafety.triggerCondition.networkNameKeywords));
        return enabled && sensitiveNetwork;
    }

    function containsUnsafeLink(entry) {
        if (entry == undefined)
            return false;
        const unsafeKeywords = Config.options.workSafety.triggerCondition.linkKeywords;
        return StringUtils.stringListContainsSubstring(entry.toLowerCase(), unsafeKeywords);
    }

    Timer {
        id: nonAppResultsTimer
        interval: Config.options.search.nonAppResultDelay
        onTriggered: {
            let expr = root.query;
            if (expr.startsWith(Config.options.search.prefix.math)) {
                expr = expr.slice(Config.options.search.prefix.math.length);
            }
            mathProc.calculateExpression(expr);
        }
    }

    readonly property var actionMeta: ({
        "accentcolor": { "icon": "palette", "description": Translation.tr("Set the accent colour") },
        "auth": { "icon": "key", "description": Translation.tr("Authenticator services and codes") },
        "dark": { "icon": "dark_mode", "description": Translation.tr("Switch to the dark theme") },
        "genius": { "icon": "lyrics", "description": Translation.tr("Save a Genius API key") },
        "hypridle": { "icon": "bedtime", "description": Translation.tr("Start hypridle") },
        "konachanwallpaper": { "icon": "wallpaper", "description": Translation.tr("Random Konachan wallpaper") },
        "light": { "icon": "light_mode", "description": Translation.tr("Switch to the light theme") },
        "lock": { "icon": "lock", "description": Translation.tr("Lock the session") },
        "logout": { "icon": "logout", "description": Translation.tr("Log out") },
        "poweroff": { "icon": "power_settings_new", "description": Translation.tr("Power off") },
        "reboot": { "icon": "restart_alt", "description": Translation.tr("Reboot") },
        "superpaste": { "icon": "content_paste_go", "description": Translation.tr("Paste several clipboard entries") },
        "suspend": { "icon": "nights_stay", "description": Translation.tr("Suspend to RAM") },
        "todo": { "icon": "checklist", "description": Translation.tr("Add a task") },
        "wallpaper": { "icon": "image", "description": Translation.tr("Open the wallpaper selector") },
        "wipeclipboard": { "icon": "delete_sweep", "description": Translation.tr("Clear the clipboard history") }
    })

    onQueryChanged: {
        let expr = root.query;
        if (expr.startsWith(Config.options.search.prefix.fileSearch)) {
            const fileQuery = expr.slice(Config.options.search.prefix.fileSearch.length);
            if (root._isPathQuery(fileQuery)) {
                fileSearchDebounce.stop();
                fileProc.running = false;
                root.fileResults = [];
                root._setPathCompletion(fileQuery);
            } else {
                root.pathResults = [];
                root.pathCompletionDir = "";
                root.pathCompletionPartial = "";
                if (fileQuery.length >= 2) {
                    fileProc.running = false;
                    root.pendingFileQuery = fileQuery;
                    fileSearchDebounce.restart();
                } else {
                    fileSearchDebounce.stop();
                    fileProc.running = false;
                    root.fileResults = [];
                }
            }
        } else {
            fileSearchDebounce.stop();
            fileProc.running = false;
            root.fileResults = [];
            root.pathResults = [];
            root.pathCompletionDir = "";
            root.pathCompletionPartial = "";
        }

        const dictionaryQuery = root._wordPrefixQuery(Config.options.search.prefix.dictionary);
        if (dictionaryQuery !== null) {
            const word = LauncherMenu.parseWordQuery(dictionaryQuery).word.split(">")[0].trim();
            if (word.length > 0 && (word.toLowerCase() !== Dictionary.word || (!Dictionary.loading && !Dictionary.entry && Dictionary.error.length === 0)))
                Dictionary.lookup(word);
        }
        const urbanQuery = root._wordPrefixQuery(Config.options.search.prefix.urban);
        if (urbanQuery !== null) {
            const term = LauncherMenu.parseWordQuery(urbanQuery).word.split(">")[0].trim();
            if (term.length > 0 && (term.toLowerCase() !== UrbanDictionary.term || (!UrbanDictionary.loading && UrbanDictionary.entries.length === 0 && UrbanDictionary.error.length === 0)))
                UrbanDictionary.lookup(term);
        }
        const translationQuery = root._wordPrefixQuery(Config.options.search.prefix.translation);
        if (translationQuery !== null) {
            const parsed = TranslationService.parse(translationQuery);
            const raw = translationQuery.trim();
            if (parsed.text.length > 0 && (raw !== TranslationService.lastQuery || (!TranslationService.loading && TranslationService.translation.length === 0 && TranslationService.error.length === 0)))
                TranslationService.translate(raw);
        }
    }


    Process {
        id: mathProc
        property list<string> baseCommand: ["qalc", "-t"]
        function calculateExpression(expression) {
            mathProc.running = false;
            mathProc.command = baseCommand.concat(expression);
            mathProc.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                root.mathResult = data;
            }
        }
    }

    readonly property int fileSearchDebounceMs: 180
    readonly property int fileSearchMaxDepth: 4
    readonly property int fileSearchMaxResults: 30
    readonly property int pathCompletionLimit: 20

    property string pendingFileQuery: ""
    property var fileResults: []
    property var pathResults: []
    property string pathCompletionDir: ""
    property string pathCompletionPartial: ""
    readonly property bool pathCompletionActive: root.query.startsWith(Config.options.search.prefix.fileSearch)
        && root._isPathQuery(root.fileQueryWithoutPrefix())

    Process {
        id: fileProc
        function searchFiles(expr) {
            if (expr.length < 2) {
                root.fileResults = [];
                return;
            }
            fileProc.running = false;
            fileProc.command = [
                "fd",
                "--max-depth", String(root.fileSearchMaxDepth),
                "--max-results", String(root.fileSearchMaxResults),
                "--color", "never",
                expr,
                Config.options.search.fileSearchDirectory
            ];
            fileProc.running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                root.fileResults = this.text
                    .split("\n")
                    .filter(line => line.length > 0)
                    .slice(0, root.fileSearchMaxResults);
            }
        }
    }

    Timer {
        id: fileSearchDebounce
        interval: root.fileSearchDebounceMs
        onTriggered: fileProc.searchFiles(root.pendingFileQuery)
    }

    FolderListModel {
        id: pathFolderModel
        folder: root._fileUrl(root.pathCompletionDir.length > 0 ? root.pathCompletionDir : Directories.home)
        showDirs: true
        showFiles: true
        showHidden: root.pathCompletionPartial.startsWith(".")
        sortField: FolderListModel.Name
        onCountChanged: root._updatePathResults()
        onStatusChanged: root._updatePathResults()
    }

    property list<var> results: {
        // Search results are handled here
        ////////////////// Skip? //////////////////
        if (root.query == "")
            return [];

        ///////////// Special cases ///////////////
        if (root.query.startsWith(Config.options.search.prefix.action)) {
            return CommandPalette.rows(Config.options.search.prefix.action,
                StringUtils.cleanPrefix(root.query, Config.options.search.prefix.action), root.allActions,
                Config.options.search.prefix.authenticator)
                .map(root._resultFromDescriptor).filter(Boolean);
        }

        const dictionaryQuery = root._wordPrefixQuery(Config.options.search.prefix.dictionary);
        if (dictionaryQuery !== null) {
            return DictionaryMenu.rows(Config.options.search.prefix.dictionary, dictionaryQuery)
                .map(root._resultFromDescriptor).filter(Boolean);
        }

        const urbanQuery = root._wordPrefixQuery(Config.options.search.prefix.urban);
        if (urbanQuery !== null) {
            return UrbanMenu.rows(Config.options.search.prefix.urban, urbanQuery)
                .map(root._resultFromDescriptor).filter(Boolean);
        }

        const translationQuery = root._wordPrefixQuery(Config.options.search.prefix.translation);
        if (translationQuery !== null) {
            return TranslationMenu.rows(Config.options.search.prefix.translation, translationQuery)
                .map(root._resultFromDescriptor).filter(Boolean);
        }

        if (root.query.startsWith(Config.options.search.prefix.clipboard)) {
            // Clipboard
            const searchString = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.clipboard);
            return Cliphist.fuzzyQuery(searchString).map((entry, index, array) => {
                const mightBlurImage = Cliphist.entryIsImage(entry) && root.clipboardWorkSafetyActive;
                let shouldBlurImage = mightBlurImage;
                if (mightBlurImage) {
                    shouldBlurImage = shouldBlurImage && (root.containsUnsafeLink(array[index - 1]) || root.containsUnsafeLink(array[index + 1]));
                }
                const type = `#${entry.match(/^\s*(\S+)/)?.[1] || ""}`;
                return resultComp.createObject(null, {
                    rawValue: entry,
                    name: StringUtils.cleanCliphistEntry(entry),
                    verb: "",
                    type: type,
                    execute: () => {
                        Cliphist.copy(entry);
                    },
                    actions: [resultComp.createObject(null, {
                            name: Translation.tr("Copy"),
                            iconName: "content_copy",
                            iconType: LauncherSearchResult.IconType.Material,
                            execute: () => {
                                Cliphist.copy(entry);
                            }
                        }), resultComp.createObject(null, {
                            name: Translation.tr("Delete"),
                            iconName: "delete",
                            iconType: LauncherSearchResult.IconType.Material,
                            execute: () => {
                                Cliphist.deleteEntry(entry);
                            }
                        })],
                    blurImage: shouldBlurImage
                });
            }).filter(Boolean);
        } else if (root.query.startsWith(Config.options.search.prefix.authenticator)) {
            // Authenticator: services, then a menu per service after a ">"
            const authQuery = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.authenticator);
            return AuthMenu.rows(Config.options.search.prefix.authenticator, authQuery)
                .map(root._resultFromDescriptor).filter(Boolean);
        } else if (root.query.startsWith(Config.options.search.prefix.emojis)) {
            // Clipboard
            const searchString = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.emojis);
            return Emojis.fuzzyQuery(searchString).map(entry => {
                const emoji = entry.match(/^\s*(\S+)/)?.[1] || "";
                return resultComp.createObject(null, {
                    rawValue: entry,
                    name: entry.replace(/^\s*\S+\s+/, ""),
                    iconName: emoji,
                    iconType: LauncherSearchResult.IconType.Text,
                    verb: Translation.tr("Copy"),
                    type: Translation.tr("Emoji"),
                    execute: () => {
                        Quickshell.clipboardText = entry.match(/^\s*(\S+)/)?.[1];
                    }
                });
            }).filter(Boolean);
        }

        // A better way to reset file results? //
        if (!root.query.startsWith(Config.options.search.prefix.fileSearch)) {
            root.fileResults = [];
        }

        ////////////////// Init ///////////////////
        nonAppResultsTimer.restart();
        const mathResultObject = resultComp.createObject(null, {
            name: root.mathResult,
            verb: Translation.tr("Copy"),
            type: Translation.tr("Math result"),
            fontType: LauncherSearchResult.FontType.Monospace,
            iconName: 'calculate',
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => {
                Quickshell.clipboardText = root.mathResult;
            }
        });
        const revealAction = path => resultComp.createObject(null, {
            name: Translation.tr("Reveal in file manager"),
            iconName: "folder_open",
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => root.revealInFileManager(path)
        });
        const fileResultsObject = root.pathCompletionActive
            ? root.pathResults.map(entry => resultComp.createObject(null, {
                type: entry.isDir ? Translation.tr("Folder") : Translation.tr("File"),
                name: entry.name,
                comment: entry.path,
                verb: entry.isDir ? Translation.tr("Browse") : Translation.tr("Open"),
                iconName: entry.isDir ? "folder" : "file_open",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    if (entry.isDir)
                        root.query = Config.options.search.prefix.fileSearch + entry.path + "/";
                    else
                        Quickshell.execDetached(["xdg-open", entry.path]);
                },
                actions: [revealAction(entry.path)]
            }))
            : root.fileResults.map(entry => resultComp.createObject(null, {
                type: Translation.tr("File"),
                name: entry,
                verb: Translation.tr("Open"),
                iconName: "file_open",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => Quickshell.execDetached(["xdg-open", entry]),
                actions: [revealAction(entry)]
            }))
        const appResultObjects = AppSearch.fuzzyQuery(StringUtils.cleanPrefix(root.query, Config.options.search.prefix.app)).map(entry => {
            return resultComp.createObject(null, {
                type: Translation.tr("App"),
                id: entry.id,
                name: entry.name,
                iconName: entry.icon,
                iconType: LauncherSearchResult.IconType.System,
                verb: Translation.tr("Open"),
                execute: () => {
                    if (!entry.runInTerminal)
                        entry.execute();
                    else {
                        // Probably needs more proper escaping, but this will do for now
                        Quickshell.execDetached(["bash", '-c', `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(entry.command.join(' '))}'`]);
                    }
                },
                comment: entry.comment,
                runInTerminal: entry.runInTerminal,
                genericName: entry.genericName,
                keywords: entry.keywords,
                actions: entry.actions.map(action => {
                    return resultComp.createObject(null, {
                        name: action.name,
                        iconName: action.icon,
                        iconType: LauncherSearchResult.IconType.System,
                        execute: () => {
                            if (!action.runInTerminal)
                                action.execute();
                            else {
                                Quickshell.execDetached(["bash", '-c', `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(action.command.join(' '))}'`]);
                            }
                        }
                    });
                })
            });
        });
        const commandResultObject = resultComp.createObject(null, {
            name: StringUtils.cleanPrefix(root.query, Config.options.search.prefix.shellCommand).replace("file://", ""),
            verb: Translation.tr("Run"),
            type: Translation.tr("Command"),
            fontType: LauncherSearchResult.FontType.Monospace,
            iconName: 'terminal',
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => {
                let cleanedCommand = root.query.replace("file://", "");
                cleanedCommand = StringUtils.cleanPrefix(cleanedCommand, Config.options.search.prefix.shellCommand);
                if (cleanedCommand.startsWith(Config.options.search.prefix.shellCommand)) {
                    cleanedCommand = cleanedCommand.slice(Config.options.search.prefix.shellCommand.length);
                }
                Quickshell.execDetached(["bash", "-c", root.query.startsWith('sudo') ? `${Config.options.apps.terminal} fish -C '${cleanedCommand}'` : cleanedCommand]);
            }
        });
        const webSearchResultObject = resultComp.createObject(null, {
            name: StringUtils.cleanPrefix(root.query, Config.options.search.prefix.webSearch),
            verb: Translation.tr("Search"),
            type: Translation.tr("Web search"),
            iconName: 'travel_explore',
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => {
                let query = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.webSearch);
                let url = Config.options.search.engineBaseUrl + query;
                for (let site of Config.options.search.excludedSites) {
                    url += ` -site:${site}`;
                }
                // Through LauncherMenu: it raises the running browser first, so the tab does
                // not land behind whatever had focus when the launcher closed.
                LauncherMenu.openUrl(url);
            }
        });
        const launcherActionObjects = root.allActions.map(action => {
            const actionString = `${Config.options.search.prefix.action}${action.action}`;
            if (actionString.startsWith(root.query) || root.query.startsWith(actionString)) {
                return resultComp.createObject(null, {
                    name: root.query.startsWith(actionString) ? root.query : actionString,
                    verb: Translation.tr("Run"),
                    type: Translation.tr("Action"),
                    iconName: 'settings_suggest',
                    iconType: LauncherSearchResult.IconType.Material,
                    execute: () => {
                        action.execute(root.query.split(" ").slice(1).join(" "));
                    }
                });
            }
            return null;
        }).filter(Boolean);

        //////// Prioritized by prefix /////////
        let result = [];
        const startsWithNumber = /^\d/.test(root.query);
        const startsWithMathPrefix = root.query.startsWith(Config.options.search.prefix.math);
        const startsWithShellCommandPrefix = root.query.startsWith(Config.options.search.prefix.shellCommand);
        const startsWithWebSearchPrefix = root.query.startsWith(Config.options.search.prefix.webSearch);
        if (startsWithNumber || startsWithMathPrefix) {
            result.push(mathResultObject);
        } else if (startsWithShellCommandPrefix) {
            result.push(commandResultObject);
        } else if (startsWithWebSearchPrefix) {
            result.push(webSearchResultObject);
        }

        //////////////// Files /////////////////
        result = result.concat(fileResultsObject);

        //////////////// Apps //////////////////
        result = result.concat(appResultObjects);

        ////////// Launcher actions ////////////
        result = result.concat(launcherActionObjects);

        /// Math result, command, web search ///
        if (Config.options.search.prefix.showDefaultActionsWithoutPrefix) {
            if (!startsWithShellCommandPrefix)
                result.push(commandResultObject);
            if (!startsWithNumber && !startsWithMathPrefix)
                result.push(mathResultObject);
            if (!startsWithWebSearchPrefix)
                result.push(webSearchResultObject);
        }

        return result;
    }

    Component {
        id: resultComp
        LauncherSearchResult {}
    }
}
