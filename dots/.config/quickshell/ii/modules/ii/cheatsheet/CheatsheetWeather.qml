import "palette.js" as Mac
import qs.modules.ii.background.widgets.weather
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * Weather page of the cheat sheet.
 *
 * The bar item answers "what do I wear right now"; this page answers the rest:
 * a chosen day's hours, the following week's temperature range and the readings
 * that the popup does not have room for. Data is the same Weather singleton the
 * bar uses, so both always show the same fetch.
 *
 * The hourly and daily forecast use the same strip: a temperature line through
 * the values and thin precipitation bars under it. Left/right move the chosen
 * day through Open-Meteo's whole range (92 days back, 16 ahead); the reserved
 * notices strip above the forecasts changes with that day.
 *
 * Colours are Catppuccin Macchiato (the cheat sheet's own palette, shared with
 * the periodic table), so the page keeps its identity whatever wallpaper the
 * shell theme is derived from. Bar colour is precipitation intensity; the
 * header carries the light/moderate/heavy legend.
 *
 * Press R to refresh; Escape still closes the cheat sheet.
 */
Item {
    id: root
    property int tabIndex: -1
    readonly property bool isCurrentPage: root.tabIndex >= 0 && root.tabIndex === Persistent.states.cheatsheet.tabIndex
    readonly property var w: Weather.data
    readonly property var allDays: Weather.forecastDailyAll ?? []
    readonly property var allHours: Weather.forecastHourlyAll ?? []
    /** Empty means "today"; otherwise the date the user stepped to. */
    property string selectedDate: ""

    readonly property string activeDate: {
        if (root.selectedDate && root.allDays.some(d => d.date === root.selectedDate))
            return root.selectedDate;
        const observed = String(root.w.observedAt || "").slice(0, 10);
        return observed || Weather.todayDate || "";
    }
    readonly property int selectedIndex: {
        const i = root.allDays.findIndex(d => d.date === root.activeDate);
        if (i >= 0) return i;
        return Weather.todayIndex >= 0 ? Weather.todayIndex : -1;
    }
    readonly property var selectedDay: root.selectedIndex >= 0 ? root.allDays[root.selectedIndex] : null
    readonly property var days: root.selectedIndex >= 0
        ? root.allDays.slice(root.selectedIndex, root.selectedIndex + 7) : []
    /** Today rolls forward from the current hour; a browsed day runs 00–23. */
    readonly property var hours: {
        if (!root.activeDate) return [];
        if (root.isToday && root.nowHourKey) {
            const start = root.allHours.findIndex(h => String(h.iso).slice(0, 13) >= root.nowHourKey);
            if (start >= 0) return root.allHours.slice(start, start + 24);
        }
        return root.allHours.filter(h => h.date === root.activeDate);
    }
    readonly property bool isToday: root.activeDate !== ""
        && root.activeDate === (Weather.todayDate || String(root.w.observedAt || "").slice(0, 10))
    /** Fixed, so a longer phase name cannot narrow the sun chart beside it. */
    readonly property int moonColumnWidth: 138

    readonly property bool canPrev: root.selectedIndex > 0
    readonly property bool canNext: root.selectedIndex >= 0 && root.selectedIndex < root.allDays.length - 1

    // --- Sun & moon -----------------------------------------------------
    property int sunTick: 0
    /** Location clock in epoch seconds, not the machine's clock. */
    readonly property real sunNow: {
        root.sunTick;
        return Date.now() / 1000 + (Number(root.w.utcOffsetSeconds) || 0);
    }
    /** The location's current hour, as the ISO prefix hourly entries use. */
    readonly property string nowHourKey: {
        root.sunTick;
        const offset = Number(root.w.utcOffsetSeconds);
        if (root.w.hasData && !isNaN(offset)) {
            const d = new Date(Date.now() + offset * 1000);
            const pad = n => String(n).padStart(2, "0");
            return d.getUTCFullYear() + "-" + pad(d.getUTCMonth() + 1) + "-"
                + pad(d.getUTCDate()) + "T" + pad(d.getUTCHours());
        }
        return String(root.w.observedAt || "").slice(0, 13);
    }
    readonly property int sunriseMinutes: root.selectedDay ? root.clockMinutes(root.selectedDay.sunrise) : -1
    readonly property int sunsetMinutes: root.selectedDay ? root.clockMinutes(root.selectedDay.sunset) : -1
    readonly property string sunriseClock: root.selectedDay?.sunrise || ""
    readonly property string sunsetClock: root.selectedDay?.sunset || ""
    readonly property int nowMinutes: {
        if (!root.isToday || !root.w.hasData) return -1;
        const minutes = Math.floor(root.sunNow / 60) % 1440;
        return ((minutes % 1440) + 1440) % 1440;
    }
    readonly property bool sunIsUp: root.isToday && root.w.hasData && root.sunriseMinutes >= 0
        && root.nowMinutes >= root.sunriseMinutes && root.nowMinutes < root.sunsetMinutes
    readonly property string sunDaylightText: root.sunriseMinutes >= 0 && root.sunsetMinutes > root.sunriseMinutes
        ? root.durationText((root.sunsetMinutes - root.sunriseMinutes) * 60) : "--"
    readonly property string sunStatusText: {
        if (!root.isToday || !root.w.hasData || root.sunriseMinutes < 0) return "";
        if (root.sunIsUp)
            return Translation.tr("Sets in %1").arg(root.durationText((root.sunsetMinutes - root.nowMinutes) * 60));
        let untilRise = root.sunriseMinutes - root.nowMinutes;
        if (untilRise <= 0) untilRise += 1440;
        return Translation.tr("Rises in %1").arg(root.durationText(untilRise * 60));
    }
    readonly property string sunStatusLabel: root.selectedDay
        ? (root.isToday ? root.sunStatusText : root.dayLabel(root.activeDate)) : ""
    /** 0 = new, 0.5 = full; the mean synodic month from a known new moon. */
    readonly property real moonPhase: {
        if (!root.activeDate) return 0;
        const p = root.activeDate.split("-");
        const synodic = 29.530588853 * 86400;
        const newMoon = Date.UTC(2000, 0, 6, 18, 14) / 1000;
        // Local noon, expressed on the shifted clock the phase formula uses.
        const epoch = Date.UTC(Number(p[0]), Number(p[1]) - 1, Number(p[2]), 12) / 1000;
        let phase = ((epoch - newMoon) % synodic) / synodic;
        if (phase < 0) phase += 1;
        return phase;
    }
    readonly property real moonIllumination: (1 - Math.cos(2 * Math.PI * root.moonPhase)) / 2
    readonly property string moonIlluminationText: Math.round(root.moonIllumination * 100) + "%"
    /** Moonrise/moonset minutes into the selected day, -1 when none. */
    readonly property var moonTimes: {
        if (!root.w.hasData || !root.selectedDay)
            return { rise: -1, set: -1 };
        const p = root.activeDate.split("-");
        const offset = Number(root.w.utcOffsetSeconds) || 0;
        const dayStart = Date.UTC(Number(p[0]), Number(p[1]) - 1, Number(p[2])) / 1000;
        return root.findMoonRiseSet(dayStart, offset, Number(root.w.latitude) || 0, Number(root.w.longitude) || 0);
    }
    readonly property real moonriseMinutes: root.moonTimes.rise
    readonly property real moonsetMinutes: root.moonTimes.set

    // Keeps the sun marker and moon phase honest while the page stays open.
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: root.sunTick++
    }

    // --- Catppuccin Macchiato -------------------------------------------
    readonly property color macCrust: Mac.colors.crust
    readonly property color macSky: Mac.colors.sky
    readonly property color macBlue: Mac.colors.blue
    readonly property color macTeal: Mac.colors.teal
    readonly property color macPeach: Mac.colors.peach
    readonly property color macGreen: Mac.colors.green
    readonly property color macYellow: Mac.colors.yellow
    readonly property color macLavender: Mac.colors.lavender
    readonly property color macMauve: Mac.colors.mauve
    readonly property color macPink: Mac.colors.pink
    readonly property color macRed: Mac.colors.red
    readonly property color macText: Mac.colors.text
    readonly property color macSubtext: Mac.colors.subtext0

    function tint(base, alpha) {
        return Qt.rgba(base.r, base.g, base.b, alpha);
    }

    readonly property string precipUnit: Weather.useUSCS ? "in" : "mm"

    implicitWidth: 1080
    implicitHeight: Math.max(320, content.implicitHeight)

    /** One compact reading: 24px glyph tile, label over value. */
    component ReadingTile: Rectangle {
        id: tile
        property string label: ""
        property string value: "--"
        property string symbol: "info"
        /// 0..1 gauge for the reading, or -1 for no gauge.
        property real fraction: -1
        property color barColor: root.macBlue

        Layout.fillWidth: true
        implicitHeight: 40
        radius: Appearance.rounding.small
        color: Appearance.colors.colSurfaceContainerHigh

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 8

            Rectangle {
                implicitWidth: 24
                implicitHeight: 24
                radius: 8
                color: root.tint(root.macSubtext, 0.12)

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: tile.symbol
                    iconSize: 15
                    fill: 0
                    color: root.macSubtext
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: tile.label
                    font.pixelSize: Appearance.font.pixelSize.smallest - 1
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: 0.8
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: tile.value
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnSurface
                    elide: Text.ElideRight
                }

                // A reading is more useful as a position on its scale than as
                // a lone number: the track is the range, the fill is the value.
                Rectangle {
                    visible: tile.fraction >= 0
                    Layout.fillWidth: true
                    Layout.topMargin: 3
                    implicitHeight: 3
                    radius: 1.5
                    color: root.tint(root.macSubtext, 0.15)

                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, tile.fraction))
                        height: parent.height
                        radius: parent.radius
                        color: tile.barColor
                    }
                }
            }
        }
    }

    /** One needle, pointing the way the label names the bearing. */
    component WindArrow: MaterialSymbol {
        id: windArrow
        property real degrees: 0

        // Material's plain north arrow: a shaft and a head, which stays legible
        // at 20 px where the navigator glyphs turned into a blob. It points
        // north by default, so the bearing needs no offset.
        text: "arrow_upward"
        fill: 1
        // MaterialSymbol rasterises natively with no hinting, which is crisp at
        // whole sizes but stair-steps badly once the dial asks for a fraction
        // of it; Qt's rasteriser keeps the curves smooth when rotated.
        renderType: Text.QtRendering
        rotation: windArrow.degrees % 360
        Behavior on rotation {
            NumberAnimation { duration: 450; easing: Easing.OutCubic }
        }
    }

    /** Small compass dial around the needle, so the direction has a reference. */
    component WindDial: Item {
        id: dial
        property real degrees: 0
        property color arrowColor: Appearance.colors.colOnSurfaceVariant
        property real dialSize: 28

        implicitWidth: dialSize
        implicitHeight: dialSize
        Layout.alignment: Qt.AlignVCenter

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: root.tint(dial.arrowColor, 0.08)
            border.width: 1
            border.color: root.tint(dial.arrowColor, 0.2)
        }

        // North mark, so the needle is not just a floating arrow.
        Rectangle {
            width: 2
            height: 4
            radius: 1
            color: root.macSubtext
            opacity: 0.8
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 2
        }

        // Drawn in the tile's own text colour, not an accent: the dial reads as
        // part of the reading, the way every other glyph tile does.
        WindArrow {
            anchors.centerIn: parent
            iconSize: Math.round(dial.dialSize * 0.78)
            color: dial.arrowColor
            degrees: dial.degrees
        }
    }

    /** Wind + gusts in one double-width tile, led by the compass. */
    component WindTile: Rectangle {
        id: windTile
        Layout.fillWidth: true
        Layout.columnSpan: 2
        implicitHeight: 40
        radius: Appearance.rounding.small
        color: Appearance.colors.colSurfaceContainerHigh

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 8

            WindDial {
                dialSize: 28
                degrees: root.w.windDeg
                opacity: root.w.hasData ? 1 : 0.4
            }


            ColumnLayout {
                Layout.fillWidth: true
                spacing: -2

                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Wind")
                    font.pixelSize: Appearance.font.pixelSize.smallest - 1
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: 0.8
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    StyledText {
                        text: root.w.hasData ? root.w.wind : "--"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnSurface
                    }

                    StyledText {
                        text: root.w.hasData ? root.w.windDir : ""
                        font.pixelSize: Appearance.font.pixelSize.smallest - 1
                        color: root.macSubtext
                    }

                    Item { Layout.fillWidth: true }

                    StyledText {
                        visible: root.w.hasData
                        text: Translation.tr("Gusts %1").arg(root.w.gusts)
                        font.pixelSize: Appearance.font.pixelSize.smallest - 1
                        color: root.macSubtext
                        opacity: 0.9
                    }
                }
            }
        }
    }

    /** Small chevron used by the day navigator. */
    component DayStepButton: Rectangle {
        id: step
        property string symbol: "chevron_left"
        property bool active: true
        signal activated()

        implicitWidth: 20
        implicitHeight: 20
        radius: 6
        color: area.containsMouse && step.active ? root.tint(root.macSubtext, 0.14) : "transparent"
        opacity: step.active ? 1 : 0.25

        MaterialSymbol {
            anchors.centerIn: parent
            text: step.symbol
            iconSize: Appearance.font.pixelSize.smallest
            color: root.macSubtext
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: step.active ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (step.active) step.activated()
        }
    }

    /**
     * Shared 24-hour / 7-day strip. Columns carry the icons and numbers; the
     * Canvas behind them draws the temperature trend, and the bar under each
     * column is precipitation — thin, so it reads as a trend, not a block.
     */
    component ForecastChart: Item {
        id: graph
        property var points: []
        property string mode: "hourly"
        signal columnActivated(int index)
        implicitHeight: 136

        readonly property int count: Math.max(1, points.length)
        readonly property real maxPrecip: {
            let max = 0;
            for (let i = 0; i < points.length; i++)
                max = Math.max(max, Number(points[i].precip) || 0);
            return Math.max(0.4, max);
        }

        Canvas {
            id: trend
            anchors.fill: parent
            property var points: graph.points
            property string mode: graph.mode
            onPointsChanged: requestPaint()
            onModeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const pts = graph.points || [];
                if (pts.length < 2 || width <= 0 || height <= 0) return;

                const top = 56;
                const bottom = 96;
                const highs = [];
                const lows = [];
                for (let i = 0; i < pts.length; i++) {
                    if (graph.mode === "daily") {
                        highs.push(Number(pts[i].highValue) || 0);
                        lows.push(Number(pts[i].lowValue) || 0);
                    } else {
                        highs.push(Number(pts[i].tempValue) || 0);
                    }
                }
                let min = highs[0];
                let max = highs[0];
                const all = lows.length ? highs.concat(lows) : highs;
                for (let i = 0; i < all.length; i++) {
                    min = Math.min(min, all[i]);
                    max = Math.max(max, all[i]);
                }
                const span = Math.max(0.5, max - min);
                const xFor = i => width * (i + 0.5) / pts.length;
                const yFor = value => bottom - (value - min) / span * (bottom - top);

                function strokeLine(list, color, widthPx) {
                    ctx.beginPath();
                    for (let i = 0; i < list.length; i++) {
                        const x = xFor(i);
                        const y = yFor(list[i]);
                        if (i === 0) ctx.moveTo(x, y);
                        else ctx.lineTo(x, y);
                    }
                    ctx.lineWidth = widthPx;
                    ctx.lineJoin = "round";
                    ctx.lineCap = "round";
                    ctx.strokeStyle = color;
                    ctx.stroke();
                }

                strokeLine(highs, root.macPeach, 1.6);
                if (lows.length) strokeLine(lows, root.tint(root.macBlue, 0.55), 1.2);

                ctx.fillStyle = root.macPeach;
                for (let i = 0; i < highs.length; i++) {
                    ctx.beginPath();
                    ctx.arc(xFor(i), yFor(highs[i]), 1.8, 0, 2 * Math.PI);
                    ctx.fill();
                }
            }
        }

        Repeater {
            model: graph.points

            Item {
                required property var modelData
                required property int index

                x: index * width
                width: graph.width / graph.count
                height: graph.height

                // Hover and selection share one wash, so the column under the
                // pointer reads as the one a click would pick.
                Rectangle {
                    anchors.fill: parent
                    radius: Appearance.rounding.verysmall
                    color: root.tint(root.macBlue, modelData.highlight === true ? 0.1 : 0.07)
                    visible: modelData.highlight === true || columnArea.containsMouse
                }

                MouseArea {
                    id: columnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: graph.columnActivated(index)
                }

                StyledText {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.label
                    font.pixelSize: Appearance.font.pixelSize.smallest - 1
                    font.weight: modelData.highlight ? Font.Bold : Font.Normal
                    color: modelData.highlight ? root.macBlue : root.macSubtext
                }

                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 13
                    text: Icons.getWeatherIcon(modelData.code, modelData.isDay) || "cloud_off"
                    iconSize: 13
                    color: root.macSubtext
                }

                StyledText {
                    visible: graph.mode === "hourly"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 31
                    text: modelData.tempText || ""
                    font.pixelSize: Appearance.font.pixelSize.smallest + 1
                    font.weight: Font.DemiBold
                    color: root.macText
                }

                StyledText {
                    visible: graph.mode === "daily"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 29
                    text: modelData.highText || ""
                    font.pixelSize: Appearance.font.pixelSize.smallest + 1
                    font.weight: Font.Bold
                    color: root.macText
                }

                StyledText {
                    visible: graph.mode === "daily"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 42
                    text: modelData.lowText || ""
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: root.macSubtext
                }

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    width: 6
                    height: 28

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: graph.mode === "hourly" ? 3 : 4
                        height: modelData.precip <= 0
                            ? 0
                            : Math.max(2, parent.height * modelData.precip / graph.maxPrecip)
                        radius: 1.5
                        color: root.precipColor(modelData)
                    }
                }

                StyledText {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.bottomText || ""
                    font.pixelSize: Appearance.font.pixelSize.smallest - 2
                    color: root.macSubtext
                }
            }
        }
    }

    /** A symbol that spins while the weather service is fetching. */
    component Spinner: MaterialSymbol {
        id: spinner
        property bool busy: false

        fill: 0
        rotation: 0
        RotationAnimation on rotation {
            running: spinner.busy
            loops: Animation.Infinite
            duration: 900
            from: 0
            to: 360
        }
    }

    /** "Updated 11:05" normally, spinner + "Updating…" during a fetch. */
    component RefreshStatus: RowLayout {
        id: refreshStatus
        property color idleColor: root.macSubtext

        spacing: 4
        Layout.alignment: Qt.AlignVCenter

        Spinner {
            visible: Weather.forecastLoading
            busy: Weather.forecastLoading
            text: "progress_activity"
            iconSize: Appearance.font.pixelSize.smallest - 1
            color: root.macBlue
        }

        StyledText {
            text: root.statusText()
            font.pixelSize: Appearance.font.pixelSize.smallest - 1
            color: Weather.forecastLoading ? root.macBlue : refreshStatus.idleColor
            opacity: Weather.forecastLoading ? 1 : 0.7
        }
    }

    function durationText(seconds) {
        const total = Math.max(0, Math.round(seconds / 60));
        const hours = Math.floor(total / 60);
        const minutes = total % 60;
        return hours > 0 ? `${hours}h ${minutes}m` : `${minutes}m`;
    }

    /**
     * Moon altitude in radians for a UTC epoch, using the compact series
     * SunCalc uses for its moon times. Good to a few arcminutes; enough to
     * place a rise/set marker on a 24-hour strip.
     */
    function moonAltitude(epochSeconds, latitude, longitude) {
        const rad = Math.PI / 180;
        const days = epochSeconds / 86400 - 10957.5;
        const L = rad * (218.316 + 13.176396 * days);
        const M = rad * (134.963 + 13.064993 * days);
        const F = rad * (93.272 + 13.229350 * days);
        const lon = L + rad * 6.289 * Math.sin(M);
        const lat = rad * 5.128 * Math.sin(F);
        const obl = rad * 23.4397;
        const ra = Math.atan2(Math.sin(lon) * Math.cos(obl) - Math.tan(lat) * Math.sin(obl), Math.cos(lon));
        const dec = Math.asin(Math.sin(lat) * Math.cos(obl) + Math.cos(lat) * Math.sin(obl) * Math.sin(lon));
        const phi = latitude * rad;
        const H = rad * (280.16 + 360.9856235 * days) + longitude * rad - ra;
        return Math.asin(Math.sin(phi) * Math.sin(dec) + Math.cos(phi) * Math.cos(dec) * Math.cos(H));
    }

    /** First moonrise and moonset inside one local day, in minutes. */
    function findMoonRiseSet(localDayStart, utcOffset, latitude, longitude) {
        const h0 = 0.133 * Math.PI / 180;
        const altitudeAt = minute => root.moonAltitude(localDayStart + minute * 60 - utcOffset, latitude, longitude) - h0;
        let rise = -1;
        let set = -1;
        let previous = altitudeAt(0);
        for (let minute = 10; minute <= 1440; minute += 10) {
            const altitude = altitudeAt(minute);
            if (previous < 0 && altitude >= 0 && rise < 0)
                rise = minute - 10 + (0 - previous) / (altitude - previous) * 10;
            else if (previous >= 0 && altitude < 0 && set < 0)
                set = minute - 10 + (0 - previous) / (altitude - previous) * 10;
            previous = altitude;
        }
        return { rise: rise, set: set };
    }

    function minutesText(minutes) {
        if (!(minutes >= 0)) return "--";
        let total = Math.round(minutes) % 1440;
        if (total < 0) total += 1440;
        const hours = Math.floor(total / 60);
        const mins = total % 60;
        return String(hours).padStart(2, "0") + ":" + String(mins).padStart(2, "0");
    }

    function moonPhaseName(phase) {
        if (phase < 0.02 || phase >= 0.98) return Translation.tr("New moon");
        if (phase < 0.23) return Translation.tr("Waxing crescent");
        if (phase < 0.27) return Translation.tr("First quarter");
        if (phase < 0.48) return Translation.tr("Waxing gibbous");
        if (phase < 0.52) return Translation.tr("Full moon");
        if (phase < 0.73) return Translation.tr("Waning gibbous");
        if (phase < 0.77) return Translation.tr("Last quarter");
        return Translation.tr("Waning crescent");
    }

    function handleKey(event) {
        if (event.key === Qt.Key_R) {
            Weather.getData();
            return true;
        }
        if (event.key === Qt.Key_Left) {
            root.stepDay(-1);
            return true;
        }
        if (event.key === Qt.Key_Right) {
            root.stepDay(1);
            return true;
        }
        return false;
    }

    function statusText() {
        if (Weather.forecastLoading) return Translation.tr("Updating…");
        return root.w.lastRefresh ? Translation.tr("Updated %1").arg(root.w.lastRefresh) : "";
    }

    function dateObject(dateStr) {
        if (!dateStr) return null;
        const p = String(dateStr).split("-");
        if (p.length !== 3) return null;
        return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]), 12, 0, 0, 0);
    }

    function weekdayShort(dateStr) {
        const date = root.dateObject(dateStr);
        return date ? Qt.formatDate(date, "ddd") : "";
    }

    function dayOffset(dateStr) {
        const i = root.allDays.findIndex(d => d.date === dateStr);
        return i >= 0 ? i - Weather.todayIndex : 0;
    }

    function dayLabel(dateStr) {
        const off = root.dayOffset(dateStr);
        if (off === 0) return Translation.tr("Today");
        if (off === 1) return Translation.tr("Tomorrow");
        if (off === -1) return Translation.tr("Yesterday");
        return root.weekdayShort(dateStr);
    }

    function prettyDate(dateStr) {
        const date = root.dateObject(dateStr);
        return date ? Qt.formatDate(date, "ddd, MMM d") : "";
    }

    /** Focus the whole page on one forecast column's day. */
    function selectDate(dateStr) {
        if (!dateStr) return;
        if (root.allDays.some(d => d.date === dateStr)) root.selectedDate = dateStr;
    }

    function stepDay(delta) {
        if (root.selectedIndex < 0) return;
        const next = root.selectedIndex + delta;
        if (next < 0 || next >= root.allDays.length) return;
        root.selectedDate = root.allDays[next].date;
    }

    function clockMinutes(text) {
        const m = String(text || "").match(/^(\d{1,2}):(\d{2})$/);
        return m ? Number(m[1]) * 60 + Number(m[2]) : -1;
    }

    function amountText(mm) {
        const value = Number(mm) || 0;
        return Weather.useUSCS
            ? (value * 0.0393701).toFixed(2) + " in"
            : value.toFixed(1) + " mm";
    }

    function hourLabel(item, index) {
        if (String(item.iso).slice(0, 13) === root.nowHourKey) return Translation.tr("Now");
        return String(item.hour).padStart(2, "0");
    }

    function tempShort(day) {
        return Weather.useUSCS ? day.maxF + "°" : day.maxC + "°";
    }

    function lowShort(day) {
        return Weather.useUSCS ? day.minF + "°" : day.minC + "°";
    }

    function uvColor(uv) {
        const value = Number(uv);
        if (value >= 8) return root.macRed;
        if (value >= 6) return root.macPeach;
        if (value >= 3) return root.macYellow;
        return root.macSubtext;
    }

    /** AccuWeather-style intensity classes, in Macchiato rain colours. */
    function precipColor(item) {
        if (item.precip <= 0) return root.macSubtext;
        if (item.code >= 95) return root.macRed;
        if (item.precip >= 4) return root.macMauve;
        if (item.precip >= 0.5) return root.macBlue;
        return root.macSky;
    }

    function precipLabel(item) {
        if (item.precip > 0) {
            return Weather.useUSCS
                ? (item.precip * 0.0393701).toFixed(2)
                : item.precip.toFixed(1);
        }
        if (item.precipProb >= 20) return item.precipProb + "%";
        return "";
    }

    readonly property var hourlyPoints: root.hours.map((item, index) => ({
        label: root.hourLabel(item, index),
        date: item.date,
        code: item.code,
        isDay: item.isDay,
        tempValue: item.tempValue,
        tempText: (Weather.useUSCS ? item.tempF : item.tempC) + "°",
        precip: item.precip,
        precipProb: item.precipProb,
        bottomText: root.precipLabel(item),
        highlight: String(item.iso).slice(0, 13) === root.nowHourKey
    }))

    readonly property var dailyPoints: root.days.map((item, index) => ({
        label: root.dayLabel(item.date),
        date: item.date,
        code: item.code,
        isDay: true,
        highValue: item.maxValue,
        lowValue: item.minValue,
        highText: root.tempShort(item),
        lowText: root.lowShort(item),
        precip: item.precipSum,
        precipProb: item.precipProb,
        bottomText: item.precipProb + "%  ·  UV " + Number(item.uvMax).toFixed(1),
        highlight: index === 0
    }))

    readonly property string activeDateText: {
        if (!root.activeDate) return "";
        const date = root.dateObject(root.activeDate);
        return root.dayLabel(root.activeDate) + (date ? " · " + Qt.formatDate(date, "MMM d") : "");
    }

    readonly property string daysRangeText: {
        if (root.days.length === 0) return "";
        const first = root.dateObject(root.days[0].date);
        const last = root.dateObject(root.days[root.days.length - 1].date);
        if (!first || !last) return "";
        if (root.days.length === 1) return Qt.formatDate(first, "MMM d");
        return Qt.formatDate(first, "MMM d") + " – " + Qt.formatDate(last, "MMM d");
    }

    /** Severe conditions Open-Meteo's codes can actually tell us about. */
    readonly property var notices: {
        const list = [];
        const day = root.selectedDay;
        if (!day) return list;
        const code = Number(day.code);
        const thunder = code >= 95 || root.hours.some(h => Number(h.code) >= 95);
        if (thunder)
            list.push(Translation.tr("Thunderstorms"));
        else if (code === 66 || code === 67)
            list.push(Translation.tr("Freezing rain"));
        else if (code === 65 || code === 82)
            list.push(Translation.tr("Heavy rain"));
        else if (code === 75 || code === 86)
            list.push(Translation.tr("Heavy snow"));
        if (Number(day.precipSum) >= 25 && list.indexOf(Translation.tr("Heavy rain")) < 0)
            list.push(Translation.tr("Heavy precipitation"));
        if (Number(day.windMax) >= 50) list.push(Translation.tr("Strong wind"));
        if (Number(day.maxValue) >= 35) list.push(Translation.tr("Extreme heat"));
        if (Number(day.minValue) <= -10) list.push(Translation.tr("Extreme cold"));
        if (Number(day.uvMax) >= 8) list.push(Translation.tr("Very high UV"));
        return list;
    }

    readonly property string noticeSummary: {
        if (root.notices.length === 0) return Translation.tr("No active weather notices");
        const parts = root.notices.slice(0, 2);
        if (root.notices.length > 2) parts.push("+" + (root.notices.length - 2));
        return parts.join("  ·  ");
    }

    readonly property string selectedPrecipText: {
        if (!root.selectedDay) return "";
        const chance = Math.round(Number(root.selectedDay.precipProb) || 0);
        const sum = Number(root.selectedDay.precipSum) || 0;
        if (sum > 0.01) return chance + "%  ·  " + root.amountText(sum);
        if (chance >= 5) return chance + "%";
        return Translation.tr("Dry");
    }

    Keys.onPressed: event => {
        if (root.handleKey(event)) event.accepted = true;
    }
    focusPolicy: Qt.StrongFocus

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: content
            width: parent.width
            spacing: 8

            // Missing configuration is a state worth showing: with GPS off and
            // no city there is nothing to draw, and an empty page looks broken.
            Rectangle {
                visible: !root.w.hasData
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: Appearance.rounding.small
                color: root.tint(root.macMauve, 0.22)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 6
                    spacing: 8

                    Spinner {
                        text: Weather.forecastLoading ? "progress_activity" : "info"
                        busy: Weather.forecastLoading
                        iconSize: Appearance.font.pixelSize.small
                        color: root.macMauve
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Weather.lastError || Translation.tr("Set a city in Settings → Services → Weather, or enable GPS.")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: root.macText
                        elide: Text.ElideRight
                    }

                    RippleButton {
                        implicitWidth: 26
                        implicitHeight: 26
                        buttonRadius: Appearance.rounding.full
                        onClicked: Weather.getData()

                        contentItem: Spinner {
                            anchors.centerIn: parent
                            busy: Weather.forecastLoading
                            text: Weather.forecastLoading ? "progress_activity" : "refresh"
                            iconSize: Appearance.font.pixelSize.smallest
                            color: Weather.forecastLoading ? root.macMauve : root.macText
                        }
                    }
                }
            }

            // Current conditions — the one place on the page with a full
            // gradient, so the headline colour carries down into the page.
            Rectangle {
                id: heroCard
                Layout.fillWidth: true
                Layout.preferredHeight: 106
                radius: Appearance.rounding.large

                color: Appearance.colors.colPrimaryContainer

                // A second, accent-coloured wash: the M3 containers alone are
                // nearly the same value, so the hero read as flat navy.
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: root.tint(root.macBlue, 0.18) }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 16

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            StyledText {
                                text: root.w.cityLabel || Translation.tr("Current location")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.weight: Font.Bold
                                color: Appearance.colors.colOnPrimaryContainer
                                elide: Text.ElideRight
                            }

                            StyledText {
                                text: root.w.wDesc || "--"
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colOnPrimaryContainer
                                opacity: 0.8
                                elide: Text.ElideRight
                            }
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            spacing: 14

                            StyledText {
                                text: root.w.temp || "--"
                                font.pixelSize: 42
                                font.weight: Font.Light
                                color: Appearance.colors.colOnPrimaryContainer
                            }

                            ColumnLayout {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 5

                                Rectangle {
                                    implicitHeight: 20
                                    implicitWidth: feelsChip.implicitWidth + 14
                                    radius: height / 2
                                    color: root.tint(Appearance.colors.colOnPrimaryContainer, 0.12)

                                    RowLayout {
                                        id: feelsChip
                                        anchors.centerIn: parent
                                        spacing: 3

                                        MaterialSymbol {
                                            iconSize: Appearance.font.pixelSize.smallest
                                            text: "thermostat"
                                            color: Appearance.colors.colOnPrimaryContainer
                                        }

                                        StyledText {
                                            text: Translation.tr("Feels %1").arg(root.w.tempFeelsLikeShort || "--")
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colOnPrimaryContainer
                                        }
                                    }
                                }

                                RowLayout {
                                    spacing: 10

                                    StyledText {
                                        text: root.w.hasData ? `↑${root.w.highShort}` : ""
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        font.weight: Font.Bold
                                        color: Appearance.colors.colOnPrimaryContainer
                                    }

                                    StyledText {
                                        text: root.w.hasData ? `↓${root.w.lowShort}` : ""
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        font.weight: Font.Bold
                                        color: Appearance.colors.colOnPrimaryContainer
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 8

                        MaterialShape {
                            shapeString: "Circle"
                            implicitSize: 52
                            color: root.tint(root.macBlue, 0.14)

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: Icons.getWeatherIcon(root.w.wmo, root.w.isDay) || "cloud"
                                iconSize: 28
                                fill: 0
                                color: root.macBlue
                            }
                        }

                        ColumnLayout {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4

                            Rectangle {
                                implicitHeight: 20
                                implicitWidth: rainChip.implicitWidth + 14
                                                                    radius: height / 2
                                    color: root.tint(Appearance.colors.colOnPrimaryContainer, 0.12)

                                RowLayout {
                                    id: rainChip
                                    anchors.centerIn: parent
                                    spacing: 3

                                    MaterialSymbol {
                                        iconSize: Appearance.font.pixelSize.smallest
                                        text: "water_drop"
                                        color: Appearance.colors.colOnPrimaryContainer
                                    }

                                    StyledText {
                                        text: root.w.rainChance || "--"
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnPrimaryContainer
                                    }
                                }
                            }

                            Rectangle {
                                implicitHeight: 20
                                implicitWidth: windChip.implicitWidth + 14
                                radius: height / 2
                                color: root.tint(Appearance.colors.colOnPrimaryContainer, 0.12)

                                RowLayout {
                                    id: windChip
                                    anchors.centerIn: parent
                                    spacing: 3

                                    WindArrow {
                                        iconSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colOnPrimaryContainer
                                        degrees: root.w.windDeg
                                        opacity: root.w.hasData ? 1 : 0.3
                                    }

                                    StyledText {
                                        text: root.w.hasData ? `${root.w.wind} ${root.w.windDir}` : "--"
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colOnPrimaryContainer
                                    }
                                }
                            }
                        }
                    }
                }

                // A fetch keeps the old numbers on screen, so the hero carries
                // a thin travelling line instead of blanking out.
                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    height: 2
                    clip: true
                    visible: Weather.forecastLoading

                    Rectangle {
                        id: heroSweep
                        width: heroCard.width * 0.22
                        height: parent.height
                        radius: 1
                        color: root.macBlue

                        SequentialAnimation on x {
                            running: Weather.forecastLoading
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: -heroSweep.width
                                to: heroCard.width
                                duration: 1100
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                }
            }

            // Readings, each with a Macchiato accent so the numbers are
            // distinguishable at a glance.
            GridLayout {
                Layout.fillWidth: true
                columns: 5
                rowSpacing: 6
                columnSpacing: 6
                uniformCellWidths: true

                ReadingTile {
                    label: Translation.tr("Feels like")
                    symbol: "thermostat"
                    value: root.w.hasData ? root.w.tempFeelsLike : "--"
                    fraction: root.w.hasData ? (root.w.tempFeelsLikeValue + 20) / 60 : -1
                }
                ReadingTile {
                    label: Translation.tr("Rain chance")
                    symbol: "water_drop"
                    value: root.w.hasData ? root.w.rainChance : "--"
                    fraction: root.w.hasData ? root.w.rainChanceValue / 100 : -1
                }
                WindTile {}
                ReadingTile {
                    label: Translation.tr("Humidity")
                    symbol: "humidity_mid"
                    value: root.w.hasData ? root.w.humidity : "--"
                    fraction: root.w.hasData ? root.w.humidityValue / 100 : -1
                }
                ReadingTile {
                    label: Translation.tr("Dew point")
                    symbol: "water_drop"
                    value: root.w.hasData ? root.w.dewPoint : "--"
                    fraction: root.w.hasData ? (root.w.dewPointValue + 20) / 50 : -1
                }
                ReadingTile {
                    label: Translation.tr("Pressure")
                    symbol: "compress"
                    value: root.w.hasData ? root.w.press : "--"
                    fraction: root.w.hasData ? (root.w.pressValue - 980) / 60 : -1
                }
                ReadingTile {
                    label: Translation.tr("Visibility")
                    symbol: "visibility"
                    value: root.w.hasData ? root.w.visib : "--"
                    fraction: root.w.hasData ? root.w.visibValue / 16 : -1
                }
                ReadingTile {
                    label: Translation.tr("UV index")
                    symbol: "wb_sunny"
                    value: root.w.hasData ? Number(root.w.uv).toFixed(1) : "--"
                    fraction: root.w.hasData ? root.w.uv / 11 : -1
                    barColor: root.uvColor(root.w.uv)
                }
                ReadingTile {
                    label: Translation.tr("Precipitation")
                    symbol: "rainy"
                    value: root.w.hasData ? root.w.precip : "--"
                    fraction: root.w.hasData ? root.w.precipValue / 5 : -1
                }

            }

            // Reserved special-indications row. The notices are derived from
            // Open-Meteo's codes for the chosen day; the right side is always the
            // day's precipitation, so the row never jumps or disappears in dry
            // weather.
            Rectangle {
                visible: root.w.hasData
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: Appearance.rounding.small
                color: root.notices.length > 0
                    ? root.tint(root.macYellow, 0.13)
                    : root.tint(root.macSubtext, 0.06)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 11
                    anchors.rightMargin: 11
                    spacing: 7

                    MaterialSymbol {
                        iconSize: Appearance.font.pixelSize.smallest + 2
                        text: root.notices.length > 0 ? "warning" : "check_circle"
                        color: root.notices.length > 0 ? root.macYellow : root.macSubtext
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.noticeSummary
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: root.notices.length > 0 ? Font.DemiBold : Font.Normal
                        color: root.notices.length > 0 ? root.macYellow : root.macSubtext
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        spacing: 3

                        MaterialSymbol {
                            iconSize: Appearance.font.pixelSize.smallest
                            text: "water_drop"
                            color: root.macBlue
                            opacity: (Number(root.selectedDay?.precipProb || 0) >= 5
                                || Number(root.selectedDay?.precipSum || 0) > 0.01) ? 0.9 : 0.35
                        }

                        StyledText {
                            text: root.selectedPrecipText
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: root.macSubtext
                        }
                    }
                }
            }

            // Sun arc and moon phase: the two things a row of numbers cannot
            // show — where the sun is in its day, and what the moon is doing.
            Rectangle {
                id: skyCard
                Layout.fillWidth: true
                implicitHeight: 96
                radius: Appearance.rounding.normal
                color: Appearance.colors.colSurfaceContainerHigh

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 14

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: 7
                                color: root.tint(root.macSubtext, 0.12)

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: "wb_twilight"
                                    iconSize: 14
                                    color: root.macSubtext
                                }
                            }

                            StyledText {
                                text: Translation.tr("Sun")
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.Bold
                                color: Appearance.colors.colOnSurface
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: root.selectedDay ? Translation.tr("%1 daylight").arg(root.sunDaylightText) : ""
                                font.pixelSize: Appearance.font.pixelSize.smallest - 1
                                color: root.macSubtext
                                elide: Text.ElideRight
                            }

                            StyledText {
                                text: root.sunStatusLabel
                                font.pixelSize: Appearance.font.pixelSize.smallest - 1
                                font.weight: Font.DemiBold
                                color: root.sunIsUp ? root.macYellow : root.macSubtext
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            SunArc {
                                id: sunArc
                                anchors.fill: parent
                                sunriseMinutes: root.sunriseMinutes
                                sunsetMinutes: root.sunsetMinutes
                                nowMinutes: root.nowMinutes
                                // The moon's curve shares the sun's horizon, so
                                // its rise and set land on the printed times.
                                moonriseMinutes: Math.round(root.moonriseMinutes)
                                moonsetMinutes: Math.round(root.moonsetMinutes)
                                sunColor: root.macYellow
                                moonColor: root.macLavender
                                horizonColor: root.tint(root.macSubtext, 0.35)
                                groundColor: root.tint(root.macSubtext, 0.07)
                                fillAlpha: 0.16
                                markerRadius: 3
                            }

                            StyledText {
                                visible: root.sunriseMinutes >= 0
                                x: Math.min(parent.width - width,
                                    Math.max(0, parent.width * root.sunriseMinutes / 1440 - width / 2))
                                anchors.bottom: parent.bottom
                                text: "↑ " + (root.sunriseClock || "--")
                                font.pixelSize: Appearance.font.pixelSize.smallest - 2
                                color: root.macSubtext
                            }

                            StyledText {
                                visible: root.sunsetMinutes >= 0
                                x: Math.min(parent.width - width,
                                    Math.max(0, parent.width * root.sunsetMinutes / 1440 - width / 2))
                                anchors.bottom: parent.bottom
                                text: "↓ " + (root.sunsetClock || "--")
                                font.pixelSize: Appearance.font.pixelSize.smallest - 2
                                color: root.macSubtext
                            }

                            Row {
                                visible: root.moonriseMinutes >= 0
                                x: Math.min(parent.width - width,
                                    Math.max(0, parent.width * root.moonriseMinutes / 1440 - width / 2))
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 10
                                spacing: 2

                                MaterialSymbol {
                                    text: "dark_mode"
                                    iconSize: Appearance.font.pixelSize.smallest - 2
                                    color: root.macSubtext
                                }

                                StyledText {
                                    text: "↑ " + root.minutesText(root.moonriseMinutes)
                                    font.pixelSize: Appearance.font.pixelSize.smallest - 2
                                    color: root.macSubtext
                                }
                            }

                            Row {
                                visible: root.moonsetMinutes >= 0
                                x: Math.min(parent.width - width,
                                    Math.max(0, parent.width * root.moonsetMinutes / 1440 - width / 2))
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 10
                                spacing: 2

                                MaterialSymbol {
                                    text: "dark_mode"
                                    iconSize: Appearance.font.pixelSize.smallest - 2
                                    color: root.macSubtext
                                }

                                StyledText {
                                    text: "↓ " + root.minutesText(root.moonsetMinutes)
                                    font.pixelSize: Appearance.font.pixelSize.smallest - 2
                                    color: root.macSubtext
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        implicitWidth: 1
                        color: root.tint(root.macSubtext, 0.16)
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: root.moonColumnWidth
                        Layout.minimumWidth: root.moonColumnWidth
                        Layout.maximumWidth: root.moonColumnWidth
                        spacing: 9

                        Canvas {
                            id: moonCanvas
                            width: 42
                            height: 42

                            property real phase: root.moonPhase

                            onPhaseChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.reset();
                                const cx = width / 2;
                                const cy = height / 2;
                                const R = Math.min(width, height) / 2 - 1;

                                ctx.beginPath();
                                ctx.arc(cx, cy, R, 0, Math.PI * 2);
                                ctx.fillStyle = root.tint(root.macSubtext, 0.14);
                                ctx.fill();
                                ctx.strokeStyle = root.tint(root.macSubtext, 0.25);
                                ctx.lineWidth = 1;
                                ctx.stroke();

                                // The lit limb is on the right while waxing and on
                                // the left while waning, so draw the waxing shape
                                // and mirror it for the second half.
                                ctx.save();
                                if (moonCanvas.phase > 0.5) {
                                    ctx.translate(cx * 2, 0);
                                    ctx.scale(-1, 1);
                                }
                                const phase = moonCanvas.phase > 0.5 ? 1 - moonCanvas.phase : moonCanvas.phase;
                                const phi = 2 * Math.PI * phase;
                                const cosPhi = Math.cos(phi);
                                const terminator = Math.max(0.01, Math.abs(R * cosPhi));

                                ctx.beginPath();
                                ctx.arc(cx, cy, R, -Math.PI / 2, Math.PI / 2, false);
                                ctx.save();
                                ctx.translate(cx, cy);
                                ctx.scale(terminator / R, 1);
                                if (cosPhi >= 0) {
                                    // Crescent: the terminator ellipse eats the
                                    // right half of the lit disc.
                                    ctx.arc(0, 0, R, Math.PI / 2, -Math.PI / 2, true);
                                } else {
                                    // Gibbous: the same ellipse adds the left.
                                    ctx.arc(0, 0, R, Math.PI / 2, Math.PI * 1.5, false);
                                }
                                ctx.restore();
                                ctx.closePath();
                                ctx.fillStyle = root.macText;
                                ctx.fill();
                                ctx.restore();
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: root.moonPhaseName(root.moonPhase)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: root.macSubtext
                                elide: Text.ElideRight
                            }

                            StyledText {
                                text: Translation.tr("%1 lit").arg(root.moonIlluminationText)
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnSurface
                            }
                        }
                    }
                }
            }

            // Hourly forecast: a temperature line and thin precipitation bars,
            // the same visual language as the daily strip below.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: hourlyBody.implicitHeight + 26
                radius: Appearance.rounding.normal
                color: Appearance.colors.colSurfaceContainerHigh

                ColumnLayout {
                    id: hourlyBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 13
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            implicitWidth: 22
                            implicitHeight: 22
                            radius: 7
                            color: root.tint(root.macSubtext, 0.12)

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "rainy"
                                iconSize: 14
                                color: root.macSubtext
                            }
                        }

                        StyledText {
                            text: root.isToday
                                ? Translation.tr("Next 24 hours")
                                : Translation.tr("24 hours")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnSurface
                        }

                        RowLayout {
                            spacing: 4

                            DayStepButton {
                                symbol: "chevron_left"
                                active: root.canPrev
                                onActivated: root.stepDay(-1)
                            }

                            StyledText {
                                text: root.activeDateText
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: Font.DemiBold
                                color: root.macText
                            }

                            DayStepButton {
                                symbol: "chevron_right"
                                active: root.canNext
                                onActivated: root.stepDay(1)
                            }
                        }

                        StyledText {
                            text: root.precipUnit
                            font.pixelSize: Appearance.font.pixelSize.smallest - 1
                            color: root.macSubtext
                            opacity: 0.8
                        }

                        Item { Layout.fillWidth: true }

                        RowLayout {
                            spacing: 4

                            Rectangle { implicitWidth: 6; implicitHeight: 6; radius: 3; color: root.macSky }
                            StyledText {
                                text: Translation.tr("Light")
                                font.pixelSize: Appearance.font.pixelSize.smallest - 1
                                color: root.macSubtext
                            }

                            Item { implicitWidth: 4 }

                            Rectangle { implicitWidth: 6; implicitHeight: 6; radius: 3; color: root.macBlue }
                            StyledText {
                                text: Translation.tr("Moderate")
                                font.pixelSize: Appearance.font.pixelSize.smallest - 1
                                color: root.macSubtext
                            }

                            Item { implicitWidth: 4 }

                            Rectangle { implicitWidth: 6; implicitHeight: 6; radius: 3; color: root.macMauve }
                            StyledText {
                                text: Translation.tr("Heavy")
                                font.pixelSize: Appearance.font.pixelSize.smallest - 1
                                color: root.macSubtext
                            }
                        }

                        RefreshStatus {
                            idleColor: Appearance.colors.colOnSurfaceVariant
                        }
                    }

                    ForecastChart {
                        Layout.fillWidth: true
                        points: root.hourlyPoints
                        mode: "hourly"
                        onColumnActivated: index => {
                            const point = root.hourlyPoints[index];
                            if (point) root.selectDate(point.date);
                        }
                    }
                }
            }

            // Seven days, with the same temperature line and thin rain bars as
            // the hourly strip. The range, chance of rain and UV stay in each
            // column instead of a separate table.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: dailyBody.implicitHeight + 26
                radius: Appearance.rounding.normal
                color: Appearance.colors.colSurfaceContainerHigh

                ColumnLayout {
                    id: dailyBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 13
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            implicitWidth: 22
                            implicitHeight: 22
                            radius: 7
                            color: root.tint(root.macSubtext, 0.12)

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "calendar_month"
                                iconSize: 14
                                color: root.macSubtext
                            }
                        }

                        StyledText {
                            text: Translation.tr("7-day forecast")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnSurface
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.daysRangeText
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: root.macSubtext
                            elide: Text.ElideRight
                        }
                    }

                    ForecastChart {
                        Layout.fillWidth: true
                        points: root.dailyPoints
                        mode: "daily"
                        onColumnActivated: index => {
                            const day = root.days[index];
                            if (day) root.selectDate(day.date);
                        }
                    }
                }
            }

            // Attribution: Open-Meteo's data is CC BY 4.0.
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                spacing: 10

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: attributionText.implicitHeight

                    StyledText {
                        id: attributionText
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Weather data by Open-Meteo.com")
                        font.pixelSize: Appearance.font.pixelSize.smallest - 1
                        color: root.macSubtext
                        opacity: 0.8
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally("https://open-meteo.com/")
                    }
                }

                RefreshStatus {}

                StyledText {
                    text: Translation.tr("Enter · ←/→ day · R refresh")
                    font.pixelSize: Appearance.font.pixelSize.smallest - 1
                    color: root.macSubtext
                    opacity: 0.7
                }

                RippleButton {
                    implicitWidth: 26
                    implicitHeight: 26
                    buttonRadius: Appearance.rounding.full
                    onClicked: Weather.getData()

                    contentItem: Spinner {
                        anchors.centerIn: parent
                        busy: Weather.forecastLoading
                        text: Weather.forecastLoading ? "progress_activity" : "refresh"
                        iconSize: Appearance.font.pixelSize.smallest
                        color: Weather.forecastLoading ? root.macBlue : root.macSubtext
                    }
                }
            }
        }
    }
}
