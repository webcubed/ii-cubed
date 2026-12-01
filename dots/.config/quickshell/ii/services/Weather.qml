pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtPositioning

import qs.modules.common
// DateTime, Translation are siblings in qs.services and resolve via implicit
// directory import (this file lives in qs.services). Keep this anchor so a
// future move surfaces the dependency.

/**
 * Weather data from Open-Meteo (https://open-meteo.com).
 *
 * Open-Meteo combines the national high-resolution models (ICON-D2, HRRR,
 * AROME, …) through its best_match endpoint, needs no API key, and reports
 * conditions as WMO weather codes. That is both more accurate and more
 * expressive than the old wttr.in path: drizzle, freezing rain and snow grains
 * are separate codes instead of being folded into a coarse WWO bucket.
 *
 * Everything below is derived from one request, so the bar widget, the popup,
 * the cheat sheet and the background widget all agree with each other:
 *   - current conditions in both unit families
 *   - today's high/low and rain probability
 *   - 7 daily entries
 *   - 24 hourly entries starting at the location's current hour
 *
 * Times are reported on the location's clock (the payload is requested with
 * timezone=auto and carries utc_offset_seconds), not the machine's clock.
 */
Singleton {
    id: root

    // 10 minute
    readonly property int fetchInterval: Config.options.bar.weather.fetchInterval * 60 * 1000
    // GPS doesn't need to follow a debug-tier fetchInterval; floor at 30 min.
    readonly property int gpsUpdateInterval: Math.max(root.fetchInterval, 30 * 60 * 1000)
    readonly property string city: Config.options.bar.weather.city
    readonly property bool useUSCS: Config.options.bar.weather.useUSCS
    property bool gpsActive: Config.options.bar.weather.enableGPS

    // Re-render cached data without a network round-trip — both unit families
    // are derivable from the last raw response.
    onUseUSCSChanged: root._renderFromCache()
    // Debounce to avoid one fetch per keystroke when typing the city name in
    // Settings.
    onCityChanged: refetchDebounce.restart()

    onGpsActiveChanged: {
        if (gpsActive) {
            console.info("[WeatherService] Starting the GPS service.");
            positionSource.start();
        } else {
            positionSource.stop();
            root.location = { valid: false, lat: 0, lon: 0 };
            root.getData();
        }
    }

    Timer {
        id: refetchDebounce
        interval: 500
        repeat: false
        onTriggered: root.getData()
    }

    property var location: ({
        valid: false,
        lat: 0,
        lon: 0
    })

    /**
     * Preformatted values for the UI plus the canonical metric numbers beside
     * them. `tempValue`, `tempFeelsLikeValue`, `highValue`, `lowValue` are
     * always °C and `precipValue`/`windValue` always mm and km/h, so a widget
     * can draw a scale without re-parsing "21°C".
     */
    property var data: ({
        hasData: false,
        city: "",
        cityLabel: "",
        country: "",
        wmo: -1,
        wCode: "",
        wDesc: "",
        isDay: true,
        temp: "",
        tempShort: "",
        tempValue: 0,
        tempFeelsLike: "",
        tempFeelsLikeShort: "",
        tempFeelsLikeValue: 0,
        high: "",
        highShort: "",
        highValue: 0,
        low: "",
        lowShort: "",
        lowValue: 0,
        rainChance: "",
        rainChanceValue: 0,
        humidity: "",
        humidityValue: 0,
        wind: "",
        windValue: 0,
        windDir: "",
        windDeg: 0,
        gusts: "",
        gustsValue: 0,
        precip: "",
        precipValue: 0,
        uv: 0,
        visib: "",
        visibValue: 0,
        press: "",
        pressValue: 0,
        dewPoint: "",
        dewPointValue: 0,
        sunrise: "",
        sunset: "",
        sunriseIso: "",
        sunsetIso: "",
        latitude: 0,
        longitude: 0,
        lastRefresh: "",
        observedAt: "",
        timezone: "",
        utcOffsetSeconds: undefined
    })

    property bool forecastLoading: false
    property string lastError: ""
    /** [{date, code, maxC, minC, maxF, minF, maxValue, minValue,
     *    precipProb, precipSum, uvMax, windMax, gustMax, sunrise, sunset}] */
    property var forecastDaily: []
    /** Every day Open-Meteo returned: past_days back through forecast_days ahead. */
    property var forecastDailyAll: []
    /** [{iso, date, time, hour, tempC, tempF, tempValue, code, isDay,
     *    precipProb, precip}] — every hour Open-Meteo returned, not just 24. */
    property var forecastHourly: []
    property var forecastHourlyAll: []
    /** The date Open-Meteo treats as today, and its index in forecastDailyAll. */
    property string todayDate: ""
    property int todayIndex: 0
    // Compatibility alias: the AI integration and older widgets read
    // Weather.forecastData.
    readonly property var forecastData: root.forecastDaily

    // Last raw payload, kept for unit re-rendering without a refetch.
    property var _lastRaw: null

    // The fetch scripts print one of these markers on stdout when they fail, so
    // failure is something they state rather than something an empty stdout
    // implies. An empty stdout cannot mean "outage": a request that a newer one
    // cancels (the startup pair of a config-load fetch and the first GPS fix, a
    // manual refresh) is killed before it can print anything, and that empty
    // result lands after the newer request has already started.
    readonly property string failMarkerNetwork: "__weather_fail_network__"
    readonly property string failMarkerCity: "__weather_fail_city__"

    // Timestamp of the last failure notification, so one outage stays one
    // notification: a shell start alone issues several requests within seconds.
    property double _lastFailureNotification: 0

    // This service fetches right after login, when the network often is not up
    // yet, so a single failed request says nothing about the connection. Retry a
    // few times with a growing delay and only talk to the user once the whole
    // streak fails.
    readonly property int maxFetchRetries: 3
    property int _fetchRetries: 0

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: root.getData()
    }

    function _reportFetchFailure(message) {
        root.lastError = message;
        const now = Date.now();
        if (now - root._lastFailureNotification < 10 * 60 * 1000) return;
        root._lastFailureNotification = now;
        Quickshell.execDetached(["notify-send",
            Translation.tr("Weather Service"),
            message,
            "-a", "Shell"]);
    }

    // A transient failure retries in the background; only the last attempt of a
    // streak notifies, and _reportFetchFailure throttles one outage to one
    // message.
    function _handleFetchFailure(message) {
        root.forecastLoading = false;
        console.info(`[WeatherService] fetch failed (attempt ${root._fetchRetries + 1}): ${message}`);
        if (root._fetchRetries < root.maxFetchRetries) {
            root._fetchRetries += 1;
            retryTimer.interval = 4000 * root._fetchRetries;
            retryTimer.restart();
            return;
        }
        root._fetchRetries = 0;
        root._reportFetchFailure(message);
    }

    function _failureMessage(marker) {
        if (marker === root.failMarkerCity) {
            return Translation.tr("No city named %1 found. Set one in Settings → Services → Weather.").arg(root.city.trim());
        }
        return Translation.tr("Weather service unreachable. Check your connection.");
    }

    function getData() {
        // Cancel any in-flight request before starting a new one: changing the
        // city while the previous fetch was still running used to race and
        // overwrite the new data with the stale response.
        fetcher.running = false;
        root.forecastLoading = true;
        root._fetch();
    }

    readonly property string requestParams: "current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation," +
        "weather_code,pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m," +
        "uv_index,visibility,dew_point_2m" +
        "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset," +
        "uv_index_max,precipitation_sum,precipitation_probability_max," +
        "wind_speed_10m_max,wind_gusts_10m_max" +
        "&hourly=temperature_2m,apparent_temperature,precipitation," +
        "precipitation_probability,weather_code,is_day" +
        "&timezone=auto&past_days=92&forecast_days=16" +
        "&temperature_unit=celsius&wind_speed_unit=kmh&precipitation_unit=mm"

    function _fetch() {
        const useGps = root.gpsActive && root.location.valid;
        if (!useGps && root.city.trim().length === 0) {
            // Geocoding with an empty name returns nothing.
            root.forecastLoading = false;
            // With GPS on there is simply no fix yet, which is not an error and
            // not something to notify about; without GPS the user has nothing
            // configured and should hear it.
            if (!root.gpsActive) {
                root._reportFetchFailure(Translation.tr("Set a city in Settings → Services → Weather, or enable GPS."));
            }
            return;
        }

        if (useGps) {
            // Pass every value as a positional argument; bash quoting then makes
            // injection through the location impossible.
            const script =
                'set -o pipefail; ' +
                'LAT="$1"; LON="$2"; NET="$3"; PARAMS="$4"; ' +
                'FC=$(curl -fsS --max-time 15 "https://api.open-meteo.com/v1/forecast?latitude=${LAT}&longitude=${LON}&$PARAMS") || { printf %s "$NET"; exit 0; }; ' +
                'printf %s "$FC" | jq \'. + {geo: {name: "", country: ""}, fetchedAt: (now | floor)}\' || printf %s "$NET"';
            fetcher.command = ["bash", "-c", script, "om-gps",
                String(Number(root.location.lat)), String(Number(root.location.lon)),
                root.failMarkerNetwork, root.requestParams];
        } else {
            const script =
                'set -o pipefail; ' +
                'CITY="$1"; NET="$2"; NOTFOUND="$3"; PARAMS="$4"; ' +
                'GEO_RAW=$(curl -fsS --max-time 15 --get --data-urlencode "name=$CITY" --data "count=1&language=en&format=json" "https://geocoding-api.open-meteo.com/v1/search") || { printf %s "$NET"; exit 0; }; ' +
                'GEO=$(printf %s "$GEO_RAW" | jq -c \'if (.results // [] | length) == 0 then null else (.results[0] | {name: .name, country: (.country // ""), latitude: .latitude, longitude: .longitude}) end\') || { printf %s "$NET"; exit 0; }; ' +
                'if [ "$GEO" = "null" ]; then printf %s "$NOTFOUND"; exit 0; fi; ' +
                'LAT=$(printf %s "$GEO" | jq -r .latitude); ' +
                'LON=$(printf %s "$GEO" | jq -r .longitude); ' +
                'FC=$(curl -fsS --max-time 15 "https://api.open-meteo.com/v1/forecast?latitude=${LAT}&longitude=${LON}&$PARAMS") || { printf %s "$NET"; exit 0; }; ' +
                'printf %s "$FC" | jq --argjson geo "$GEO" \'. + {geo: $geo, fetchedAt: (now | floor)}\' || printf %s "$NET"';
            fetcher.command = ["bash", "-c", script, "om-city",
                root.city.trim(), root.failMarkerNetwork, root.failMarkerCity,
                root.requestParams];
        }
        fetcher.running = true;
    }

    // --- formatting helpers ------------------------------------------------

    function _round(value, fallback) {
        return (typeof value === "number" && isFinite(value)) ? value : (fallback ?? 0);
    }

    function _fmtTemp(celsius) {
        return root.useUSCS
            ? Math.round(celsius * 9 / 5 + 32) + "°F"
            : Math.round(celsius) + "°C";
    }

    function _shortTemp(preformatted) {
        return preformatted.replace(/°?[CF]$/, "") + "°";
    }

    function _fmtSpeed(kmh) {
        return root.useUSCS
            ? (kmh * 0.621371).toFixed(0) + " mph"
            : Math.round(kmh) + " km/h";
    }

    function _fmtDistance(metres) {
        return root.useUSCS
            ? (metres / 1609.34).toFixed(1) + " mi"
            : (metres / 1000).toFixed(1) + " km";
    }

    function _fmtPrecip(mm) {
        return root.useUSCS
            ? (mm * 0.0393701).toFixed(2) + " in"
            : mm.toFixed(1) + " mm";
    }

    function _fmtPressure(hPa) {
        return root.useUSCS
            ? (hPa * 0.02953).toFixed(2) + " inHg"
            : Math.round(hPa) + " hPa";
    }

    function _windDir(deg) {
        if (deg === undefined || deg === null) return "";
        const dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
        const idx = Math.round(((deg % 360 + 360) % 360) / 45) % 8;
        return dirs[idx];
    }

    function _renderFromCache() {
        if (root._lastRaw) root._refine(root._lastRaw);
    }

    // --- WMO weather codes -------------------------------------------------

    function getWmoDescription(wmo) {
        const code = parseInt(wmo);
        const descriptions = {
            0: Translation.tr("Clear sky"),
            1: Translation.tr("Mainly clear"),
            2: Translation.tr("Partly cloudy"),
            3: Translation.tr("Overcast"),
            45: Translation.tr("Fog"),
            48: Translation.tr("Depositing rime fog"),
            51: Translation.tr("Light drizzle"),
            53: Translation.tr("Moderate drizzle"),
            55: Translation.tr("Dense drizzle"),
            56: Translation.tr("Light freezing drizzle"),
            57: Translation.tr("Dense freezing drizzle"),
            61: Translation.tr("Slight rain"),
            63: Translation.tr("Moderate rain"),
            65: Translation.tr("Heavy rain"),
            66: Translation.tr("Light freezing rain"),
            67: Translation.tr("Heavy freezing rain"),
            71: Translation.tr("Slight snow"),
            73: Translation.tr("Moderate snow"),
            75: Translation.tr("Heavy snow"),
            77: Translation.tr("Snow grains"),
            80: Translation.tr("Slight rain showers"),
            81: Translation.tr("Moderate rain showers"),
            82: Translation.tr("Violent rain showers"),
            85: Translation.tr("Slight snow showers"),
            86: Translation.tr("Heavy snow showers"),
            95: Translation.tr("Thunderstorm"),
            96: Translation.tr("Thunderstorm with slight hail"),
            99: Translation.tr("Thunderstorm with heavy hail")
        };
        return descriptions[code] || Translation.tr("Unknown");
    }

    /**
     * Kept for callers that still pass a legacy wttr.in/WWO code (extensions,
     * older cards). Current UI passes WMO codes, which are 0-99 and therefore
     * cannot collide with the WWO range.
     */
    function getWeatherDescription(code) {
        const codeInt = parseInt(code);
        if (!isFinite(codeInt)) return Translation.tr("Unknown");
        if (codeInt <= 99) return root.getWmoDescription(codeInt);

        const descriptions = {
            113: Translation.tr("Clear"),
            116: Translation.tr("Partly Cloudy"),
            119: Translation.tr("Cloudy"),
            122: Translation.tr("Overcast"),
            143: Translation.tr("Mist"),
            176: Translation.tr("Patchy Rain"),
            200: Translation.tr("Thundery Outbreaks"),
            248: Translation.tr("Fog"),
            266: Translation.tr("Light Drizzle"),
            296: Translation.tr("Light Rain"),
            302: Translation.tr("Moderate Rain"),
            308: Translation.tr("Heavy Rain"),
            326: Translation.tr("Light Snow"),
            332: Translation.tr("Moderate Snow"),
            338: Translation.tr("Heavy Snow"),
            353: Translation.tr("Light Rain Shower"),
            389: Translation.tr("Heavy Rain with Thunder")
        };
        if (descriptions[codeInt]) return descriptions[codeInt];

        const keys = Object.keys(descriptions).map(Number).sort((a, b) => a - b);
        let bestMatch = keys[0];
        for (let i = 0; i < keys.length; i++) {
            if (codeInt >= keys[i]) bestMatch = keys[i];
            else break;
        }
        return descriptions[bestMatch.toString()] || Translation.tr("Unknown");
    }

    // --- response handling -------------------------------------------------

    function _refine(payload) {
        const cur = payload.current || {};
        const daily = payload.daily || {};
        const hourly = payload.hourly || {};
        const geo = payload.geo || {};

        // past_days puts the current day in the middle of the arrays, not at [0].
        const todayIso = String(cur.time || "").slice(0, 10);
        const dailyTimes = daily.time || [];
        let todayIdx = dailyTimes.findIndex(t => String(t) === todayIso);
        if (todayIdx < 0) todayIdx = Math.min(92, Math.max(0, dailyTimes.length - 1));

        const tempC = root._round(cur.temperature_2m, 0);
        const feelsC = root._round(cur.apparent_temperature, tempC);
        const highC = root._round(daily.temperature_2m_max ? daily.temperature_2m_max[todayIdx] : tempC, tempC);
        const lowC = root._round(daily.temperature_2m_min ? daily.temperature_2m_min[todayIdx] : tempC, tempC);
        const humidity = Math.round(root._round(cur.relative_humidity_2m, 0));
        const windKmh = root._round(cur.wind_speed_10m, 0);
        const gustKmh = root._round(cur.wind_gusts_10m, windKmh);
        const precipMm = root._round(cur.precipitation, 0);
        const rainChance = Math.round(root._round(daily.precipitation_probability_max ? daily.precipitation_probability_max[todayIdx] : 0, 0));
        const wmo = root._round(cur.weather_code, -1);

        const temp = root._fmtTemp(tempC);
        const feels = root._fmtTemp(feelsC);
        const high = root._fmtTemp(highC);
        const low = root._fmtTemp(lowC);

        const out = {};
        out.hasData = true;
        out.city = geo.name
            || (root.gpsActive ? Translation.tr("Current location") : (root.data.city || Translation.tr("Current location")));
        out.country = geo.country || "";
        out.cityLabel = out.country ? `${out.city}, ${out.country}` : out.city;
        out.wmo = wmo;
        // wCode mirrors wmo for cards and extensions that only know wCode.
        out.wCode = String(wmo);
        out.wDesc = root.getWmoDescription(wmo);
        out.isDay = cur.is_day === undefined ? true : Number(cur.is_day) === 1;
        out.temp = temp;
        out.tempShort = root._shortTemp(temp);
        out.tempValue = tempC;
        out.tempFeelsLike = feels;
        out.tempFeelsLikeShort = root._shortTemp(feels);
        out.tempFeelsLikeValue = feelsC;
        out.high = high;
        out.highShort = root._shortTemp(high);
        out.highValue = highC;
        out.low = low;
        out.lowShort = root._shortTemp(low);
        out.lowValue = lowC;
        out.rainChance = rainChance + "%";
        out.rainChanceValue = rainChance;
        // `cr` is the key the background widget has always read for rain.
        out.cr = out.rainChance;
        out.humidity = humidity + "%";
        out.humidityValue = humidity;
        out.wind = root._fmtSpeed(windKmh);
        out.windValue = windKmh;
        out.windDir = root._windDir(cur.wind_direction_10m);
        // Meteorological bearing: where the wind comes FROM (null-safe).
        out.windDeg = root._round(cur.wind_direction_10m, 0) || 0;
        out.gusts = root._fmtSpeed(gustKmh);
        out.gustsValue = gustKmh;
        out.precip = root._fmtPrecip(precipMm);
        out.precipValue = precipMm;
        out.uv = Math.round(root._round(cur.uv_index, 0) * 10) / 10;
        out.visib = root._fmtDistance(root._round(cur.visibility, 0));
        out.visibValue = root._round(cur.visibility, 0) / 1000;
        out.press = root._fmtPressure(root._round(cur.pressure_msl, 0));
        out.pressValue = root._round(cur.pressure_msl, 0);
        out.dewPoint = root._fmtTemp(root._round(cur.dew_point_2m, tempC));
        out.dewPointValue = root._round(cur.dew_point_2m, tempC);
        // Sunrise/sunset arrive on the location's clock as an ISO local time.
        out.sunrise = daily.sunrise && daily.sunrise[todayIdx] ? String(daily.sunrise[todayIdx]).slice(11, 16) : "";
        out.sunset = daily.sunset && daily.sunset[todayIdx] ? String(daily.sunset[todayIdx]).slice(11, 16) : "";
        // Raw local ISO times for the sun arc; the formatted strings above are
        // what the readouts show.
        out.sunriseIso = daily.sunrise && daily.sunrise[todayIdx] ? String(daily.sunrise[todayIdx]) : "";
        out.sunsetIso = daily.sunset && daily.sunset[todayIdx] ? String(daily.sunset[todayIdx]) : "";
        // The sun arc uses this to place "now" on the location's clock.
        out.utcOffsetSeconds = payload.utc_offset_seconds !== undefined ? Number(payload.utc_offset_seconds) : undefined;
        // The forecast echoes the coordinates it resolved (city or GPS); the
        // page uses them for the moon's altitude.
        out.latitude = Number(payload.latitude) || 0;
        out.longitude = Number(payload.longitude) || 0;
        out.timezone = payload.timezone || "";
        out.observedAt = cur.time || "";
        out.lastRefresh = DateTime.time;
        root.data = out;

        // Daily forecast: the whole Open-Meteo range. Both unit families are
        // derived locally so a unit switch does not need another request.
        const dailyOut = [];
        const dTimes = daily.time || [];
        for (let i = 0; i < dTimes.length; i++) {
            const cMax = root._round(daily.temperature_2m_max ? daily.temperature_2m_max[i] : 0, 0);
            const cMin = root._round(daily.temperature_2m_min ? daily.temperature_2m_min[i] : 0, 0);
            const maxF = Math.round(cMax * 9 / 5 + 32);
            const minF = Math.round(cMin * 9 / 5 + 32);
            const code = root._round(daily.weather_code ? daily.weather_code[i] : -1, -1);
            dailyOut.push({
                date: dTimes[i],
                code: code,
                maxC: Math.round(cMax).toString(),
                minC: Math.round(cMin).toString(),
                maxF: maxF.toString(),
                minF: minF.toString(),
                maxValue: cMax,
                minValue: cMin,
                precipProb: Math.round(root._round(daily.precipitation_probability_max ? daily.precipitation_probability_max[i] : 0, 0)),
                precipSum: root._round(daily.precipitation_sum ? daily.precipitation_sum[i] : 0, 0),
                uvMax: root._round(daily.uv_index_max ? daily.uv_index_max[i] : 0, 0),
                windMax: root._round(daily.wind_speed_10m_max ? daily.wind_speed_10m_max[i] : 0, 0),
                gustMax: root._round(daily.wind_gusts_10m_max ? daily.wind_gusts_10m_max[i] : 0, 0),
                sunrise: daily.sunrise && daily.sunrise[i] ? String(daily.sunrise[i]).slice(11, 16) : "",
                sunset: daily.sunset && daily.sunset[i] ? String(daily.sunset[i]).slice(11, 16) : ""
            });
        }
        root.forecastDailyAll = dailyOut;
        root.todayIndex = todayIdx;
        root.todayDate = dailyOut[todayIdx] ? dailyOut[todayIdx].date : todayIso;
        root.forecastDaily = dailyOut.slice(todayIdx, todayIdx + 7);

        // Hourly: the whole range for day navigation, plus the same 24-hour
        // slice (starting at the current hour) the bar and older cards read.
        // Compare the hour prefix instead of the full timestamp so the entry
        // for the hour in progress (16:00 vs the observation at 16:30) is
        // included.
        const hTimes = hourly.time || [];
        const hTemps = hourly.temperature_2m || [];
        const hCodes = hourly.weather_code || [];
        const hPrecip = hourly.precipitation || [];
        const hPrecipProb = hourly.precipitation_probability || [];
        const hIsDay = hourly.is_day || [];
        const currentHour = String(cur.time || "").slice(0, 13);
        let startIdx = hTimes.findIndex(t => String(t).slice(0, 13) >= currentHour);
        if (startIdx < 0) startIdx = 0;
        const hourlyAll = [];
        for (let j = 0; j < hTimes.length; j++) {
            const iso = String(hTimes[j]);
            const c = root._round(hTemps[j], 0);
            const hour = parseInt(iso.slice(11, 13));
            hourlyAll.push({
                iso: iso,
                date: iso.slice(0, 10),
                // Legacy "900"/"1500" slot format kept for older cards.
                time: (hour * 100).toString(),
                hour: hour,
                tempC: Math.round(c).toString(),
                tempF: Math.round(c * 9 / 5 + 32).toString(),
                tempValue: c,
                code: root._round(hCodes[j], -1),
                isDay: hIsDay[j] === undefined ? true : Number(hIsDay[j]) === 1,
                precipProb: Math.round(root._round(hPrecipProb[j], 0)),
                precip: root._round(hPrecip[j], 0)
            });
        }
        root.forecastHourlyAll = hourlyAll;
        root.forecastHourly = hourlyAll.slice(startIdx, startIdx + 24);

        root.lastError = "";
    }

    Component.onCompleted: {
        // Config loads asynchronously, so fetching here would use an empty city:
        // that is a request for the weather of no place in particular, and its
        // failure at login is what used to pop "weather service unreachable"
        // before the real config was even read.
        if (Config.ready) startupFetchTimer.start();
        if (!root.gpsActive) return;
        console.info("[WeatherService] Starting the GPS service.");
        positionSource.start();
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) startupFetchTimer.start();
        }
    }

    // Belt and braces for the case where the saved config happens to equal the
    // defaults: then no city change fires, and without this the service would
    // wait for a GPS fix, or the ten minute timer, to fetch anything.
    Timer {
        id: startupFetchTimer
        interval: 2000
        repeat: false
        onTriggered: {
            // A position fix or the config-change fetch already delivered.
            if (root.gpsActive && root.location.valid) return;
            if (root.data.lastRefresh.length > 0) return;
            root.getData();
        }
    }

    Process {
        id: fetcher
        command: ["bash", "-c", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) {
                    // Nothing on stdout: this request was cancelled by a newer one,
                    // which kills it before it can print anything. Not a failure.
                    return;
                }
                const status = text.trim();
                if (status === root.failMarkerNetwork || status === root.failMarkerCity) {
                    root._handleFetchFailure(root._failureMessage(status));
                    return;
                }
                try {
                    const parsed = JSON.parse(text);
                    root._fetchRetries = 0;
                    root._lastRaw = parsed;
                    root._refine(parsed);
                } catch (e) {
                    // A fetch cancelled by a newer one can leave a partial
                    // prefix on stdout; that is not a corrupt forecast. Only a
                    // complete-looking body earns a parse-error notification.
                    if (!status.startsWith("{") || !status.endsWith("}")) {
                        console.info("[WeatherService] ignoring a partial response from a superseded fetch");
                        return;
                    }
                    console.error(`[WeatherService] ${e.message}`);
                    root._reportFetchFailure(Translation.tr("Could not parse weather response."));
                }
                root.forecastLoading = false;
            }
        }
        stderr: StdioCollector {
            id: fetcherStderr
        }
    }

    PositionSource {
        id: positionSource
        updateInterval: root.gpsUpdateInterval

        onPositionChanged: {
            // update the location if the given location is valid
            // if it fails getting the location, use the last valid location
            if (position.latitudeValid && position.longitudeValid) {
                // Reassign the whole object so QML notifies binding consumers
                // (mutating var fields silently does not fire change signals).
                root.location = {
                    valid: true,
                    lat: position.coordinate.latitude,
                    lon: position.coordinate.longitude
                };
                root.getData();
                // if can't get initialized with valid location deactivate the GPS
            } else {
                root.gpsActive = root.location.valid;
                console.error("[WeatherService] Failed to get the GPS location.");
            }
        }

        onValidityChanged: {
            if (!positionSource.valid) {
                positionSource.stop();
                root.location = { valid: false, lat: 0, lon: 0 };
                root.gpsActive = false;
                Quickshell.execDetached(["notify-send", Translation.tr("Weather Service"), Translation.tr("Cannot find a GPS service. Using the fallback method instead."), "-a", "Shell"]);
                console.error("[WeatherService] Could not aquire a valid backend plugin.");
            }
        }
    }

    Timer {
        // Refresh on the configured interval even with GPS on: a fix may never
        // arrive, and the city fallback needs to stay fresh either way.
        running: true
        repeat: true
        interval: root.fetchInterval
        onTriggered: root.getData()
    }
}
