import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "../cards"

import QtQuick
import QtQuick.Layouts
import qs.modules.ii.bar

StyledPopup {
    id: root
    popupRadius: Appearance.rounding.large
    // The footer carries a refresh button and the attribution link, so the
    // popup must stay open while the pointer is inside it.
    stickyHover: true

    required property bool compact
    property int cardMargins: 14

    readonly property var w: Weather.data
    readonly property var hourlyData: Weather.forecastHourly
    readonly property var dailyData: Weather.forecastDaily
    readonly property bool forecastLoading: Weather.forecastLoading

    function updatedText() {
        return root.w.lastRefresh ? Translation.tr("Updated %1").arg(root.w.lastRefresh) : ""
    }

    contentItem: ColumnLayout {
        id: contentLayout
        anchors.centerIn: parent
        spacing: 8

        // Current conditions
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 118
            radius: Appearance.rounding.normal

            gradient: Gradient {
                GradientStop { position: 0.0; color: Appearance.colors.colPrimaryContainer }
                GradientStop { position: 1.0; color: Appearance.colors.colSurfaceContainerLow }
            }

            Item {
                anchors.fill: parent
                anchors.margins: 14

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    spacing: -1

                    StyledText {
                        text: root.w.cityLabel || Translation.tr("Current location")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                        elide: Text.ElideRight
                    }

                    StyledText {
                        text: root.w.wDesc || "--"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer0
                        opacity: 0.65
                        elide: Text.ElideRight
                    }
                }

                MaterialSymbol {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    fill: 0
                    text: Icons.getWeatherIcon(root.w.wmo, root.w.isDay) || "cloud"
                    iconSize: 38
                    color: Appearance.colors.colPrimary
                }

                RowLayout {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    spacing: 10

                    StyledText {
                        text: root.w.temp || "--"
                        font.pixelSize: 42
                        font.weight: Font.Light
                        color: Appearance.colors.colOnLayer0
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: -2

                        StyledText {
                            text: Translation.tr("Feels %1").arg(root.w.tempFeelsLikeShort || "--")
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colOnLayer0
                            opacity: 0.75
                        }

                        StyledText {
                            text: root.w.hasData ? `↑${root.w.highShort} ↓${root.w.lowShort}` : ""
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colOnLayer0
                            opacity: 0.75
                        }
                    }
                }

                RowLayout {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    spacing: 3

                    MaterialSymbol {
                        iconSize: Appearance.font.pixelSize.smallest
                        text: "water_drop"
                        color: Appearance.colors.colPrimary
                    }

                    StyledText {
                        text: root.w.rainChance || "--"
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colPrimary
                    }
                }
            }
        }

        HourlyForecast {
            visible: !root.compact
            hours: root.hourlyData.slice(0, 8)
            hourlyChartHeight: 124
            showDivider: false
            spacing: 6

            icon: "schedule"
            title: Translation.tr("Next hours")
            headerExtraText: root.updatedText()

            shapeString: "Clover4Leaf"
            shapeColor: Appearance.colors.colSecondaryContainer
            symbolColor: Appearance.colors.colOnSecondaryContainer

            Layout.minimumWidth: 360
            margins: root.cardMargins
        }

        InDayForecast {
            visible: !root.compact
            Layout.minimumWidth: 360
            margins: root.cardMargins
            spacing: 6
            maxDays: 5
            rowHeight: 24
            shapeString: "Cookie6Sided"
            shapeColor: Appearance.colors.colSecondaryContainer
            symbolColor: Appearance.colors.colOnSecondaryContainer
            showDivider: false
            title: Translation.tr("7-day forecast")
            icon: "calendar_month"
        }

        MetricsGrid {
            visible: !root.compact
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 6
            columnSpacing: 6
            uniformCellWidths: true
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            spacing: 6

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: attribution.implicitHeight

                StyledText {
                    id: attribution
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: Translation.tr("Weather data by Open-Meteo.com")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: 0.8
                    elide: Text.ElideRight
                    width: parent.width
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally("https://open-meteo.com/")
                }
            }

            StyledText {
                text: root.updatedText()
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colOnSurfaceVariant
                opacity: 0.7
            }

            RippleButton {
                implicitWidth: 26
                implicitHeight: 26
                buttonRadius: Appearance.rounding.full
                onClicked: Weather.getData()

                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "refresh"
                    iconSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
        }
    }
}
