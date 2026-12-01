pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.services
import Quickshell
import QtQuick
import QtQuick.Layouts
import "../cards"

/**
 * Function-first weather bar item.
 *
 * The icon still says what the weather is, but the text carries the three
 * numbers that decide what to wear or carry: the current temperature, today's
 * high/low, and the chance of rain. High/low and the rain/feels detail share a
 * supporting column beside the temperature, so the item reads as one bar
 * segment instead of a tiny card with a ragged second line. Wind and the
 * condition text live one hover away in the popup instead of widening the bar.
 */
MouseArea {
    id: root
    property bool vertical: false
    property bool hovered: false

    readonly property var w: Weather.data
    readonly property bool showRain: (w.rainChanceValue ?? 0) >= 5
    readonly property bool showFeels: Math.abs((w.tempFeelsLikeValue ?? 0) - (w.tempValue ?? 0)) >= 3

    implicitWidth: content.implicitWidth + 20
    implicitHeight: vertical ? content.implicitHeight + 8 : Appearance.sizes.barHeight

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: !Config.options.bar.tooltips.clickToShow

    onPressed: {
        if (mouse.button === Qt.RightButton) {
            Weather.getData();
            Quickshell.execDetached(["notify-send",
                Translation.tr("Weather"),
                Translation.tr("Refreshing (manually triggered)")
                , "-a", "Shell"
            ])
            // Bubble RMB up so the bar's context menu still opens.
            mouse.accepted = false
        }
    }

    Loader {
        id: content
        anchors.centerIn: parent
        sourceComponent: root.vertical ? verticalContent : horizontalContent
    }

    Component {
        id: horizontalContent
        RowLayout {
            spacing: 7

            MaterialSymbol {
                fill: 0
                text: Icons.getWeatherIcon(root.w.wmo, root.w.isDay) || "cloud_off"
                iconSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnLayer1
                Layout.alignment: Qt.AlignVCenter
            }

            StyledText {
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
                text: root.w.tempShort || "--°"
                Layout.alignment: Qt.AlignVCenter
            }

            // The supporting numbers are one group: high/low above, rain or
            // feels-like below. Before, the rain line sat under the temperature
            // while the high/low floated to its right, so the item read as an L.
            ColumnLayout {
                spacing: 0
                Layout.alignment: Qt.AlignVCenter

                RowLayout {
                    spacing: 4
                    visible: root.w.hasData

                    StyledText {
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer1
                        opacity: 0.6
                        text: `↑${root.w.highShort}`
                    }

                    StyledText {
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer1
                        opacity: 0.6
                        text: `↓${root.w.lowShort}`
                    }
                }

                RowLayout {
                    spacing: 3
                    visible: root.showRain || root.showFeels

                    MaterialSymbol {
                        iconSize: Appearance.font.pixelSize.smallest
                        text: root.showRain ? "water_drop" : "thermostat"
                        color: root.showRain ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                        opacity: root.showRain ? 0.9 : 0.7
                    }

                    StyledText {
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: root.showRain ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                        opacity: root.showRain ? 0.9 : 0.65
                        text: root.showRain
                            ? root.w.rainChance
                            : Translation.tr("Feels %1").arg(root.w.tempFeelsLikeShort)
                    }
                }
            }
        }
    }

    Component {
        id: verticalContent
        ColumnLayout {
            spacing: -1

            MaterialSymbol {
                fill: 0
                text: Icons.getWeatherIcon(root.w.wmo, root.w.isDay) || "cloud_off"
                iconSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnLayer1
                Layout.alignment: Qt.AlignHCenter
            }

            StyledText {
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
                text: root.w.tempShort || "--°"
                Layout.alignment: Qt.AlignHCenter
            }

            StyledText {
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colOnLayer1
                opacity: 0.6
                text: root.w.hasData ? `${root.w.highShort}/${root.w.lowShort}` : ""
                Layout.alignment: Qt.AlignHCenter
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 1
                visible: root.showRain

                MaterialSymbol {
                    iconSize: Appearance.font.pixelSize.smallest - 2
                    text: "water_drop"
                    color: Appearance.colors.colPrimary
                }

                StyledText {
                    font.pixelSize: Appearance.font.pixelSize.smallest - 1
                    color: Appearance.colors.colPrimary
                    text: root.w.rainChance
                }
            }
        }
    }

    WeatherPopup {
        compact: Config.options.bar.tooltips.compactPopups
        hoverTarget: root
    }
}
