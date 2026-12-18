pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Floating island-styled Clipboard History popover backed by KDE Klipper
// (org.kde.klipper). Supports live search, 1-click copy, and clear all.
Item {
    id: root

    required property var clipboard
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"
    property string searchQuery: ""
    property int copiedIndex: -1

    signal closeRequested

    readonly property var filteredItems: {
        const all = root.clipboard ? root.clipboard.items : [];
        const q = root.searchQuery.trim().toLowerCase();
        if (!q) {
            return all;
        }
        return all.filter(item => item.toLowerCase().indexOf(q) !== -1);
    }

    function tint(alpha) {
        return Qt.rgba(textColor.r, textColor.g, textColor.b, alpha);
    }

    function accent(alpha) {
        return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, alpha);
    }

    width: 340
    height: 360

    Timer {
        id: copiedResetTimer
        interval: 900
        onTriggered: root.copiedIndex = -1
    }

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.98)
        border.width: 1
        border.color: root.tint(0.11)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 7

        // Header
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 6

            Kirigami.Icon {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                isMask: true
                source: "edit-paste-symbolic"
                color: root.accentColor
            }

            Text {
                Layout.fillWidth: true
                text: qsTr("Clipboard")
                color: root.textColor
                font.pixelSize: 14
                font.bold: true
            }

            TextButton {
                visible: root.clipboard && root.clipboard.items.length > 0
                text: qsTr("Clear")
                subtle: true
                accentColor: root.accentColor
                textColor: root.textColor
                onClicked: root.clipboard.clearAll()
            }

            IconButton {
                size: 22
                source: "window-close-symbolic"
                text: qsTr("Close")
                accentColor: root.accentColor
                textColor: root.tint(0.72)
                onClicked: root.closeRequested()
            }
        }

        // Search input
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 14
            color: root.tint(0.06)
            border.width: 1
            border.color: searchInput.activeFocus ? root.accent(0.6) : root.tint(0.10)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 6

                Kirigami.Icon {
                    Layout.preferredWidth: 12
                    Layout.preferredHeight: 12
                    isMask: true
                    source: "search-symbolic"
                    color: root.tint(0.55)
                }

                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    color: root.textColor
                    font.pixelSize: 11
                    clip: true
                    selectByMouse: true
                    text: root.searchQuery
                    onTextChanged: root.searchQuery = text

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: searchInput.text.length === 0
                        text: qsTr("Search clipboard history…")
                        color: root.tint(0.40)
                        font.pixelSize: 11
                    }
                }
            }
        }

        // History list
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: listCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: listCol
                width: parent.width
                spacing: 4

                Repeater {
                    model: root.filteredItems

                    delegate: Rectangle {
                        id: clipRow
                        required property string modelData
                        required property int index
                        readonly property bool justCopied: root.copiedIndex === index

                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(54, Math.max(34, clipText.implicitHeight + 14))
                        radius: 10
                        scale: clipMouse.pressed ? 0.97 : 1.0
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                        color: justCopied
                               ? root.accent(0.22)
                               : (clipMouse.containsMouse ? root.tint(0.09) : root.tint(0.04))
                        border.width: 1
                        border.color: justCopied
                                      ? root.accent(0.55)
                                      : (clipMouse.containsMouse ? root.accent(0.30) : root.tint(0.08))

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Text {
                                id: clipText
                                Layout.fillWidth: true
                                text: clipRow.modelData.replace(/\n+/g, " ")
                                color: clipRow.justCopied ? root.accentColor : root.tint(0.88)
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }

                            Text {
                                visible: clipRow.justCopied
                                text: qsTr("Copied")
                                color: root.accentColor
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: clipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                            onClicked: {
                                busyCursor.pulse(450);
                                root.clipboard.copyItem(clipRow.modelData);
                                root.copiedIndex = clipRow.index;
                                copiedResetTimer.restart();
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 28
                    visible: root.filteredItems.length === 0
                    text: root.searchQuery.length > 0
                          ? qsTr("No matching clipboard items")
                          : qsTr("Clipboard history is empty")
                    color: root.tint(0.48)
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
