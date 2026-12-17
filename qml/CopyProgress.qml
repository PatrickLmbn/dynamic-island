pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// Morphing copy-progress pill shown next to the collapsed island while a
// KIO copy job is running. Compact 30x30 progress ring at rest; expands on
// hover/click into an island-styled pill with live %, Pause/Resume, and Cancel.
Item {
    id: root

    property int percent: 0
    property bool paused: false
    property bool servingDirect: false
    property bool suspendable: true
    property bool killable: true
    property string label: ""
    property string speedText: ""
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    property bool controlsOpen: false
    readonly property bool showPauseBtn: servingDirect && suspendable
    readonly property bool showCancelBtn: servingDirect && killable
    readonly property bool expandedControls: controlsOpen || pillHover.hovered || paused

    signal focusRequested
    signal togglePauseRequested
    signal cancelRequested

    readonly property int expandedWidth: 30 + (speedText.length > 0 ? 48 : 38)
                                         + (showPauseBtn ? 28 : 0)
                                         + (showCancelBtn ? 28 : 0)
                                         + 8
    implicitWidth: expandedControls ? expandedWidth : 30
    implicitHeight: 30
    width: implicitWidth
    height: 30

    Behavior on width {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutBack
            easing.overshoot: 0.7
        }
    }

    HoverHandler {
        id: pillHover
    }

    Rectangle {
        anchors.fill: parent
        radius: 15
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.96)
        border.width: 1
        border.color: root.paused
                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
        clip: true

        // Progress ring + icon (always pinned on the left)
        Item {
            id: ringItem
            width: 30
            height: 30
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Canvas {
                id: ring
                anchors.fill: parent

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.lineWidth = 2.6;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = Qt.rgba(root.accentColor.r, root.accentColor.g,
                                              root.accentColor.b, 0.22);
                    ctx.beginPath();
                    ctx.arc(15, 15, 11.5, -Math.PI / 2, Math.PI * 1.5);
                    ctx.stroke();

                    if (root.percent > 0) {
                        ctx.strokeStyle = root.paused
                                          ? Qt.rgba(root.textColor.r, root.textColor.g,
                                                    root.textColor.b, 0.65)
                                          : root.accentColor;
                        ctx.beginPath();
                        ctx.arc(15, 15, 11.5, -Math.PI / 2,
                                -Math.PI / 2 + 2 * Math.PI * Math.min(root.percent, 100) / 100);
                        ctx.stroke();
                    }
                }

                Connections {
                    target: root
                    function onPercentChanged() { ring.requestPaint() }
                    function onPausedChanged() { ring.requestPaint() }
                    function onAccentColorChanged() { ring.requestPaint() }
                }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 13
                height: 13
                isMask: true
                source: root.paused ? "media-playback-pause-symbolic" : "edit-copy-symbolic"
                color: root.paused
                       ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.90)
                       : root.accentColor
            }

            QQC2.ToolTip.visible: ringMouse.containsMouse && root.label.length > 0
            QQC2.ToolTip.delay: 300
            QQC2.ToolTip.text: root.label + " (" + root.percent + "%)"

            MouseArea {
                id: ringMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.expandedControls) {
                        root.focusRequested();
                    } else {
                        root.controlsOpen = true;
                    }
                }
            }
        }

        // Expanded controls: percent + Pause/Resume + Cancel
        Row {
            anchors.left: ringItem.right
            anchors.leftMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            opacity: root.expandedControls ? 1.0 : 0.0
            visible: opacity > 0.05

            Behavior on opacity {
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: root.speedText.length > 0 ? 44 : 34
                spacing: 0

                Text {
                    width: parent.width
                    text: root.percent + "%"
                    color: root.paused
                           ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.60)
                           : root.textColor
                    font.pixelSize: root.speedText.length > 0 ? 9 : 10
                    font.bold: true
                    font.family: "monospace"
                    horizontalAlignment: Text.AlignHCenter
                }

                Text {
                    visible: root.speedText.length > 0
                    width: parent.width
                    text: root.speedText
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.62)
                    font.pixelSize: 8
                    font.family: "monospace"
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }

            // Pause / Resume button (only when Dynamic Island owns org.kde.kuiserver)
            Rectangle {
                visible: root.showPauseBtn
                width: 24
                height: 24
                radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: pauseMouse.containsMouse
                       ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.28)
                       : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    isMask: true
                    source: root.paused
                            ? "media-playback-start-symbolic"
                            : "media-playback-pause-symbolic"
                    color: root.paused ? root.accentColor : root.textColor
                }

                QQC2.ToolTip.visible: pauseMouse.containsMouse
                QQC2.ToolTip.delay: 300
                QQC2.ToolTip.text: root.paused ? qsTr("Resume copy") : qsTr("Pause copy")

                MouseArea {
                    id: pauseMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.togglePauseRequested()
                }
            }

            // Cancel button (only when Dynamic Island owns org.kde.kuiserver)
            Rectangle {
                visible: root.showCancelBtn
                width: 24
                height: 24
                radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: cancelMouse.containsMouse
                       ? Qt.rgba(0.95, 0.30, 0.30, 0.32)
                       : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    isMask: true
                    source: "window-close-symbolic"
                    color: cancelMouse.containsMouse ? "#ff6b6b" : root.textColor
                }

                QQC2.ToolTip.visible: cancelMouse.containsMouse
                QQC2.ToolTip.delay: 300
                QQC2.ToolTip.text: qsTr("Cancel copy")

                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.controlsOpen = false;
                        root.cancelRequested();
                    }
                }
            }
        }
    }
}
