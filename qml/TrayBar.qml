pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// Plasma-style system tray strip docked under the expanded island:
// - Visible built-in system controls (Audio, Bluetooth, Wi-Fi, Power)
// - Live StatusNotifier application icons (left/middle/right-click + scroll)
// - Plasma expander arrow (^ / v) to open the hidden-items & status drawer
// - Right-click empty bar area to configure tray entries
Item {
    id: root

    required property var statuses
    property int currentSection: -1
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    signal sectionClicked(int section)
    signal configureRequested
    signal hoverChanged(bool hovered)

    readonly property var allBuiltins: [
        { key: "builtin:audio", label: qsTr("Audio"), icon: "audio-volume-high-symbolic", idx: 0 },
        { key: "builtin:bluetooth", label: qsTr("Bluetooth"), icon: "network-bluetooth-activated-symbolic", idx: 1 },
        { key: "builtin:network", label: qsTr("Wi-Fi"), icon: "network-wireless-symbolic", idx: 2 },
        { key: "builtin:power", label: qsTr("Power"), icon: "battery-good-symbolic", idx: 3 }
    ]

    readonly property var visibleBuiltins: {
        // Bind to settings signals so visibility updates live
        const _vis = root.statuses ? root.statuses.builtinVisibilities : null;
        const _all = root.statuses ? root.statuses.showAllEntries : false;
        void(_vis);
        void(_all);
        if (!root.statuses) {
            return allBuiltins;
        }
        return allBuiltins.filter(item => root.statuses.isBuiltinVisibleInBar(item.key));
    }

    // Cap inline app icons so the strip stays comfortably inside the island window width
    readonly property var inlineAppItems: {
        if (!root.statuses || !root.statuses.visibleItems) {
            return [];
        }
        const compactLimit = visibleBuiltins.length >= 4 ? 6 : 8;
        return root.statuses.visibleItems.slice(0, compactLimit);
    }

    readonly property bool compactBuiltins: inlineAppItems.length > 0

    implicitWidth: bar.width
    implicitHeight: 38

    // Geometry of a category button relative to this strip.
    function buttonGeometry(index) {
        if (index === 4) {
            const gx = bar.x + row.x + expanderBtn.x;
            const gy = bar.y + row.y + expanderBtn.y;
            return {
                x: gx, y: gy,
                width: expanderBtn.width, height: expanderBtn.height,
                cx: gx + expanderBtn.width / 2,
                top: gy, bottom: gy + expanderBtn.height
            };
        }
        for (let i = 0; i < builtinRepeater.count; ++i) {
            const item = builtinRepeater.itemAt(i);
            if (item && item.modelData.idx === index) {
                const gx = bar.x + row.x + item.x;
                const gy = bar.y + row.y + item.y;
                return {
                    x: gx, y: gy,
                    width: item.width, height: item.height,
                    cx: gx + item.width / 2,
                    top: gy, bottom: gy + item.height
                };
            }
        }
        return {
            x: bar.x, y: bar.y,
            width: bar.width, height: bar.height,
            cx: bar.x + bar.width / 2,
            top: bar.y, bottom: bar.y + bar.height
        };
    }

    HoverHandler {
        onHoveredChanged: root.hoverChanged(hovered)
    }

    Rectangle {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: row.width + 12
        height: 30
        radius: 15
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.92)
        border.width: 1
        border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

        // Right-clicking empty tray bar space opens Plasma-style Entries settings
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: root.configureRequested()
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 2

            // Built-in system tray applets (Audio, Bluetooth, Wi-Fi, Power)
            Repeater {
                id: builtinRepeater
                model: root.visibleBuiltins

                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool active: root.currentSection === modelData.idx

                    width: root.compactBuiltins ? 26 : (chipRow.width + 14)
                    height: 24
                    radius: 12
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
                           : (chipMouse.containsMouse
                              ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)
                              : "transparent")

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 5

                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            source: chip.modelData.icon
                            color: chip.active
                                   ? root.accentColor
                                   : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        }

                        Text {
                            visible: !root.compactBuiltins
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.label
                            color: chip.active
                                   ? root.accentColor
                                   : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                            font.pixelSize: 10
                            font.bold: chip.active
                        }
                    }

                    QQC2.ToolTip.visible: chipMouse.containsMouse && root.compactBuiltins
                    QQC2.ToolTip.delay: 350
                    QQC2.ToolTip.text: chip.modelData.label

                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                root.configureRequested();
                            } else {
                                root.sectionClicked(chip.modelData.idx);
                            }
                        }
                    }
                }
            }

            // Subtle divider between built-in system items and app StatusNotifier icons
            Rectangle {
                visible: root.visibleBuiltins.length > 0 && root.inlineAppItems.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 14
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
            }

            // Live StatusNotifier application icons
            Repeater {
                id: appRepeater
                model: root.inlineAppItems

                delegate: Rectangle {
                    id: appChip
                    required property var modelData
                    readonly property bool needsAttention: modelData.status === "NeedsAttention"

                    width: 24
                    height: 24
                    radius: 12
                    scale: appMouse.pressed ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    color: appMouse.containsMouse
                           ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                           : (needsAttention
                              ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18)
                              : "transparent")

                    Image {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        visible: appChip.modelData.iconData !== ""
                        source: appChip.modelData.iconData
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        visible: appChip.modelData.iconData === ""
                        source: appChip.modelData.icon
                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.85)
                    }

                    // NeedsAttention indicator dot
                    Rectangle {
                        visible: appChip.needsAttention
                        width: 5
                        height: 5
                        radius: 2.5
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 2
                        anchors.topMargin: 2
                        color: root.accentColor
                    }

                    QQC2.ToolTip.visible: appMouse.containsMouse
                    QQC2.ToolTip.delay: 350
                    QQC2.ToolTip.text: {
                        const t = appChip.modelData.tooltipTitle || appChip.modelData.title;
                        const b = appChip.modelData.tooltipBody || "";
                        return b.length > 0 ? (t + "\n" + b) : t;
                    }

                    MouseArea {
                        id: appMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        cursorShape: busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                        onClicked: mouse => {
                            busyCursor.pulse(700);
                            if (mouse.button === Qt.RightButton) {
                                root.statuses.openContextMenu(appChip.modelData.service,
                                                              appChip.modelData.path);
                            } else if (mouse.button === Qt.MiddleButton) {
                                root.statuses.secondaryActivateItem(appChip.modelData.service,
                                                                    appChip.modelData.path);
                            } else {
                                root.statuses.activateItem(appChip.modelData.service,
                                                           appChip.modelData.path);
                            }
                        }
                        onWheel: wheel => {
                            if (wheel.angleDelta.y !== 0) {
                                root.statuses.scrollItem(appChip.modelData.service,
                                                         appChip.modelData.path,
                                                         wheel.angleDelta.y, "vertical");
                            } else if (wheel.angleDelta.x !== 0) {
                                root.statuses.scrollItem(appChip.modelData.service,
                                                         appChip.modelData.path,
                                                         wheel.angleDelta.x, "horizontal");
                            }
                        }
                    }
                }
            }

            // Divider before Plasma expander arrow
            Rectangle {
                visible: root.visibleBuiltins.length > 0 || root.inlineAppItems.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 14
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
            }

            // Plasma hidden-items expander arrow (opens Status & System Tray drawer)
            Rectangle {
                id: expanderBtn
                readonly property bool active: root.currentSection === 4

                width: 24
                height: 24
                radius: 12
                color: active
                       ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
                       : (expanderMouse.containsMouse
                          ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                          : "transparent")

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    source: expanderBtn.active ? "go-up-symbolic" : "go-down-symbolic"
                    color: expanderBtn.active
                           ? root.accentColor
                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                }

                // Attention dot when any hidden item needs attention
                Rectangle {
                    visible: root.statuses && root.statuses.hasHiddenAttention
                    width: 5
                    height: 5
                    radius: 2.5
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 3
                    anchors.topMargin: 3
                    color: root.accentColor
                }

                QQC2.ToolTip.visible: expanderMouse.containsMouse
                QQC2.ToolTip.delay: 350
                QQC2.ToolTip.text: qsTr("Show hidden icons & status")

                MouseArea {
                    id: expanderMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            root.configureRequested();
                        } else {
                            root.sectionClicked(4);
                        }
                    }
                }
            }
        }
    }
}
