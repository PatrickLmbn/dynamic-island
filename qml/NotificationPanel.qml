pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Full notification context panel shown when the island opens with notifications
// or when toggled from the bell button.
Item {
    id: root

    required property var notifications
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    signal closeRequested
    signal openSettingsRequested
    signal appFocused

    function tint(alpha) {
        return Qt.rgba(textColor.r, textColor.g, textColor.b, alpha);
    }

    function accent(alpha) {
        return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, alpha);
    }

    width: 420
    height: Math.min(440, Math.max(132, 48 + listColumn.implicitHeight + 16))

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.98)
        border.width: 1
        border.color: root.tint(0.10)
    }

    // ---------- header ----------
    RowLayout {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 9
        height: 30
        spacing: 6

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 24
            source: "go-previous-symbolic"
            text: qsTr("Close")
            accentColor: root.accentColor
            textColor: root.tint(0.82)
            onClicked: root.closeRequested()
        }

        Kirigami.Icon {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            source: root.notifications.dnd ? "notification-disabled-symbolic" : "notification-active-symbolic"
            color: root.accentColor
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            text: qsTr("Notifications")
            color: root.textColor
            font.pixelSize: 15
            font.bold: true
        }

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            visible: root.notifications.items.length > 0
            implicitWidth: badgeText.implicitWidth + 10
            implicitHeight: 16
            radius: 8
            color: root.notifications.unreadCount > 0 ? root.accent(0.24) : root.tint(0.08)
            border.width: 1
            border.color: root.notifications.unreadCount > 0 ? root.accent(0.50) : root.tint(0.12)

            Text {
                id: badgeText
                anchors.centerIn: parent
                text: String(root.notifications.items.length)
                color: root.notifications.unreadCount > 0 ? root.accentColor : root.tint(0.75)
                font.pixelSize: 9
                font.bold: true
            }
        }

        Item { Layout.fillWidth: true }

        TextButton {
            Layout.alignment: Qt.AlignVCenter
            visible: root.notifications.items.length > 0
            text: qsTr("Clear all")
            subtle: true
            accentColor: root.accentColor
            textColor: root.textColor
            onClicked: root.notifications.clearAll()
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 22
            source: "settings-configure"
            text: qsTr("Notification settings")
            accentColor: root.accentColor
            textColor: root.tint(0.72)
            onClicked: root.openSettingsRequested()
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 22
            source: "window-close-symbolic"
            text: qsTr("Close")
            accentColor: root.accentColor
            textColor: root.tint(0.72)
            onClicked: root.closeRequested()
        }
    }

    // ---------- notification list ----------
    Flickable {
        id: listView
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        clip: true
        contentWidth: width
        contentHeight: listColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: listColumn
            width: listView.width
            spacing: 7

            Repeater {
                model: root.notifications.items

                delegate: Rectangle {
                    id: card
                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: cardRow.implicitHeight + 16
                    radius: 11
                    color: cardMouse.containsMouse
                           ? root.tint(0.09)
                           : (modelData.unread ? root.accent(0.08) : root.tint(0.045))
                    border.width: 1
                    border.color: modelData.urgency === 2
                                  ? Qt.rgba(0.95, 0.30, 0.30, 0.55)
                                  : (modelData.unread ? root.accent(0.35) : root.tint(0.08))

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                        onClicked: {
                            busyCursor.pulse(700);
                            root.notifications.focusApp(card.modelData.id);
                            root.appFocused();
                        }
                    }

                    RowLayout {
                        id: cardRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 9

                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: root.tint(0.07)

                            Image {
                                anchors.fill: parent
                                anchors.margins: 3
                                visible: card.modelData.iconData !== ""
                                source: card.modelData.iconData
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 17
                                height: 17
                                visible: card.modelData.iconData === ""
                                source: card.modelData.appIcon
                                fallback: "notification-active-symbolic"
                                color: card.modelData.unread ? root.accentColor : root.tint(0.82)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: card.modelData.appName
                                    color: card.modelData.unread ? root.accentColor : root.tint(0.65)
                                    font.pixelSize: 10
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: 180
                                }

                                Rectangle {
                                    visible: card.modelData.unread
                                    Layout.preferredWidth: 5
                                    Layout.preferredHeight: 5
                                    radius: 2.5
                                    color: card.modelData.urgency === 2 ? "#f87171" : root.accentColor
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: card.modelData.timestamp
                                    color: root.tint(0.45)
                                    font.pixelSize: 9
                                }

                                IconButton {
                                    size: 18
                                    source: "window-close-symbolic"
                                    text: qsTr("Dismiss")
                                    accentColor: root.accentColor
                                    textColor: root.tint(0.55)
                                    onClicked: root.notifications.dismiss(card.modelData.id)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: card.modelData.summary
                                color: root.textColor
                                font.pixelSize: 11
                                font.bold: true
                                wrapMode: Text.WordWrap
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: card.modelData.body !== ""
                                text: card.modelData.body
                                color: root.tint(0.78)
                                font.pixelSize: 10
                                wrapMode: Text.WordWrap
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 6
                                visible: card.modelData.actions.length > 0 && root.notifications.servingDirect

                                Repeater {
                                    model: card.modelData.actions

                                    delegate: TextButton {
                                        id: actionBtn
                                        required property var modelData
                                        text: modelData.label
                                        subtle: true
                                        accentColor: root.accentColor
                                        textColor: root.textColor
                                        onClicked: root.notifications.invokeAction(card.modelData.id, actionBtn.modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 18
                spacing: 6
                visible: root.notifications.items.length === 0

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    source: "notification-active-symbolic"
                    color: root.tint(0.32)
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("No notifications")
                    color: root.tint(0.50)
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
