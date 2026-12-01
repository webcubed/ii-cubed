import QtQuick
import QtQuick.Layouts

import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Next hours as a compact chart: one column per hour, each with the condition
 * icon, temperature and rain probability. The columns share a temperature
 * scale, so the shape of the day is readable at a glance, while the rain
 * percentage is spelled out instead of being hidden behind a colour.
 */
SectionCard {
    id: hourlyForecastCard
    property int hourlyChartHeight: 142
    property var hours: Weather.forecastHourly.slice(0, 8)

    readonly property var tempRange: {
        if (hours.length === 0) return { min: 0, max: 1 };
        const temps = hours.map(h => h.tempValue);
        const min = Math.min.apply(null, temps);
        const max = Math.max.apply(null, temps);
        const padding = Math.max(2, (max - min) * 0.2);
        return { min: min - padding, max: max + padding };
    }
    readonly property real span: Math.max(tempRange.max - tempRange.min, 1)

    function hourLabel(item, index) {
        if (index === 0) return Translation.tr("Now");
        return String(item.hour).padStart(2, "0") + ":00";
    }

    Item {
        id: chartArea
        Layout.fillWidth: true
        Layout.preferredHeight: hourlyForecastCard.hourlyChartHeight
        visible: !Weather.forecastLoading && hourlyForecastCard.hours.length > 0

        RowLayout {
            anchors.fill: parent
            spacing: 5

            Repeater {
                model: hourlyForecastCard.hours

                Item {
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    property bool isCurrentHour: index === 0
                    property real normalized: (modelData.tempValue - hourlyForecastCard.tempRange.min) / hourlyForecastCard.span
                    property real availableBarSpace: parent.height - hourLabel.height - 2
                    property real barHeight: Math.max(28, availableBarSpace * (0.45 + normalized * 0.55))

                    StyledText {
                        id: hourLabel
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: hourlyForecastCard.hourLabel(modelData, index)
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: isCurrentHour ? Font.Bold : Font.Normal
                        color: isCurrentHour ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
                    }

                    Rectangle {
                        anchors.bottom: hourLabel.top
                        anchors.bottomMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width
                        height: barHeight
                        radius: Appearance.rounding.small
                        color: isCurrentHour ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer

                        Behavior on height {
                            animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
                        }

                        ColumnLayout {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.topMargin: 5
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            spacing: 0

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: Icons.getWeatherIcon(modelData.code, modelData.isDay) || "cloud_off"
                                iconSize: Appearance.font.pixelSize.large
                                color: isCurrentHour ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: (Weather.useUSCS ? modelData.tempF : modelData.tempC) + "°"
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.Bold
                                color: isCurrentHour ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                            }

                            Item { Layout.fillHeight: true }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 1
                                visible: modelData.precipProb >= 5

                                MaterialSymbol {
                                    iconSize: Appearance.font.pixelSize.smallest - 2
                                    text: "water_drop"
                                    color: isCurrentHour ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                                    opacity: 0.8
                                }

                                StyledText {
                                    text: modelData.precipProb + "%"
                                    font.pixelSize: Appearance.font.pixelSize.smallest - 1
                                    color: isCurrentHour ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                                    opacity: 0.8
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    LoadingPlaceholder {
        Layout.preferredHeight: hourlyForecastCard.hourlyChartHeight
        visible: Weather.forecastLoading || hourlyForecastCard.hours.length === 0
        loading: Weather.forecastLoading
        loadingText: Translation.tr("Loading forecast...")
        emptyText: Translation.tr("No forecast data")
    }
}
