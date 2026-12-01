import QtQuick
import QtQuick.Layouts

import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Glance-sized readings for the popup. The technical values (gusts, dew point,
 * pressure, visibility) live on the cheat sheet weather page, where there is
 * room for them without pushing the popup past a laptop screen.
 */
GridLayout {

    MetricCard {
        title: Translation.tr("Wind")
        symbol: "air"
        value: Weather.data.hasData
            ? `${Weather.data.wind} ${Weather.data.windDir}`
            : "--"
        accentColor: Appearance.colors.colTertiaryContainer
        symbolColor: Appearance.colors.colOnTertiaryContainer
    }
    MetricCard {
        title: Translation.tr("Rain chance")
        symbol: "water_drop"
        value: Weather.data.hasData ? Weather.data.rainChance : "--"
        accentColor: Appearance.colors.colPrimaryContainer
        symbolColor: Appearance.colors.colOnPrimaryContainer
    }
    MetricCard {
        title: Translation.tr("Humidity")
        symbol: "humidity_mid"
        value: Weather.data.hasData ? Weather.data.humidity : "--"
        accentColor: Appearance.colors.colSecondaryContainer
        symbolColor: Appearance.colors.colOnSecondaryContainer
    }
    MetricCard {
        title: Translation.tr("UV index")
        symbol: "wb_sunny"
        value: Weather.data.hasData ? Number(Weather.data.uv).toFixed(1) : "--"
        accentColor: Appearance.colors.colTertiaryContainer
        symbolColor: Appearance.colors.colOnTertiaryContainer
    }
}
