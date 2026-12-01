import QtQuick
import QtQuick.Layouts

import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Seven days as rows instead of seven cards.
 *
 * A row fits the day, the condition icon, the rain probability and the
 * temperature range, so the week answers "which day do I need a coat/jacket?"
 * without the popup growing to card height per day. Every row shares one
 * week-wide temperature scale, which makes the bars comparable across days.
 */
SectionCard {
    id: inDayForecastCard
    property int maxDays: 7
    property var days: Weather.forecastData.slice(0, maxDays)
    property int rowHeight: 26

    readonly property real weekMin: {
        if (days.length === 0) return 0;
        return Math.min.apply(null, days.map(d => d.minValue));
    }
    readonly property real weekMax: {
        if (days.length === 0) return 1;
        return Math.max.apply(null, days.map(d => d.maxValue));
    }
    readonly property real weekSpan: Math.max(weekMax - weekMin, 1)

    function dayName(dateStr, index) {
        if (index === 0) return Translation.tr("Today");
        if (index === 1) return Translation.tr("Tomorrow");
        // Noon avoids the UTC midnight shift that changes the weekday west of
        // Greenwich.
        const date = new Date(dateStr + "T12:00:00");
        const days = [Translation.tr("Sun"), Translation.tr("Mon"), Translation.tr("Tue"), Translation.tr("Wed"), Translation.tr("Thu"), Translation.tr("Fri"), Translation.tr("Sat")];
        return days[date.getDay()];
    }

    function tempShort(day) {
        return Weather.useUSCS ? day.maxF + "°" : day.maxC + "°";
    }

    function lowShort(day) {
        return Weather.useUSCS ? day.minF + "°" : day.minC + "°";
    }

    function rangeStart(day) {
        return (day.minValue - inDayForecastCard.weekMin) / inDayForecastCard.weekSpan;
    }

    function rangeWidth(day) {
        return (day.maxValue - day.minValue) / inDayForecastCard.weekSpan;
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Repeater {
            model: inDayForecastCard.days

            RowLayout {
                required property var modelData
                required property int index

                Layout.fillWidth: true
                Layout.preferredHeight: inDayForecastCard.rowHeight
                spacing: 6

                StyledText {
                    Layout.preferredWidth: 70
                    text: inDayForecastCard.dayName(modelData.date, index)
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: index === 0 ? Font.Bold : Font.Normal
                    color: index === 0 ? Appearance.colors.colPrimary : Appearance.colors.colOnSurface
                    elide: Text.ElideRight
                }

                MaterialSymbol {
                    iconSize: Appearance.font.pixelSize.normal
                    text: Icons.getWeatherIcon(modelData.code, true) || "cloud_off"
                    color: Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    text: Weather.getWmoDescription(modelData.code)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnSurfaceVariant
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.preferredWidth: 44
                    spacing: 2

                    MaterialSymbol {
                        iconSize: Appearance.font.pixelSize.smallest
                        text: "water_drop"
                        color: Appearance.colors.colPrimary
                        opacity: modelData.precipProb >= 5 ? 0.9 : 0.25
                    }

                    StyledText {
                        text: modelData.precipProb + "%"
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colPrimary
                        opacity: modelData.precipProb >= 5 ? 1 : 0.4
                    }
                }

                StyledText {
                    Layout.preferredWidth: 30
                    horizontalAlignment: Text.AlignRight
                    text: inDayForecastCard.lowShort(modelData)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnSurfaceVariant
                }

                Item {
                    Layout.preferredWidth: 54
                    Layout.preferredHeight: 4

                    Rectangle {
                        anchors.fill: parent
                        radius: 2
                        // Same crust-dark inset as the cheat sheet: the pale
                        // surface track competed with the coloured span.
                        color: Appearance.colors.colLayer0Base
                    }

                    Rectangle {
                        height: parent.height
                        radius: 2
                        color: Appearance.colors.colPrimary
                        x: parent.width * inDayForecastCard.rangeStart(modelData)
                        width: Math.max(3, parent.width * inDayForecastCard.rangeWidth(modelData))
                    }
                }

                StyledText {
                    Layout.preferredWidth: 30
                    horizontalAlignment: Text.AlignRight
                    text: inDayForecastCard.tempShort(modelData)
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnSurface
                }
            }
        }
    }

    LoadingPlaceholder {
        Layout.preferredHeight: 100
        visible: Weather.forecastLoading || inDayForecastCard.days.length === 0
        loading: Weather.forecastLoading
        loadingText: Translation.tr("Loading forecast...")
        emptyText: Translation.tr("No forecast data")
    }
}
