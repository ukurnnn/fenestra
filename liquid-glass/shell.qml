import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "components"

ShellRoot {
    id: root

    // Укажите путь к вашим обоям (например "/home/user/Pictures/wall.jpg"),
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

                backdropItem: root.wallpaperPath !== "" ? barWallpaperSource : null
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
                            width: 8
                            height: 8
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

                    Rectangle { width: 1; height: 16; color: Qt.rgba(1, 1, 1, 0.18) }

                    // Кнопка переключения светлого/тёмного стекла
                    MouseArea {
                        id: themeBtn
                        implicitWidth: themeLbl.implicitWidth + 18
                        implicitHeight: 28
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

                    Rectangle { width: 1; height: 16; color: Qt.rgba(1, 1, 1, 0.18) }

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

    // Выдвижное окно с перетаскиваемой линзой над ярким фоном для проверки рефракции
    PanelWindow {
        visible: root.demoOpen
        anchors.top: true
        margins.top: 66
        implicitWidth: 520
        implicitHeight: 320
        color: "transparent"
        WlrLayershell.namespace: "quickshell"

        LiquidGlass {
            anchors.fill: parent
            radius: 26
            tintColor: Qt.rgba(0.05, 0.07, 0.12, 0.45)

            // Яркий процедурный фон внутри стенда, который будет преломлять линза
            Item {
                id: demoCanvas
                anchors.fill: parent
                anchors.margins: 12
                clip: true

                Rectangle {
                    anchors.fill: parent
                    radius: 18
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#0f172a" }
                        GradientStop { position: 0.5; color: "#1e1b4b" }
                        GradientStop { position: 1.0; color: "#064e3b" }
                    }
                }

                // Геометрия и текст на фоне, чтобы было отчётливо видно преломление
                Rectangle {
                    x: 45; y: 36; width: 120; height: 120; radius: 60
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#f43f5e" }
                        GradientStop { position: 1.0; color: "#f59e0b" }
                    }
                }
                Rectangle {
                    x: 270; y: 110; width: 170; height: 140; radius: 28
                    rotation: 18
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#38bdf8" }
                        GradientStop { position: 1.0; color: "#818cf8" }
                    }
                }
                Grid {
                    anchors.centerIn: parent
                    columns: 6
                    spacing: 28
                    Repeater {
                        model: 18
                        Text {
                            text: "GLASS"
                            color: Qt.rgba(1, 1, 1, 0.32)
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }
                    }
                }

                // Перетаскиваемая капля Liquid Glass
                LiquidGlass {
                    id: lensCard
                    x: 135
                    y: 75
                    width: 230
                    height: 145
                    radius: 34

                    backdropItem: demoCanvas
                    tintColor: root.darkGlass
                        ? Qt.rgba(0.08, 0.10, 0.16, 0.20)
                        : Qt.rgba(1.0, 1.0, 1.0, 0.16)
                    edgeThickness: 24.0
                    refractionStrength: 28.0
                    chromaticAberration: 0.32
                    blurRadius: 7.0

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Liquid Glass"
                            color: "#ffffff"
                            font.pixelSize: 18
                            font.weight: Font.Bold
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Перетащи меня"
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font.pixelSize: 12
                        }
                    }

                    DragHandler {
                        target: lensCard
                        xAxis.minimum: 0
                        xAxis.maximum: demoCanvas.width - lensCard.width
                        yAxis.minimum: 0
                        yAxis.maximum: demoCanvas.height - lensCard.height
                    }
                }
            }
        }
    }
}
