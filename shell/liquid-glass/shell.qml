pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "components"

ShellRoot {
    id: root

    // Укажите путь к вашим обоям (например Quickshell.env("HOME") + "/Pictures/wall.jpg"),
    // чтобы бар напрямую преломлял обои без плагинов композитора.
    // Если оставить "" — бар работает поверх системного блюра Hyprland/Niri.
    property string wallpaperPath: ""
    property bool darkGlass: true
    property bool demoOpen: false

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // Верхний плавающий Liquid Glass бар для каждого монитора
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: barWindow
            required property ShellScreen modelData
            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }
            margins.top: 10
            implicitHeight: 48
            exclusiveZone: 58
            color: "transparent"
            WlrLayershell.namespace: "quickshell"

            // Клики мимо стеклянной пилюли проходят сквозь окно к приложениям
            mask: Region { item: barGlass }

            // Невидимая подложка обоев (если указан wallpaperPath) для рефракции в баре
            Image {
                id: barWallpaperSource
                visible: false
                width: barWindow.screen.width
                height: barWindow.screen.height
                x: 0
                y: -barWindow.margins.top
                fillMode: Image.PreserveAspectCrop
                source: root.wallpaperPath !== "" ? ("file://" + root.wallpaperPath) : ""
            }

            LiquidGlass {
                id: barGlass
                anchors.centerIn: parent
                width: Math.min(parent.width - 32, barRow.implicitWidth + 32)
                height: 44
                radius: 22

                backdropItem: barWallpaperSource.status === Image.Ready ? barWallpaperSource : null
                tintColor: root.darkGlass
                    ? Qt.rgba(0.07, 0.09, 0.14, 0.34)
                    : Qt.rgba(1.0, 1.0, 1.0, 0.18)

                Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                RowLayout {
                    id: barRow
                    anchors.centerIn: parent
                    spacing: 14

                    // Индикатор / активное окно
                    RowLayout {
                        spacing: 8
                        Rectangle {
                            implicitWidth: 8
                            implicitHeight: 8
                            radius: 4
                            color: "#5eead4"
                        }
                        Text {
                            text: ToplevelManager.activeToplevel?.title ?? "Рабочий стол"
                            color: "#f8fafc"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            Layout.maximumWidth: 260
                        }
                    }

                    Rectangle { implicitWidth: 1; implicitHeight: 16; color: Qt.rgba(1, 1, 1, 0.18) }

                    // Кнопка переключения светлого/тёмного стекла
                    MouseArea {
                        id: themeBtn
                        implicitWidth: themeLbl.implicitWidth + 18
                        implicitHeight: 28
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.darkGlass = !root.darkGlass

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: themeBtn.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                        Text {
                            id: themeLbl
                            anchors.centerIn: parent
                            text: root.darkGlass ? "Тёмное стекло" : "Светлое стекло"
                            color: "#ffffff"
                            font.pixelSize: 12
                        }
                    }

                    // Кнопка открытия интерактивного стенда
                    MouseArea {
                        id: demoBtn
                        implicitWidth: demoLbl.implicitWidth + 18
                        implicitHeight: 28
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.demoOpen = !root.demoOpen

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: root.demoOpen
                                ? Qt.rgba(0.37, 0.92, 0.83, 0.25)
                                : (demoBtn.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                            border.width: root.demoOpen ? 1 : 0
                            border.color: Qt.rgba(0.37, 0.92, 0.83, 0.6)
                        }
                        Text {
                            id: demoLbl
                            anchors.centerIn: parent
                            text: "Линза-тест"
                            color: "#ffffff"
                            font.pixelSize: 12
                        }
                    }

                    Rectangle { implicitWidth: 1; implicitHeight: 16; color: Qt.rgba(1, 1, 1, 0.18) }

                    // Часы
                    Text {
                        text: Qt.formatDateTime(clock.date, "HH:mm  •  dd MMM")
                        color: "#f8fafc"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }

    Loader {
        active: root.demoOpen
        sourceComponent: FloatingWindow {
            title: "Liquid Glass"
            visible: true
            implicitWidth: 900
            implicitHeight: 540
            onClosed: root.demoOpen = false
            LensDemo {
                anchors.fill: parent
                onDismissed: root.demoOpen = false
            }
        }
    }
}
