pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common.functions

Singleton {
    id: root
    property string filePath: Directories.shellConfigPath
    property alias options: configOptionsJsonAdapter
    property bool ready: false
    property int readWriteDelay: 75 // milliseconds
    property bool blockWrites: false

    function setNestedValue(nestedKey, value) {
        let keys = nestedKey.split(".");
        let obj = root.options;
        let parents = [obj];

        // Traverse and collect parent objects
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!obj[keys[i]] || typeof obj[keys[i]] !== "object") {
                obj[keys[i]] = {};
            }
            obj = obj[keys[i]];
            parents.push(obj);
        }

        // Convert value to correct type using JSON.parse when safe
        let convertedValue = value;
        if (typeof value === "string") {
            let trimmed = value.trim();
            if (trimmed === "true" || trimmed === "false" || !isNaN(Number(trimmed))) {
                try {
                    convertedValue = JSON.parse(trimmed);
                } catch (e) {
                    convertedValue = value;
                }
            }
        }

        obj[keys[keys.length - 1]] = convertedValue;
    }

    Timer {
        id: fileReloadTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.reload();
        }
    }

    Timer {
        id: fileWriteTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.writeAdapter();
        }
    }

    FileView {
        id: configFileView
        path: root.filePath
        watchChanges: true
        blockWrites: root.blockWrites
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        onLoaded: root.ready = true
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) {
                writeAdapter();
            }
        }

        JsonAdapter {
            id: configOptionsJsonAdapter

            property string panelFamily: "ii" // "ii", "waffle"

            property JsonObject policies: JsonObject {
                property int ai: 1 // 0: No | 1: Yes | 2: Local
                property int phone: 0 // 0: No | 1: Yes
                property int wallpapers: 1 // 0: No | 1: Yes
                property int translator: 0 // 0: No | 1: Yes
                property int weeb: 0 // 0: No | 1: Yes | 2: Closet (hidden but accessible)
                property int player: 1 // 0: No | 1: Yes
                property int tailscale: 1 // 0: No | 1: Yes
                property int docker: 1 // 0: No | 1: Yes
                property int vpn: 1 // 0: No | 1: Yes
                property int email: 1 // 0: No | 1: Yes
                property int notes: 1 // 0: No | 1: Yes
                property list<string> disabledExtensionTabs: []
            }

            property JsonObject extensions: JsonObject {
                property bool enable: true
            }

            property JsonObject autostart: JsonObject {
                property list<string> disabledServices: []
            }

            property JsonObject screenTime: JsonObject {
                property bool enable: true
                // { id, kind: "app" | "total", name, keys: [window classes], minutes,
                //   days: [7 bools, Sunday first], enabled, strict }
                property list<var> limits: []
                // Focus schedules: apps blocked between two times of day.
                // { id, name, start: "HH:mm", end: "HH:mm", days, keys, allApps,
                //   enabled, strict }
                property list<var> schedules: []
                // Never blocked by the total limit or an all-apps schedule.
                property list<string> alwaysAllowed: []
                property int warnMinutes: 5
                property bool warnLastMinute: true
                property bool notifyOnLimit: true
                // Minutes between reminders once a limit was ignored; 0 turns them off.
                property int overdueReminderMinutes: 15
                // Seconds the block screen waits before closing the app on its own;
                // 0 waits for a choice.
                property int autoCloseSeconds: 0
                // Salted md5 of the PIN. A speed bump, not a vault.
                property string pinHash: ""
                // Ask for the PIN before a limit is edited, removed or paused.
                property bool pinForEdits: false
            }

            property JsonObject clockApp: JsonObject {
                property JsonObject bedtime: JsonObject {
                    property bool enable: false
                    property string time: "23:30"
                    // Nights it applies to, indexed like Date.getDay() of the evening.
                    property list<var> days: [true, true, true, true, true, true, true]
                    property int windDownMinutes: 30
                    // 0 turns the "still up" reminders off.
                    property int remindEveryMinutes: 15
                    // A night ends at this hour of the next morning.
                    property int nightEndsHour: 5
                    // Intrusive mode: past bedtime a full-screen modal takes over; a few
                    // short snoozes, then a countdown and a forced shutdown.
                    property bool intrusive: false
                    property int snoozeMinutes: 5
                    property int maxSnoozes: 3
                    property int shutdownGraceSeconds: 30
                }
            }

            property JsonObject phone: JsonObject {
                property bool kdeconnectEnabled: true
                property bool showPeripheralCards: true
                property JsonObject scrcpy: JsonObject {
                    property bool stayAwake: false
                    property bool turnScreenOff: false
                    property bool noPowerOn: false
                    property bool noAudio: false
                    property bool showTouches: false
                    property bool fullscreen: false
                    property bool alwaysOnTop: false
                    property int maxFps: 0
                    property string bitRate: "8M"
                    property int maxSize: 0
                    property int videoBuffer: 0
                    property bool useWireless: false
                    property bool autoWirelessIp: true
                    property string wirelessIp: ""
                    property string wirelessPort: "5555"
                    property bool showTerminal: false
                }
                property JsonObject webcam: JsonObject {
                    property string cameraFacing: "front" // "front" | "back"
                    property string resolution: "1280x720" // "640x480" | "1280x720" | "1920x1080"
                    property int fps: 30
                    property bool mirrorHorizontally: false
                    property int rotateDegrees: 0 // 0 | 90 | 180 | 270
                    property string connection: "wifi" // "wifi" | "usb"
                    property string wifiIp: ""
                    property int port: 4747
                }
                property JsonObject microphone: JsonObject {
                    property string connection: "wifi"
                    property string wifiIp: ""
                    property int port: 4748
                    property bool noiseSuppression: false
                    property bool echoCancellation: false
                    property bool autoGainControl: false
                    property int micGain: 100
                }
            }

            property JsonObject localsend: JsonObject {
                property bool autoStart: true
                property string downloadPath: Directories.localSendDownloadPath.replace("file://", "")
                property bool showNotifications: true
            }

            property JsonObject ai: JsonObject {
                property string systemPrompt: "## Style\n- Use casual tone, don't be formal!\n- Always be brief and to the point, unless asked otherwise\n- Don't repeat the user's question\n- Be approachable: Avoid using overly complicated, domain-specific terms and provide analogies when asked to explain a concept\n\n## Context (ignore when irrelevant)\n- You are a helpful and inspiring sidebar assistant on a {DISTRO} Linux system\n- Desktop environment: {DE}\n- Current date & time: {DATETIME}\n- Focused app: {WINDOWCLASS}\n\n## Presentation\n- Use Markdown features in your response: \n  - **Bold** text to **highlight keywords** in your response\n  - **Split long information into small sections** with h2 headers and a relevant emoji at the start of it (for example `## 🐧 Linux`). Bullet points are preferred over long paragraphs, unless you're offering writing support or instructed otherwise by the user.\n- Asked to compare different options? You should firstly use a table to compare the main aspects, then elaborate or include relevant comments from online forums *after* the table. Make sure to provide a final recommendation for the user's use case!\n- Use LaTeX formatting for mathematical and scientific notations whenever appropriate. Enclose all LaTeX '$$' delimiters. NEVER generate LaTeX code in a latex block unless the user explicitly asks for it. DO NOT use LaTeX for regular documents (resumes, letters, essays, CVs, etc.).\n\nThanks!\n"
                property string tool: "functions" // search, functions, or none
                property bool showOpenRouterSessionCost: false
                property bool showTokensPerSecond: true
                property list<var> models: [
                    // Needed entries in the object: title, value, modelProvider (only for openrouter)
                    {
                        "openrouter": [
                            {
                                title: "Gemini 2.5 Flash",
                                value: "gemini-2.5-flash",
                                modelProvider: "google"
                            },
                        ]
                    },
                    {
                        "google": []
                    }
                ]
                 property list<var> otherModels: [
                    // Available api_format(s): openai, gemini, mistral
                    {
                        "name": "Mistral Medium",
                        "model": "mistral-medium-2505",
                        "icon": "mistral-symbolic",
                        "endpoint": "https://api.mistral.ai/v1/chat/completions",
                        "requires_key": true,
                        "key_id": "mistral",
                        "api_format": "mistral"
                    }
                ]
                property bool indexAtStartup: false
                property list<var> personas: []
                property list<var> customModels: []
                property JsonObject rag: JsonObject {
                    property list<var> collections: []
                    property string embeddingModel: ""
                }
                property JsonObject sessions: JsonObject {
                    property int retentionDays: 30
                }
                property JsonObject tools: JsonObject {
                    property bool reviewConfigChanges: false
                    property string mode: "auto"
                }
                property JsonObject files: JsonObject {
                    property list<string> roots: []
                }
                property JsonObject voice: JsonObject {
                    property bool enabled: false
                }
                property JsonObject vision: JsonObject {
                    property bool ocrEnabled: true
                }
                property string vllmEndpoint: "http://localhost:8000"
                property list<var> extraModels: [
                    {
                        "api_format": "openai", // Most of the time you want "openai". Use "gemini" for Google's models
                        "description": "This is a custom model. Edit the config to add more! | Anyway, this is DeepSeek R1 Distill LLaMA 70B",
                        "endpoint": "https://openrouter.ai/api/v1/chat/completions",
                        "homepage": "https://openrouter.ai/deepseek/deepseek-r1-distill-llama-70b:free", // Not mandatory
                        "icon": "spark-symbolic", // Not mandatory
                        "key_get_link": "https://openrouter.ai/settings/keys", // Not mandatory
                        "key_id": "openrouter",
                        "model": "deepseek/deepseek-r1-distill-llama-70b:free",
                        "name": "Custom: DS R1 Dstl. LLaMA 70B",
                        "requires_key": true
                    }
                ]
            }

            property JsonObject profile: JsonObject {
                property string avatarPath: ""
                property string avatarPicture: ""
                property string displayName: ""
                property string descriptionText: ""
                property bool onlinePresets: false
                property bool uploadGuideSeen: false
            }

            property JsonObject appearance: JsonObject {
                property bool extraBackgroundTint: true
                property int fakeScreenRounding: 2 // 0: None | 1: Always | 2: When not fullscreen | 3: Wrapped
                property int wrappedFrameThickness: 10
                property bool sharpMode: false
                property int defaultBorderRadius: 18
                property bool toggleWindowRounding: true // Changes Hyprland window rounding to 0 if sharpMode is true
                property JsonObject fonts: JsonObject {
                    property bool enableCustom: false
                    property string main: "Google Sans Flex"
                    property string numbers: "Google Sans Flex"
                    property string title: "Google Sans Flex"
                    property string iconNerd: "JetBrains Mono NF"
                    property string monospace: "JetBrains Mono NF"
                    property string reading: "Readex Pro"
                    property string expressive: "Space Grotesk"
                }
                property JsonObject transparency: JsonObject {
                    property bool enable: false
                    property bool automatic: true
                    property real backgroundTransparency: 0.11
                    property real contentTransparency: 0.57
                }
                property JsonObject wallpaperTheming: JsonObject {
                    property bool enableAppsAndShell: true
                    property bool enableQtApps: true
                    property bool enableTerminal: true
                    property JsonObject terminalGenerationProps: JsonObject {
                        property real harmony: 0.6
                        property real harmonizeThreshold: 100
                        property real termFgBoost: 0.35
                        property bool forceDarkMode: false
                    }
                    property bool lockKonsoleColors: true
                }
                property JsonObject palette: JsonObject {
                    property string type: "auto" // Allowed: auto, scheme-content, scheme-expressive, scheme-fidelity, scheme-fruit-salad, scheme-monochrome, scheme-neutral, scheme-rainbow, scheme-tonal-spot
                    property string accentColor: ""
                    property string namedScheme: "" // "" = from wallpaper. Allowed: any file name in scripts/colors/schemes (gruvbox)
                    property string namedSchemePrimary: ""
                    property string namedSchemeSecondary: ""
                }
                property list<string> customColorSchemes: []
                property string uiBackground: "themed"
                property JsonObject icons: JsonObject {
                    property string theme: "Tela"
                    property bool followScheme: true
                    property bool dynamicColor: true
                    property bool preventBreezeOverride: true
                    property int keepGenerated: 6
                    property string lightVariant: "" // Optional explicit override, empty = auto
                    property string darkVariant: ""
                }
            }

            property JsonObject audio: JsonObject {
                // Values in %
                property JsonObject protection: JsonObject {
                    // Prevent sudden bangs
                    property bool enable: false
                    property real maxAllowedIncrease: 10
                    property real maxAllowed: 99
                }
            }

            property JsonObject apps: JsonObject {
                property string bluetooth: "kcmshell6 kcm_bluetooth"
                property string changePassword: "kitty -1 --hold=yes fish -i -c 'passwd'"
                property string network: "kcmshell6 kcm_networkmanagement"
                property string manageUser: "kcmshell6 kcm_users"
                property string networkEthernet: "kcmshell6 kcm_networkmanagement"
                property string taskManager: "plasma-systemmonitor --page-name Processes"
                property string terminal: "kitty -1" // This is only for shell actions
                property string update: "kitty -1 --hold=yes fish -i -c 'pkexec pacman -Syu'"
                property string volumeMixer: `~/.config/hypr/hyprland/scripts/launch_first_available.sh "pavucontrol-qt" "pavucontrol"`

                property list<var> bluetoothDeviceImages: [
                    {
                        "mac": "E8:EE:CC:96:31:3A",
                        "image": "anker_q30_.png"
                    },
                    {
                        "mac": "40:35:E6:31:8B:AC",
                        "image": "galaxy_buds_3.png"
                    },
                    {
                        "mac": "64:1B:2F:9B:95:CE",
                        "image": "samsung_s23.png"
                    }
                ]
            }

            property JsonObject background: JsonObject {
                property bool enable: true // if someone wants to use an external wallpaper manager, note that its not fully tested but it should just disable background.qml from being loaded
                property JsonObject widgets: JsonObject {
                    property bool cullWhenOccluded: false
                    property real scale: 0.85 // Widget size multiplier (0.6 - 1.2)
                    property JsonObject grid: JsonObject {
                        property bool enabled: false
                        property int columns: 16
                        property int rows: 10
                        property int subdivisions: 2 // Snap steps per cell; higher = finer dragging
                        property bool snapToSteps: true // Off: a drop keeps the exact spot, the grid only guides
                        property real cellSize: 4
                    }
                    property bool widgetsLocked: false
                    property JsonObject clock: JsonObject {
                        property bool enable: true
                        property bool showOnlyWhenLocked: false
                        property string placementStrategy: "leastBusy" // "free", "leastBusy", "mostBusy"
                        property real x: 100
                        property real y: 100
                        property real gridColumn: 10
                        property real gridRow: 0
                        property string style: "cookie"        // Options: "cookie", "digital"
                        property string styleLocked: "cookie"  // Options: "cookie", "digital"
                        property string color: ""  // e.g. "onSecondaryContainer"; empty = adaptive colText
                        property JsonObject cookie: JsonObject {
                            property bool aiStyling: false
                            property string aiStylingModel: "gemini" // Options "gemini", "openrouter"
                            property int sides: 14
                            property string backgroundStyle: "cookie"     // Options: "cookie", "sine", "shape"
                            property string backgroundShape: "Arch"  // Options: MaterialShape.Shape enum values as string
                            property string dialNumberStyle: "full"   // Options: "dots" , "numbers", "full" , "none"
                            property string hourHandStyle: "fill"     // Options: "classic", "fill", "hollow", "hide"
                            property string minuteHandStyle: "medium" // Options "classic", "thin", "medium", "bold", "hide"
                            property string secondHandStyle: "dot"    // Options: "dot", "line", "classic", "hide"
                            property string dateStyle: "bubble"       // Options: "border", "rect", "bubble" , "hide"
                            property bool timeIndicators: true
                            property bool hourMarks: false
                            property bool dateInClock: true
                            property bool constantlyRotate: false
                            property bool turnOffRotationOnTiledApps: false
                            property bool useSineCookie: false
                        }
                        property JsonObject digital: JsonObject {
                            property bool adaptiveAlignment: true
                            property bool showDate: true
                            property bool animateChange: true
                            property bool vertical: false
                            property bool colorful: false
                            property bool showColon: true
                            property JsonObject font: JsonObject {
                                property string family: "Google Sans Flex"
                                property real weight: 350
                                property real width: 100
                                property real size: 90
                                property real roundness: 0
                            }
                        }
                        property JsonObject quote: JsonObject {
                            property bool enable: false
                            property string text: ""
                            property bool followClock: false
                        }
                        property real z: 0
                        property JsonObject daily: JsonObject {
                            property string variant: "badge" // Options: "badge", "morning", "script", "bold"
                        }
                        property JsonObject pixel: JsonObject {
                            property string orientation: "vertical"
                        }
                    }
                    property JsonObject media: JsonObject {
                        property bool enable: true
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 800
                        property real y: 100
                        property real gridColumn: 10
                        property real gridRow: 2
                        property bool useAlbumColors: true
                        property bool hideAllButtons: false
                        property bool showPreviousToggle: true
                        property bool tintArtCover: false
                        property string backgroundShape: "Circle"  // Options: MaterialShape.Shape enum values as string
                        property JsonObject glow: JsonObject {
                            property bool enable: true
                            property real brightness: 10
                        }
                        property JsonObject visualizer: JsonObject {
                            property bool enable: false
                            property real opacity: 0.15
                            property int smoothing: 2
                            property int blur: 1
                        }
                        property bool showControls: true
                        property bool showLyrics: false
                        property bool showTitles: true
                        property real z: 0
                        property string sizeMode: "1x3" 
                    }
                    property JsonObject weather: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 4
                        property real gridRow: 4
                        property string sizeMode: "2x2"  // Options: "1x1", "2x2", "1x3"
                        property real z: 0
                        property bool expanded: false
                    }
                    property JsonObject calendar: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 600
                        property real y: 100
                        property real gridColumn: 6
                        property real gridRow: 4
                        property real z: 0
                        property string sizeMode: "2x2"
                    }
                    property JsonObject stuySchedule: JsonObject {
                        property bool enable: true
                        property string placementStrategy: "free"
                        property real x: 500
                        property real y: 90
                        property real gridColumn: 3
                        property real gridRow: 0.5
                        property real z: 0
                        property string sizeMode: "3x2" // "3x2" (with bell schedule), "2x2" (identity only)
                    }
                    property JsonObject stuyCalendar: JsonObject {
                        property bool enable: true
                        property string placementStrategy: "free"
                        property real x: 900
                        property real y: 90
                        property real gridColumn: 9
                        property real gridRow: 0.5
                        property real z: 0
                        property string sizeMode: "3x3" // "3x3" (grid + day detail + legend), "2x2" (grid only)
                    }
                    property JsonObject sleep: JsonObject {
                        property bool enable: true
                        property string placementStrategy: "free"
                        property real x: 900
                        property real y: 90
                        property real gridColumn: 8.5
                        property real gridRow: 0.5
                        property real z: 0
                        property string sizeMode: "2x2" // "2x2" (next bedtime + the later boundaries), "2x1" (headline only)
                    }
                    property JsonObject customImage: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 200
                        property real y: 300
                        property real gridColumn: 8
                        property real gridRow: 4
                        property real z: 0
                        property string path: ""
                        property string shape: "Cookie4Sided"
                        property real size: 200
                    }
                    property JsonObject notes: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 200
                        property real y: 700
                        property real gridColumn: 4
                        property real gridRow: 2
                        property real z: 0
                    }
                    property JsonObject resources: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 1000
                        property real y: 100
                        property real gridColumn: 0
                        property real gridRow: 4
                        property bool vertical: false
                        property real z: 0
                    }
                    property JsonObject visualizer: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 200
                        property real y: 900
                        property real gridColumn: 1
                        property real gridRow: 6
                        property real z: -1000
                        property string style: "bars" // "bars", "mirror", "aurora", "ring", "dots"
                        property string colorSource: "theme" // "theme", "cover"
                        property real sensitivity: 1
                        property int height: 260 // mirror, aurora and dots
                        property int ringSize: 380
                    }
                    property JsonObject timer: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 200
                        property real y: 1100
                        property real gridColumn: 2
                        property real gridRow: 4
                    }
                    property bool blurWidgets: false
                    property real blurRadius: 32
                    property JsonObject glass: JsonObject {
                        property bool enable: false
                    }
                    property bool shadow: true
                    property list<string> menuHidden: []
                    property JsonObject worldClock: JsonObject {
                        property bool enable: false
                        property list<string> timezones: ["Australia/Sydney", "Asia/Tokyo", "Europe/London", "America/New_York"]
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 4
                        property real gridRow: 0
                        property real z: 0
                        property string sizeMode: "2x2"
                        property bool vertical: false
                        property int clockCount: 4 
                    }
                    property JsonObject todo: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 0
                        property real gridRow: 2
                        property real z: 0
                    }
                    property JsonObject userCard: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 0
                        property real gridRow: 0
                        property real z: 0
                        property string sizeMode: "1x2" 
                    }
                    property JsonObject images: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 6
                        property real gridRow: 0
                        property real z: 0
                    }
                    property JsonObject imageCard: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 8
                        property real gridRow: 2
                        property real z: 0
                        property string path: ""
                        property string sizeMode: "1x2"
                    }
                    property JsonObject sticker: JsonObject {
                        property bool enable: false
                        property list<var> items: [] // if someone sees this and wants to add more stickers, make a PR too lazy 
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real gridColumn: 8
                        property real gridRow: 0
                        property real z: 0
                        property string path: ""
                        property real size: 200
                        property real rotation: 0
                        property string outlineColor: "#ffffff" //dont work =(
                        property real outlineWidth: 8
                    }
                    property JsonObject timers: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property real gridColumn: 0
                        property real gridRow: 6
                        property bool vertical: false
                        property string sizeMode: "3x1" // "3x1" (three tiles), "3x2" (one expanded timer)
                        property string expandedTimer: "pomodoro" // "pomodoro" | "stopwatch" | "countdown"
                    }
                    property JsonObject customText: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 300
                        property real z: 0
                        property string content: "Hello world"
                        property string fontFamily: "Caveat"
                        property int fontSize: 72
                        property string color: "" // "" = automatic, otherwise an Appearance color name
                        property string alignment: "center" // "left", "center", "right"
                        property bool shadow: true
                    }
                }
                property bool animateWallpaperChanges: true
                property string transitionType: "radial"
                property int wipeAngle: 0
                property string wallpaperPath: ""
                property string thumbnailPath: ""
                property bool hideWhenFullscreen: true
                property JsonObject parallax: JsonObject {
                    property bool vertical: true
                    property bool autoVertical: false
                    property bool enableWorkspace: false
                    property real workspaceZoom: 1.07 // Relative to wallpaper size
                    property bool enableSidebar: false
                    property real widgetsFactor: 1.2
                }
                property JsonObject mediaMode: JsonObject {
                    property bool togglePerMonitor: false
                    property string backgroundShape: "Square"
                    property bool enableBackgroundAnimation: true // It **may** cause nausea for someone
                    property bool changeShellColor: true // Changes the shell color to the album color
                    property int backgroundOpacity: 50 // In percent
                    property int backgroundBlurRadius: 120
                    property JsonObject backgroundAnimation: JsonObject {
                        property bool enable: true
                        property int speedScale: 10 // 1: very slow, 10: default, 20: 2x speed etc.
                    }
                    property JsonObject lyrics: JsonObject {
                        property bool enable: true
                    }
                    property JsonObject syllable: JsonObject {
                        property int textHighlightStyle: 0 // 0: vertical, 1: horizontal (not perfect bc its not synced in a word level, but a cool animation to have)
                    }
                }
                property string lockWall: ""
                property bool widgetsLocked: false
                property JsonObject collage: JsonObject {
                    property bool enable: false
                    property int gap: 30
                    property int margin: 30
                    property int radius: 30
                    property int primaryId: 1
                    property int nextId: 2
                    property string tree: "{\"t\":\"leaf\",\"id\":1,\"img\":\"\"}"
                }
                property bool showGrid: true
                property bool showBlur: false
                property real blurRadius: 32
                property string splitRatio: "100" // 25 50 100
                property string splitSide: "left"
                property bool showSnapLines: true
                property JsonObject liveWallpaper: JsonObject {
                    property bool pauseOnBattery: false // Pause as soon as the charger is out
                    property real pauseBelowPercent: 0 // Or only under this charge, 0 to ignore
                }
                property list<string> screenList: [] 
                property bool centeredWallpaper: false
                property string centeredWallpaperShape: "Cookie7Sided"
                property int centeredWallpaperSize: 400
                property string centeredWallpaperColor: "primaryContainer"
                property bool centeredWallpaperOnlyWhenLocked: false
                property string centeredWallpaperImage: ""
                property string wallpaperAnimation: "magic"
                property bool enableWallpaperPreview: false
            }

            property JsonObject bar: JsonObject {
                property JsonObject activeWindow: JsonObject {
                    property bool fixedSize: false
                }

                property JsonObject autoHide: JsonObject {
                    property bool enable: false
                    property int hoverRegionWidth: 2
                    property bool pushWindows: false
                    property JsonObject showWhenPressingSuper: JsonObject {
                        property bool enable: true
                        property int delay: 140
                    }
                }

                property bool bottom: false // Instead of top
                property int cornerStyle: 0 // 0: Hug | 1: Float | 2: Plain rectangle
                property bool floatStyleShadow: true // Show shadow behind bar when cornerStyle == 1 (Float)
                property int barGroupStyle: 0 // 0: Pills | 1: Island (opaque) | 2: Transparent (or maybe line-separated in the future)
                property string topLeftIcon: "spark" // Options: "distro" or any icon name in ~/.config/quickshell/ii/assets/icons
                property int barBackgroundStyle: 1 // 0: Transparent | 1: Visible | 2: Adaptive
                property bool expressiveColors: false
                property string expressiveColorTheme: "content"
                property bool verbose: true
                property bool vertical: false

                property JsonObject styles: JsonObject {
                    property string clock: "default" // default, expressive
                    property string media: "default"
                    property string notification: "default"
                    property string utilButtons: "default"
                    property string workspaces: "default"
                    property string weather: "default"
                    property string dashboard: "default"
                    property string resources: "default"
                    property string policies: "default"
                    property string power: "default"
                    property string battery: "default"
                    property string systray: "default"
                    property string bluetooth: "default"
                    property string keyboard: "default"
                    property string sports: "default"
                }

                property JsonObject mediaPlayer: JsonObject {
                    property bool useFixedSize: false
                    property int customSize: 250
                    property int maxSize: 400
                    property JsonObject artwork: JsonObject {
                        property bool enable: false
                    }
                    property JsonObject lyrics: JsonObject {
                        property bool enable: false
                        property int customSize: 400
                        property string style: "scroller" // Options: scroller, static
                        property bool useGradientMask: true
                    }
                }

                property JsonObject resources: JsonObject {
                    property int memoryWarningThreshold: 95
                    property int swapWarningThreshold: 85
                    property int cpuWarningThreshold: 90
                    property bool expressivePopup: false
                    // Eve custom: resource visibility
                    property bool showCatGif: true // Show the animated cat GIF
                    property bool showStatusDots: true // Show the pulsing status dots
                    property bool showMemory: true // Show memory resource
                    property bool showSwap: true // Show swap resource
                    property bool showCpu: true // Show CPU resource
                    property bool showGpu: true // Show GPU resource
                    property string style: "filled"
                    property bool showValue: false
                    property bool alwaysShowSwap: false
                    property bool alwaysShowCpu: true
                    property bool alwaysShowCpuTemp: false
                    property bool alwaysShowDisk: false
                    property bool alwaysShowRam: true
                }

                property JsonObject dynamicIsland: JsonObject {
                    property bool enabled: false
                    property bool animate: true
                    property string visualizerStyle: "dots" // "dots", "wave", "none"
                    property bool showMediaControls: false
                    property string leftWidget: "none"
                    property string rightWidget: "none"
                }

                property list<string> screenList: [] // List of names, like "eDP-1", find out with 'hyprctl monitors' command

                property JsonObject timers: JsonObject {
                    property bool showPomodoro: true
                    property bool showStopwatch: true
                }
                property JsonObject utilButtons: JsonObject {
                    property bool showScreenSnip: true
                    property bool showColorPicker: false
                    property bool showMicToggle: false
                    property bool showKeyboardToggle: true
                    property bool showDarkModeToggle: true
                    property bool showPerformanceProfileToggle: false
                    property bool showScreenRecord: false
                    property bool showWallpaperToggle: true
                    property bool isRecording: false
                }
                property JsonObject workspaces: JsonObject {
                    property bool monochromeIcons: true
                    property int shown: 10
                    property bool showAppIcons: true
                    property bool alwaysShowNumbers: false
                    property int showNumberDelay: 300 // milliseconds
                    property list<string> numberMap: ["1", "2"] // Characters to show instead of numbers on workspace indicator
                    property bool useWorkspaceMap: true
                    property list<var> workspaceMap: [0, 10]
                    property int maxWindowCount: 1 // Maximum windows to show in one workspace
                    property bool useNerdFont: false
                    property int activeIndicatorOpacity: 100 // 0-100
                    property bool dynamicWorkspaces: false
                    // Eve custom: indicator appearance
                    property string activeIndicatorShape: "pill" // "pill", "rectangle", "roundedSquare", "circle"
                    property real activeIndicatorScale: 1.0 // Scale factor for active indicator (0.5 - 2.0)
                    property bool activeIndicatorUseAccent: false // true = colPrimary (accent), false = m3secondaryContainer (ii-vynx default)
                    property bool useMaterialShapeForActiveIndicator: false // Use MaterialShape component (minimal style)
                    property string materialShapeIndicator: "M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z" // MaterialShape SVG path
                    property string indicatorStyle: "dot" // "dot" or "icon"
                    property string style: "default" // "default", "gnome", "dots", "ticks"
                }
                property JsonObject weather: JsonObject {
                    property bool enable: false
                    property bool enableGPS: true // gps based location
                    property string city: "" // When 'enableGPS' is false
                    property bool useUSCS: false // Instead of metric (SI) units
                    property int fetchInterval: 10 // minutes
                    // Weather comes from Open-Meteo; there is no provider choice
                    // because the old wttr.in path reported coarser conditions.
                }
                property JsonObject indicators: JsonObject {
                    property JsonObject notifications: JsonObject {
                        property bool showUnreadCount: false
                    }
                    property JsonObject record: JsonObject {
                        property bool minimal: false
                    }
                }
                property JsonObject layouts: JsonObject {
                    // Only storing id and layout-specific flags (visible, centered)
                    // Component display info (icon, title) comes from BarComponentRegistry
                    property list<var> left: [
                        {
                            id: "policies_panel_button"
                        }
                    ]
                    property list<var> center: [
                        {
                            id: "music_player"
                        },
                        {
                            id: "workspaces",
                            centered: true
                        },
                        {
                            id: "system_monitor"
                        }
                    ]
                    property list<var> right: [
                        {
                            id: "screen_share_indicator"
                        },
                        {
                            id: "record_indicator"
                        },
                        {
                            id: "weather"
                        },
                        {
                            id: "clock"
                        },
                        {
                            id: "bluetooth_devices"
                        },
                        {
                            id: "keyboard_layout"
                        },
                        {
                            id: "system_tray"
                        },
                        {
                            id: "dashboard_panel_button"
                        }
                    ]
                    property list<string> leftLayout: ["launcherButton", "workspaces", "activeWindow"]
                    property list<string> middleLayout: ["clockWidget"]
                    property list<string> rightLayout: ["sysTray", "utilButtons", "systemIcons", "powerButton"]
                }
                // Separate layout used only by the vertical bar (left/center/right
                // map to top/middle/bottom). Curated to avoid wide components that
                // overflow vertically.
                property JsonObject verticalLayouts: JsonObject {
                    property list<var> left: [
                        {
                            id: "policies_panel_button"
                        }
                    ]
                    property list<var> center: [
                        {
                            id: "music_player"
                        },
                        {
                            id: "workspaces",
                            centered: true
                        },
                        {
                            id: "system_monitor"
                        }
                    ]
                    property list<var> right: [
                        {
                            id: "record_indicator"
                        },
                        {
                            id: "screen_share_indicator"
                        },
                        {
                            id: "keyboard_layout"
                        },
                        {
                            id: "clock"
                        },
                        {
                            id: "battery"
                        },
                        {
                            id: "system_tray"
                        },
                        {
                            id: "dashboard_panel_button"
                        }
                    ]
                }
                property JsonObject tooltips: JsonObject {
                    property bool clickToShow: false
                    property bool compactPopups: false
                    property bool enableBluetoothConnectionPopup: true
                    property bool enable: true
                    property string style: "default"
                }
                property JsonObject sizes: JsonObject {
                    property int height: 40 // horizontal mode
                    property int width: 46 // vertical mode
                }

                property JsonObject networkSpeed: JsonObject {
                    property int displayMode: 0 // 0: total, 1: download, 2: upload, 3: both, 4: icon
                    property bool showIcons: true
                    property int iconPosition: 0 // 0: Left, 1: Right
                    property int updateInterval: 1000 // ms
                    property bool autoHide: true
                }
                property bool showFrame: false
                property real frameThickness: 4
                property string frameColor: "black"
                property bool followFrameColor: false
                property bool centerOnlyReserveFrame: false
                property string groupColor: "layer1"
                property string borderless: "pills"
                property list<var> widgetStyles: []
                property bool showBackground: true
                property JsonObject aiUsage: JsonObject {
                    property int tokenLimit: 1000000
                    property int updateInterval: 60
                }
                property JsonObject divider: JsonObject {
                    property string style: "rect" // rect - dot - space
                    property int spacing: 20
                }
                property JsonObject battery: JsonObject {
                    property string style: "bar"
                    property bool showPercentage: true
                    property bool showCharging: true
                }
                property JsonObject media: JsonObject {
                    property string preferredPlayer: ""
                    property bool alwaysVisible: false
                    property bool onlyTitle: false
                    property int maxWidth: 280
                    property int minWidth: 100
                    property bool showLyrics: false
                }
            }

            property JsonObject battery: JsonObject {
                property int low: 20
                property int critical: 5
                property int full: 101
                property bool automaticSuspend: true
                property int suspend: 3
                property int peripheralLow: 20
                property int peripheralCritical: 5
                property bool peripheralNotify: true
            }

            property JsonObject calendar: JsonObject {
                property string locale: "en-GB"

                // Google Calendar arrives through vdirsyncer into local calendars
                // that khal reads. Both tools are configured per user
                // (~/.config/vdirsyncer, ~/.config/khal); these options only say
                // where ii finds them and whether ii keeps them synced.
                property string khalPath: "" // Empty: look up khal on PATH, then ~/.local/bin/khal
                property list<string> disabledCalendars: [] // Names from `khal printcalendars`
                property JsonObject sync: JsonObject {
                    property bool enable: false // Opt-in
                    property bool onStartup: true
                    property int intervalMinutes: 15 // 0 turns the repeating sync off
                    property string command: "vdirsyncer sync" // Run through `bash -lc`, so PATH and uv tools work
                }
            }

            // Sleep-cycle hints (the bar indicator and the desktop widget). The times
            // are counted back from the alarm rather than forward from "now": waking
            // at the top of a cycle is what keeps a short night from hurting.
            property JsonObject sleep: JsonObject {
                property string wakeTime: "06:15" // "HH:mm"
                property string mode: "auto" // "auto" follows the school calendar; "alarm" / "predict" override it
                property int cycleMinutes: 90
                property int fallAsleepMinutes: 15 // time it takes to actually drop off
                property int maxCycles: 6
                property int minCycles: 3 // the last boundary still offered in the evening
            }

            property JsonObject cheatsheet: JsonObject {
                // Use a nerdfont to see the icons
                // 0: 󰖳  | 1: 󰌽 | 2: 󰘳 | 3:  | 4: 󰨡
                // 5:  | 6:  | 7: 󰣇 | 8:  | 9: 
                // 10:  | 11:  | 12:  | 13:  | 14: 󱄛
                property string superKey: ""
                property bool useMacSymbol: false
                property bool splitButtons: false
                property bool useMouseSymbol: false
                property bool useFnSymbol: false
                property bool allowEditing: true
                property string categoryOrder: ""
                property JsonObject fontSize: JsonObject {
                    property int key: Appearance.font.pixelSize.smaller
                    property int comment: Appearance.font.pixelSize.smaller
                }
            }

            property JsonObject conflictKiller: JsonObject {
                property bool autoKillNotificationDaemons: false
                property bool autoKillTrays: false
            }

            property JsonObject crosshair: JsonObject {
                // Valorant crosshair format. Use https://www.vcrdb.net/builder
                property string code: "0;P;d;1;0l;10;0o;2;1b;0"
            }

            property JsonObject dock: JsonObject {
                property bool enable: false
                property bool isolateMonitors: false
                property bool monochromeIcons: true
                property bool dimInactiveIcons: false
                property real height: 60
                property real hoverRegionHeight: 2
                property bool pinnedOnStartup: false
                property bool enablePreview: true
                property bool showTooltips: true
                property bool scrollToCycleWindows: true
                property bool revealOnEmptyWorkspace: true
                property bool enableMediaWidget: false
                property string position: "bottom"
                property list<string> pinnedApps: ["org.kde.dolphin", "kitty",]
                property list<string> ignoredAppRegexes: []
                property list<string> pinnedFiles: []
                property bool showBackground: true
                property string style: "float" // float | hug
                property bool showBorder: true
                property real borderWidth: 1
                property string borderColor: "layer0Border"
                property string backgroundColor: "layer0"
                property real radius: 23
                property bool followFrameColor: false
                property bool showPreviews: true
                property real iconSize: 33
                property real iconSpacing: 0
                property bool showPinButton: true
                property bool showAppsButton: true
                property bool showMedia: true
                property real magnification: 1.2
                property bool magnify: false
                property bool hoverToReveal: true // When false, only reveals on empty workspace
            }

            property JsonObject hyprland: JsonObject {
                property string defaultHyprlandLayout: "dwindle" // Options: dwindle, monocle, master // It's best to not use scrolling
                property JsonObject animations: JsonObject {
                    property string animation: "normal"
                    property bool enable: true
                }
                property JsonObject autostartApps: JsonObject {
                    property bool enable: false
                    property list<var> apps: []
                }
                property JsonObject decoration: JsonObject {
                    property int rounding: 22
                    property real activeOpacity: 1.0
                    property real inactiveOpacity: 0.9
                    property JsonObject blur: JsonObject {
                        property bool enabled: true
                        property int size: 1
                        property int passes: 3
                    }
                    property JsonObject shadow: JsonObject {
                        property bool enabled: true
                        property int range: 4
                    }
                }
                property JsonObject general: JsonObject {
                    property int borderSize: 1
                    property int gapsIn: 2
                    property int gapsOut: 5
                    property string layout: "dwindle"
                    // Window border colors. Disabled by default so the colors
                    // generated by matugen in hyprland/colors.lua keep applying.
                    property JsonObject borderColor: JsonObject {
                        property bool enable: false
                        // Palette roles, resolved by Appearance.getColorFromName()
                        property string activeRole: "layer0Border"
                        property string inactiveRole: "layer0Border"
                        property real activeOpacity: 0.47
                        property real inactiveOpacity: 0.2
                    }
                }
                property JsonObject idle: JsonObject {
                    property int lock: 300
                    property int screenOff: 600
                    property int suspend: 10800
                }
                property JsonObject input: JsonObject {
                    property string kbLayout: "us"
                    property bool numlock: true
                    property int repeatDelay: 250
                    property int repeatRate: 35
                    property int followMouse: 1
                    property JsonObject touchpad: JsonObject {
                        property bool naturalScroll: false
                        property bool disableWhileTyping: true
                        property bool clickfingerBehavior: false
                        property real scrollFactor: 0.7
                    }
                }
                property JsonObject misc: JsonObject {
                    property bool focusOnActivate: false
                }
            }

            property JsonObject interactions: JsonObject {
                property JsonObject scrolling: JsonObject {
                    property bool fasterTouchpadScroll: false // Enable faster scrolling with touchpad
                    property int mouseScrollDeltaThreshold: 120 // delta >= this then it gets detected as mouse scroll rather than touchpad
                    property int mouseScrollFactor: 120
                    property int touchpadScrollFactor: 450
                    property real touchpadSensitivity: 3.5
                    property real flingFriction: 0.002
                    property real flingStopThreshold: 0.01
                    property real bounceDamping: 0.3
                    property int wheelScrollAmount: 100
                    property int wheelDurationMin: 200
                    property int wheelDurationMax: 400
                }
                property JsonObject deadPixelWorkaround: JsonObject { // Hyprland leaves out 1 pixel on the right for interactions
                    property bool enable: false
                }
            }

            property JsonObject language: JsonObject {
                property string ui: "en_US" // UI language. "auto" for system locale, or specific language code like "zh_CN", "en_US"
                property JsonObject translator: JsonObject {
                    property string engine: "auto" // Run `trans -list-engines` for available engines. auto should use google
                    property string targetLanguage: "auto" // Run `trans -list-all` for available languages
                    property string sourceLanguage: "auto"
                }
            }

            property JsonObject launcher: JsonObject {
                property list<string> pinnedApps: ["org.kde.dolphin", "kitty", "cmake-gui"]
            }

            property JsonObject light: JsonObject {
                property JsonObject night: JsonObject {
                    property bool automatic: true
                    property bool followSun: false // Use sunset/sunrise instead of fixed times
                    property string from: "19:00" // Format: "HH:mm", 24-hour time
                    property string to: "06:30"   // Format: "HH:mm", 24-hour time
                    property int colorTemperature: 5000
                }
                property JsonObject antiFlashbang: JsonObject {
                    property bool enable: false
                }
            }

            property JsonObject lock: JsonObject {
                property bool useHyprlock: false
                property bool launchOnStartup: false
                property bool showWidgets: false
                property JsonObject blur: JsonObject {
                    property bool enable: true
                    property real radius: 100
                    property real extraZoom: 1.1
                    property int size: 20
                }
                property bool centerClock: true
                property bool showLockedText: true
                property JsonObject security: JsonObject {
                    property bool unlockKeyring: true
                    property bool requirePasswordToPower: false
                }
                property bool materialShapeChars: true
                property bool showMedia: true
                property bool showToolbars: true
            }

            property JsonObject media: JsonObject {
                // Attempt to remove dupes (the aggregator playerctl one and browsers' native ones when there's plasma browser integration)
                property bool filterDuplicatePlayers: true

                // Automatically sets the active player to a newly detected player if its identifier matches the value specified in the priorityPlayer property like "spotify" or "google-chrome"
                // This comparison uses the desktopEntry property of MprisPlayer (which is the name of the app casting the media)
                property string priorityPlayer: ""
            }

            property JsonObject networking: JsonObject {
                property string userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36"
            }

            property JsonObject notifications: JsonObject {
                property int timeout: 7000
                property JsonObject forceMonitor: JsonObject {
                    property bool enable: false
                    property string name: "" // Name of the monitor to show notifications on, like "eDP-1". Find out with 'hyprctl monitors' command
                }
                property string position: "top_right"
            }

            property JsonObject osd: JsonObject {
                property int timeout: 2500
            }

            property JsonObject osk: JsonObject {
                property string layout: "qwerty_full"
                property bool pinnedOnStartup: false
            }

            property JsonObject overlay: JsonObject {
                property bool openingZoomAnimation: true
                property bool darkenScreen: true
                property real clickthroughOpacity: 0.8
                property JsonObject floatingImage: JsonObject {
                    property string imageSource: "https://media.tenor.com/H5U5bJzj3oAAAAAi/kukuru.gif"
                    property real scale: 0.5
                }
                property JsonObject notes: JsonObject {
                    property bool showTabs: true
                    property bool allowEditingIcon: true
                }
                property JsonObject media: JsonObject {
                    property int backgroundOpacityPercentage: 100
                    property bool useGradientMask: true
                    property bool showSlider: true
                    property int lyricSize: Appearance.font.pixelSize.larger
                }
            }

            property JsonObject overview: JsonObject {
                property bool enable: true
                property real scale: 0.18 // Relative to screen size
                property real rows: 3
                property real columns: 1
                property bool orderRightLeft: false
                property bool orderBottomUp: false
                property bool showIcons: true
                property bool centerIcons: true
                property bool useWorkspaceMap: true
                property list<var> workspaceMap: [0, 10]
                property bool showOpeningAnimation: true

                property JsonObject scrollingStyle: JsonObject {

                    property int dimPercentage: 50 // 0-75
                    property string backgroundStyle: "blur" // Options: transparent, blur, dim
                    property string zoomStyle: "in"         // Options: in, out
                }
                property string style: "default"
            }

            property JsonObject regionSelector: JsonObject {
                property bool showOnlyOnFocusedMonitor: false
                property JsonObject targetRegions: JsonObject {
                    property bool windows: true
                    property bool layers: false
                    property bool content: true
                    property bool showLabel: false
                    property real opacity: 0.3
                    property real contentRegionOpacity: 0.8
                    property int selectionPadding: 5
                }
                property JsonObject rect: JsonObject {
                    property bool showAimLines: true
                }
                property JsonObject circle: JsonObject {
                    property int strokeWidth: 6
                    property int padding: 10
                }
                property JsonObject annotation: JsonObject {
                    property bool useSatty: false
                }
            }

            property JsonObject resources: JsonObject {
                property int updateInterval: 3000
                property int historyLength: 60
            }

            property JsonObject lyricsService: JsonObject {
                property bool enable: true
                property bool enableGenius: true
                property bool enableLrclib: true
            }

            property JsonObject tailscale: JsonObject {
                property bool enabled: false
                property bool autoConnect: false
                property bool stopDaemonWhenDisabled: true
                property string exitNode: ""
                property bool acceptDns: true
                property bool shieldsUp: false
                property bool ssh: false
                property list<string> advertiseRoutes: []
                property bool advertiseExitNode: false
            }

            property JsonObject vpn: JsonObject {
                property bool enabled: false
                property bool autoConnect: false
                property string defaultProvider: "networkmanager"
                property string defaultProfile: ""
                property string defaultLocation: ""
                property string recentProvider: "networkmanager"
            }

            property JsonObject email: JsonObject {
                property bool enabled: false
                property int refreshIntervalMinutes: 5
                property bool enableUnreadBadges: false
            }

            property JsonObject notes: JsonObject {
                property bool enabled: false
            }

            property JsonObject tray: JsonObject {
                property bool monochromeIcons: true
                property bool showItemId: false
                property bool invertPinnedItems: true // Makes the below a whitelist for the tray and blacklist for the pinned area
                property list<var> pinnedItems: ["Fcitx"]
                property bool filterPassive: true
                property bool hidePinButton: false
            }

            property JsonObject update: JsonObject {
                property string scriptPath: ""
                property string scriptFlags: "--no-backup --no-confirm"
            }

            property JsonObject musicRecognition: JsonObject {
                property int timeout: 16
                property int interval: 4
            }

            property JsonObject search: JsonObject {
                property list<var> aliases: []
                property int nonAppResultDelay: 30 // This prevents lagging when typing
                property string engineBaseUrl: "https://www.google.com/search?q="
                property list<string> excludedSites: ["quora.com", "facebook.com"]
                property string fileSearchDirectory: "/home"
                property bool blurFileSearchResultPreviews: false
                property bool sloppy: false // Uses levenshtein distance based scoring instead of fuzzy sort. Very weird.
                property JsonObject prefix: JsonObject {
                    property bool showDefaultActionsWithoutPrefix: true
                    property string action: "/"
                    property string app: ">"
                    property string clipboard: ";"
                    property string fileSearch: ","
                    property string emojis: ":"
                    property string math: "="
                    property string shellCommand: "$"
                    property string webSearch: "?"
                    property string keybinds: "<"
                    property string symbols: "."
                    property string authenticator: "!" // TOTP codes
                    property string dictionary: "d" // word lookups ("d word")
                    property string urban: "ud" // Urban Dictionary ("ud term")
                    property string translation: "t" // translation ("t text")
                }
                property JsonObject imageSearch: JsonObject {
                    property string imageSearchEngineBaseUrl: "https://lens.google.com/uploadbyurl?url="
                    property bool useCircleSelection: false
                }
                property list<var> clipboardPins: []
                property bool clipboardPreviewPopup: false
                property JsonObject authenticator: JsonObject {
                    property bool enable: true
                    property int digits: 6
                    property int period: 30
                    property string algorithm: "SHA1"
                    property int clearClipboardAfter: 0 // seconds; 0 keeps the code in the clipboard
                }
            }

            property JsonObject sidebar: JsonObject {
                property list<string> tabOrder: []
                property string position: "default"
                property bool keepRightSidebarLoaded: true
                property JsonObject translator: JsonObject {
                    property bool enable: false
                    property int delay: 300 // Delay before sending request. Reduces (potential) rate limits and lag.
                }
                property JsonObject ai: JsonObject {
                    property bool autoScroll: true
                    property bool reducedMotion: false
                    property string greeting: ""
                    property list<string> pinnedModels: []
                    property bool emptyStateKeys: false
                    property string sendKey: "enter"
                    property list<var> barKeys: []
                    property bool textFadeIn: false
                    property bool showProviderAndModelButtons: true
                    property string density: "comfortable" // Options: comfortable, compact
                    property bool showTimestamps: false
                    property bool showResponseTime: false
                    property bool showAnswerModel: true
                    property bool collapseLongAnswers: false
                    property string activityDefault: "auto" // Options: auto, expanded, collapsed
                    property bool codeWrap: false
                    property bool codeLineNumbers: false
                    property bool renderMarkdown: true
                    property bool renderLatex: true
                }
                property JsonObject booru: JsonObject {
                    property bool allowNsfw: false
                    property string defaultProvider: "yandere"
                    property int limit: 20
                    property string player: "mpv" // Options: mpv, native
                    property string previewQuality: "preview" // Options: preview, sample, full
                    property real rowTooShortThreshold: 250
                    property list<string> popularTags: ["scenery", "1girl", "landscape", "cat", "wallpaper"]
                    property JsonObject zerochan: JsonObject {
                        property string username: "[unset]"
                    }
                }
                property JsonObject cornerOpen: JsonObject {
                    property bool enable: false
                    property bool bottom: false
                    property bool valueScroll: true
                    property bool clickless: false
                    property int cornerRegionWidth: 250
                    property int cornerRegionHeight: 5
                    property bool visualize: false
                    property bool clicklessCornerEnd: true
                    property int clicklessCornerVerticalOffset: 1
                    property string bottomLeftAction: "sidebarLeftOpen"
                    property string bottomRightAction: "sidebarRightOpen"
                }

                property JsonObject quickToggles: JsonObject {
                    property string style: "android" // Options: classic, android
                    property JsonObject android: JsonObject {
                        property int columns: 5
                        property list<var> toggles: [
                            {
                                "size": 2,
                                "type": "network"
                            },
                            {
                                "size": 1,
                                "type": "idleInhibitor"
                            },
                            {
                                "size": 2,
                                "type": "darkMode"
                            },
                            {
                                "size": 1,
                                "type": "mic"
                            },
                            {
                                "size": 2,
                                "type": "audio"
                            },
                            {
                                "size": 2,
                                "type": "nightLight"
                            }
                        ]
                    }
                }

                property JsonObject quickSliders: JsonObject {
                    property bool enable: true
                    property bool showMic: true
                    property bool showGamma: true
                    property bool showVolume: true
                    property bool showBrightness: false // gamma setting also works for brightness
                }
                property list<string> sectionOrder: ["banner", "quickToggles", "sliders", "media", "notifications", "bottom"]
                property bool banner: true
                property bool bottomGroup: true
                property bool mediaPlayer: false
                property string bannerImage: ""
                property real bannerFocusX: 0.5
                property real bannerFocusY: 0.5
                property string leftLastPage: "home"
                property bool leftRememberPage: true
                property JsonObject football: JsonObject {
                    property bool enable: false
                    property int legs: 4
                    property list<string> markets: ["result", "goals", "corners"]
                    property bool alerts: false
                    property string alertsScope: "parlay"
                    property bool goalSound: false
                    property string goalSoundPath: ""
                    property bool cornerSound: false
                    property string cornerSoundPath: ""
                    property int soundVolume: 100
                    property bool notify: true
                }
                property JsonObject media: JsonObject {
                    property bool enable: true
                    property bool artColors: false
                    property string artShape: "Oval"
                    property bool showLyrics: true
                    property bool shapeArt: false
                    property bool blurredBackground: false
                }
            }

            property JsonObject screenRecord: JsonObject {
                property string savePath: Directories.videos.replace("file://", "") // strip "file://"
                property string encoder: "auto" // "auto" | "hardware" | "software"
                property string device: "" // VAAPI render node override; empty = auto-pick
                property int framerate: 60 // 0 = native monitor rate
                property int quality: 24 // qp (vaapi) / crf (x264); lower = better
                property string audioCodec: "" // empty = wf-recorder default
                property bool systemAudio: false
                property bool microphone: false
            }

            property JsonObject screenSnip: JsonObject {
                property string savePath: "" // only copy to clipboard when empty
            }

            property JsonObject screenTranslator: JsonObject {
                property string provider: "google" // "google" | "local" | "free"
                property string targetLanguage: "" // empty = fallback to language.ui
                property JsonObject local: JsonObject {
                    property string tesseractDataDir: "" // empty = ~/.local/share/tessdata
                    property string tesseractModel: "fast" // "fast" | "best"
                }
            }

            property JsonObject sounds: JsonObject {
                property bool battery: false
                property bool pomodoro: false
                property bool timer: false
                property string theme: "freedesktop"
            }

            property JsonObject time: JsonObject {
                // https://doc.qt.io/qt-6/qtime.html#toString
                property string format: "hh:mm:ss"
                property string shortDateFormat: "dd/MM"
                property string longDateFormat: "dd/MM/yyyy"
                property string dateWithYearFormat: "dd/MM/yyyy"
                property string dateFormat: "ddd, dd/MM"
                property int firstDayOfWeek: 0 // 0: Monday, 1: Tuesday, 2: Wednesday, 3: Thursday, 4: Friday, 5: Saturday, 6: Sunday

                property JsonObject pomodoro: JsonObject {
                    property int breakTime: 300
                    property int cyclesBeforeLongBreak: 4
                    property int focus: 1500
                    property int longBreak: 900
                }

                property bool secondPrecision: false
                property bool showDate: true
            }

            property JsonObject updates: JsonObject {
                property bool enableCheck: true
                property int checkInterval: 120 // minutes
                property int adviseUpdateThreshold: 75 // packages
                property int stronglyAdviseUpdateThreshold: 200 // packages
            }

            property JsonObject wallpapers: JsonObject {
                property string service: "wallhaven" // wallhaven | unsplash
                property string sort: "favourites"
                property bool showAnimeResults: false
                property JsonObject paths: JsonObject {
                    property string download: FileUtils.trimFileProtocol(`${Directories.pictures}/wallpapers`)
                    property string nsfw: FileUtils.trimFileProtocol(`${Directories.pictures}/wallpapers/nsfw`)
                }
            }

            property JsonObject wallpaperSelector: JsonObject {
                property bool useSystemFileDialog: false
                property bool animeWallpapers: false // Homework folder + Konachan random-wallpaper button
                property list<var> directories: [
                    {
                        "icon": "wallpaper",
                        "name": "Wallpapers",
                        "path": `${Directories.pictures}/Wallpapers`
                    }
                ]
                property bool showBlurBackground: false
                property bool showHomePath: true
                property string userPath: "" // This can be set to any path and it will show up as a quick access in the wallpaper selector"
                property string liveWallpapersPath: ""
                property bool showSearchbar: true
                property int columns: 4
                property bool closeAfterSelection: true
                property int changeInterval: 0 
                property string sortMode: "time"
                property string wallhavenApiKey: "" // fallback; keyring ("/wallhaven <key>") takes precedence
                property string wallhavenCategories: "111"
                property string wallhavenPurity: "100"
                property string wallhavenSorting: "relevance"
                property string wallhavenOrder: "desc"
                property string wallhavenRatios: ""
                property string wallhavenColors: ""
                property string wallhavenQuery: ""
                property string wallhavenTopRange: "1y"
            }

            property JsonObject windows: JsonObject {
                property bool showTitlebar: true // Client-side decoration for shell apps
                property bool centerTitle: true
            }

            property JsonObject hacks: JsonObject {
                property int arbitraryRaceConditionDelay: 20 // milliseconds
            }

            property JsonObject workSafety: JsonObject {
                property JsonObject enable: JsonObject {
                    property bool wallpaper: false
                    property bool clipboard: false
                }
                property JsonObject triggerCondition: JsonObject {
                    property list<string> networkNameKeywords: ["airport", "cafe", "college", "company", "eduroam", "free", "guest", "public", "school", "university"]
                    property list<string> fileKeywords: ["anime", "booru", "ecchi", "hentai", "yande.re", "konachan", "breast", "nipples", "pussy", "nsfw", "spoiler", "girl"]
                    property list<string> linkKeywords: ["hentai", "porn", "sukebei", "hitomi.la", "rule34", "gelbooru", "fanbox", "dlsite"]
                }
            }

            property JsonObject waffles: JsonObject {
                // Some spots are kinda janky/awkward. Setting the following to
                // false will make (some) stuff also be like that for accuracy.
                // Example: the right-click menu of the Start button
                property JsonObject tweaks: JsonObject {
                    property bool switchHandlePositionFix: true
                    property bool smootherMenuAnimations: true
                    property bool smootherSearchBar: true
                }
                property JsonObject bar: JsonObject {
                    property bool bottom: true
                    property bool leftAlignApps: false
                }
                property JsonObject actionCenter: JsonObject {
                    property list<string> toggles: ["network", "bluetooth", "easyEffects", "powerProfile", "idleInhibitor", "nightLight", "darkMode", "antiFlashbang", "cloudflareWarp", "mic", "musicRecognition", "notifications", "onScreenKeyboard", "gameMode", "screenSnip", "colorPicker"]
                }
                property JsonObject calendar: JsonObject {
                    property bool force2CharDayOfWeek: true
                }
            }
            property JsonObject custom: JsonObject {
                property string distroIcon: "google-gemini-symbolic"
                property bool colorizeIcon: true
                property string iconColor: "onLayer0"
                property string iconsPath: ""
            }
            property JsonObject settings: JsonObject {
                property string style: "default" // default - minimal - dashboard
                property real borderSize: 1
                property real animationSpeed: 1
                property string borderColor: "layer0Border"
                property list<string> collapsedSections: []
            }
        }
    }
}
