import QtQuick

// Small text action button used in the system-tray panel (Connect, Disconnect…).
Item {
    id: root

    property string text: ""
    property color accentColor: "#ffffff"
    property color textColor: "#ffffff"
    property bool subtle: false
    property bool pulseOnClick: true
    property bool busy: false

    signal clicked

    implicitWidth: label.implicitWidth + 14
    implicitHeight: 20
    opacity: busy ? 0.78 : 1.0
    scale: (mouse.pressed && !busy) ? 0.94 : 1.0
    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: root.subtle
               ? (mouse.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.07))
               : (mouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30)
                                      : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.16))
        border.width: 1
        border.color: root.subtle
                      ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
                      : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.subtle
               ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.85)
               : root.accentColor
        font.pixelSize: 10
        font.bold: true
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: (root.busy || busyCursor.busy) ? Qt.BusyCursor : Qt.PointingHandCursor
        onClicked: {
            if (root.busy) {
                return;
            }
            if (root.pulseOnClick) {
                busyCursor.pulse(750);
            }
            root.clicked();
        }
    }
}
