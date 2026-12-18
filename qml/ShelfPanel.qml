pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Floating "Notch Drop Zone" file shelf popover. Drag files onto the notch or
// onto this panel to park them temporarily, then drag any card back out into
// Dolphin, browser, chat apps, etc., or click to open.
Item {
    id: root

    required property var shelf
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    signal closeRequested

    function tint(alpha) {
        return Qt.rgba(textColor.r, textColor.g, textColor.b, alpha);
    }

    function accent(alpha) {
        return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, alpha);
    }

    width: 340
    height: 230

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.98)
        border.width: dropArea.containsDrag ? 2 : 1
        border.color: dropArea.containsDrag ? root.accentColor : root.tint(0.11)
    }

    DropArea {
        id: dropArea
        anchors.fill: parent
        onDropped: drop => {
            if (drop.hasUrls) {
                root.shelf.addUrls(drop.urls);
                drop.acceptProposedAction();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 6

            Kirigami.Icon {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                isMask: true
                source: "folder-symbolic"
                color: root.accentColor
            }

            Text {
                Layout.fillWidth: true
                text: qsTr("File Shelf")
                color: root.textColor
                font.pixelSize: 14
                font.bold: true
            }

            TextButton {
                visible: root.shelf && root.shelf.count > 0
                text: qsTr("Clear")
                subtle: true
                accentColor: root.accentColor
                textColor: root.textColor
                onClicked: root.shelf.clear()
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

        // Empty drop prompt
        Rectangle {
            visible: !root.shelf || root.shelf.count === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: dropArea.containsDrag ? root.accent(0.16) : root.tint(0.03)
            border.width: 1
            border.color: dropArea.containsDrag ? root.accent(0.65) : root.tint(0.10)

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    isMask: true
                    source: "document-import"
                    color: dropArea.containsDrag ? root.accentColor : root.tint(0.55)
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: dropArea.containsDrag
                          ? qsTr("Release to park files here")
                          : qsTr("Drop files onto the notch or here")
                    color: root.tint(0.78)
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Drag any parked file back out into another app")
                    color: root.tint(0.45)
                    font.pixelSize: 9
                }
            }
        }

        // Parked files grid
        Flickable {
            visible: root.shelf && root.shelf.count > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: shelfGrid.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            GridLayout {
                id: shelfGrid
                width: parent.width
                columns: 3
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: root.shelf ? root.shelf.items : []

                    delegate: Rectangle {
                        id: fileCard
                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.preferredHeight: 74
                        radius: 10
                        color: cardMouse.containsMouse ? root.tint(0.09) : root.tint(0.04)
                        border.width: 1
                        border.color: cardMouse.containsMouse ? root.accent(0.40) : root.tint(0.08)

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4

                            Image {
                                visible: fileCard.modelData.isImage === true
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                source: fileCard.modelData.isImage ? fileCard.modelData.url : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }

                            Kirigami.Icon {
                                visible: fileCard.modelData.isImage !== true
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                source: fileCard.modelData.icon
                            }

                            Text {
                                Layout.fillWidth: true
                                text: fileCard.modelData.name
                                color: root.tint(0.86)
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideMiddle
                                maximumLineCount: 1
                            }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.OpenHandCursor
                            property point pressPos: Qt.point(0, 0)
                            property bool dragged: false

                            onPressed: mouse => {
                                pressPos = Qt.point(mouse.x, mouse.y);
                                dragged = false;
                            }
                            onPositionChanged: mouse => {
                                if (!pressed || dragged) return;
                                const dx = mouse.x - pressPos.x;
                                const dy = mouse.y - pressPos.y;
                                if (dx * dx + dy * dy > 36) {
                                    dragged = true;
                                    root.shelf.startDrag(fileCard.index);
                                }
                            }
                            onClicked: {
                                if (!dragged) {
                                    busyCursor.pulse(650);
                                    root.shelf.openItem(fileCard.index);
                                }
                            }
                        }

                        // Small remove button in top-right corner
                        Rectangle {
                            width: 16
                            height: 16
                            radius: 8
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 3
                            visible: cardMouse.containsMouse || rmMouse.containsMouse
                            color: rmMouse.containsMouse
                                   ? Qt.rgba(0.95, 0.30, 0.30, 0.85)
                                   : Qt.rgba(0, 0, 0, 0.55)

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 10
                                height: 10
                                isMask: true
                                source: "window-close-symbolic"
                                color: "#ffffff"
                            }

                            MouseArea {
                                id: rmMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.shelf.removeAt(fileCard.index)
                            }
                        }
                    }
                }
            }
        }
    }
}
