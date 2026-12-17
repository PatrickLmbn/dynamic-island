pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// Vertical Plasma-style system tray strip docked to the left or right of the
// expanded island and top-aligned with it.
Item {
    id: root

    required property var statuses
    property int currentSection: -1
    property int side: 1          // 1 = left of the island, 2 = right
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
        const _vis = root.statuses ? root.statuses.builtinVisibilities : null;
        const _all = root.statuses ? root.statuses.showAllEntries : false;
        void(_vis);
        void(_all);
        if (!root.statuses) {
            return allBuiltins;
        }
        return allBuiltins.filter(item => root.statuses.isBuiltinVisibleInBar(item.key));
    }

    readonly property var inlineAppItems: {
        if (!root.statuses || !root.statuses.visibleItems) {
            return [];
        }
        return root.statuses.visibleItems.slice(0, 6);
    }

    implicitWidth: 44
    implicitHeight: 148

    // Covers the 8 px bridge between the pill and the island too, so moving
    // the pointer onto the buttons does not collapse a hover-open island.
    HoverHandler {
        onHoveredChanged: root.hoverChanged(hovered)
    }

    Rectangle {
        id: pill
        x: root.side === 1 ? 0 : 8
        y: 0
        width: 36
        height: 148
        radius: 18
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.92)
        border.width: 1
        border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: root.configureRequested()
        }

        // Scrollable stack of built-in + live app icons above the pinned expander arrow
        Flickable {
            id: iconFlick
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: expanderDivider.top
            anchors.topMargin: 6
            anchors.bottomMargin: 3
            clip: true
            contentWidth: width
            contentHeight: buttons.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: buttons
                x: Math.round((pill.width - width) / 2)
                spacing: 3

                Repeater {
                    id: builtinRepeater
                    model: root.visibleBuiltins

                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool active: root.currentSection === modelData.idx

                        width: 24
                        height: 24
                        radius: 12
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                               : (chipMouse.containsMouse
                                  ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                                  : "transparent")

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: chip.modelData.icon
                            color: chip.active
                                   ? root.accentColor
                                   : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        }

                        QQC2.ToolTip.visible: chipMouse.containsMouse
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

                Rectangle {
                    visible: root.visibleBuiltins.length > 0 && root.inlineAppItems.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 14
                    height: 1
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
                }

                Repeater {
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
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: expanderDivider
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: expanderBtn.top
            anchors.bottomMargin: 3
            width: 14
            height: 1
            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
        }

        // Pinned Plasma hidden-items expander arrow
        Rectangle {
            id: expanderBtn
            readonly property bool active: root.currentSection === 4

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: 24
            height: 24
            radius: 12
            color: active
                   ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                   : (expanderMouse.containsMouse
                      ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                      : "transparent")

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 13
                height: 13
                source: {
                    if (root.side === 1) {
                        return expanderBtn.active ? "go-next-symbolic" : "go-previous-symbolic";
                    }
                    return expanderBtn.active ? "go-previous-symbolic" : "go-next-symbolic";
                }
                color: expanderBtn.active
                       ? root.accentColor
                       : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
            }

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

    // Geometry of a category button relative to this strip.
    function buttonGeometry(index) {
        const gy = pill.y + 6;
        return {
            x: pill.x + 6,
            y: gy,
            width: 24,
            height: 24,
            cx: pill.x + 18,
            top: gy,
            bottom: gy + 24
        };
    }
}
