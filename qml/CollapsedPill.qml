import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Collapsed liquid-notch content:
// - Normal: spinning circular album art, time + date (or active timer), waveform
// - HUD overlay: temporary volume / brightness level bar
// - System alert overlay: charger / battery / Bluetooth notifications
Item {
    id: root

    property bool playing: false
    property string artUrl: ""
    property color accentColor: Kirigami.Theme.highlightColor
    property color textColor: Kirigami.Theme.textColor
    property bool interactive: true

    property var audioLevels: []
    property bool audioReactive: false

    property bool hudActive: false
    property string hudIcon: ""
    property int hudPercent: 0
    property bool hudMuted: false

    property bool alertActive: false
    property string alertIcon: ""
    property string alertText: ""
    property color alertAccent: accentColor

    property bool timerActive: false
    property string timerText: ""

    property bool micActive: false
    property bool cameraActive: false
    property bool recordingActive: false
    property string recordingDuration: ""
    property string privacySummary: ""

    signal hovered
    signal hoverExited
    signal clicked
    signal dateClicked
    signal playPauseClicked
    signal volumeDelta(int delta)

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: root.interactive
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) {
                root.playPauseClicked();
            } else {
                root.clicked();
            }
        }
        onEntered: root.hovered()
        onExited: root.hoverExited()
        onWheel: wheel => {
            const dy = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y;
            if (dy !== 0) {
                root.volumeDelta(dy > 0 ? 5 : -5);
                wheel.accepted = true;
            }
        }
    }

    // ---------- 1. Normal clock / timer / media content ----------
    Item {
        id: normalLayer
        anchors.fill: parent
        opacity: (!root.hudActive && !root.alertActive) ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Item {
            id: artFrame
            anchors.left: parent.left
            anchors.leftMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(18, parent.height - 10)
            height: width

            property real angle: 0

            Image {
                id: artImage
                anchors.fill: parent
                source: root.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
                cache: false
                visible: false
                onStatusChanged: artCanvas.requestPaint()
            }

            Canvas {
                id: artCanvas
                anchors.fill: parent

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.save();
                    ctx.beginPath();
                    ctx.arc(width / 2, height / 2, Math.min(width, height) / 2, 0, Math.PI * 2);
                    ctx.clip();

                    if (artImage.status === Image.Ready) {
                        ctx.translate(width / 2, height / 2);
                        ctx.rotate(artFrame.angle * Math.PI / 180);
                        const iw = artImage.implicitWidth;
                        const ih = artImage.implicitHeight;
                        if (iw > 0 && ih > 0) {
                            const scale = Math.max(width / iw, height / ih);
                            const dw = iw * scale;
                            const dh = ih * scale;
                            ctx.drawImage(artImage, -dw / 2, -dh / 2, dw, dh);
                        } else {
                            ctx.drawImage(artImage, -width / 2, -height / 2, width, height);
                        }
                    } else {
                        ctx.fillStyle = Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.35);
                        ctx.fill();
                    }
                    ctx.restore();
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: parent.width * 0.55
                height: width
                source: "media-album-cover"
                color: root.accentColor
                visible: artImage.status !== Image.Ready
            }

            Timer {
                interval: 40
                running: root.visible && normalLayer.visible
                repeat: true
                onTriggered: {
                    artFrame.angle = (artFrame.angle + (root.playing ? 1.6 : 0.55)) % 360;
                    artCanvas.requestPaint();
                }
            }
        }

        // Centred time + date (or active countdown timer)
        Row {
            id: clockRow
            anchors.centerIn: parent
            spacing: 6

            property string timeText: ""
            property string dateText: ""

            function updateTime() {
                const now = new Date();
                timeText = Qt.formatTime(now, "h:mm AP");
                dateText = Qt.formatDate(now, "ddd, MMM d");
            }

            Component.onCompleted: updateTime()

            Rectangle {
                visible: root.timerActive && !root.recordingActive
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: root.accentColor

                SequentialAnimation on opacity {
                    running: root.timerActive && !root.recordingActive && root.visible && normalLayer.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                }
            }

            // Live Screen Recording pulsing red dot
            Rectangle {
                visible: root.recordingActive
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: "#f87171"

                SequentialAnimation on opacity {
                    running: root.recordingActive && root.visible && normalLayer.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                color: root.recordingActive
                       ? "#f87171"
                       : (root.timerActive ? root.accentColor : root.textColor)
                font.pixelSize: 11
                font.bold: true
                font.family: (root.recordingActive || root.timerActive) ? "monospace" : ""
                text: root.recordingActive
                      ? ("REC " + root.recordingDuration)
                      : (root.timerActive ? root.timerText : clockRow.timeText)
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 10
                radius: 0.5
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.28)
            }

            Text {
                id: dateLabel
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.72)
                font.pixelSize: 11
                font.weight: Font.Medium
                text: (root.recordingActive || root.timerActive) ? clockRow.timeText : clockRow.dateText

                // Clicking the date text directly opens the island + Calendar popover
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    enabled: root.interactive && !root.recordingActive && !root.timerActive
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dateClicked()
                }
            }
        }

        // Mic (orange) & Camera (green) privacy indicator dots
        Row {
            id: privacyDots
            visible: root.micActive || root.cameraActive
            anchors.left: artFrame.right
            anchors.leftMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Rectangle {
                visible: root.cameraActive
                width: 6
                height: 6
                radius: 3
                color: "#4ade80"
            }

            Rectangle {
                visible: root.micActive
                width: 6
                height: 6
                radius: 3
                color: "#fb923c"
            }

            QQC2.ToolTip.visible: privacyHover.hovered && root.privacySummary.length > 0
            QQC2.ToolTip.delay: 250
            QQC2.ToolTip.text: root.privacySummary

            HoverHandler {
                id: privacyHover
            }
        }

        Timer {
            interval: 1000
            running: true
            repeat: true
            onTriggered: clockRow.updateTime()
        }

        Waveform {
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            active: root.playing
            reactive: root.audioReactive
            levels: root.audioLevels
            barColor: root.playing ? "#ece6c8" : Qt.rgba(0.92, 0.90, 0.80, 0.45)
            barCount: 5
            barWidth: 2
            barSpacing: 2
            maxBarHeight: 13
            minBarHeight: 3
        }
    }

    // ---------- 2. Temporary Volume / Brightness HUD ----------
    RowLayout {
        id: hudLayer
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 8
        opacity: (root.hudActive && !root.alertActive) ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Kirigami.Icon {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            source: root.hudIcon
            color: root.hudMuted ? "#f87171" : root.accentColor
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 5

            Rectangle {
                anchors.fill: parent
                radius: 2.5
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.18)
            }

            Rectangle {
                height: parent.height
                width: parent.width * Math.max(0, Math.min(1, root.hudMuted ? 0 : (root.hudPercent / 100.0)))
                radius: 2.5
                color: root.hudMuted ? "#f87171" : root.accentColor
                Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            }
        }

        Text {
            Layout.preferredWidth: 36
            horizontalAlignment: Text.AlignRight
            text: root.hudMuted ? qsTr("Mute") : (root.hudPercent + "%")
            color: root.textColor
            font.pixelSize: 10
            font.bold: true
            font.family: "monospace"
        }
    }

    // ---------- 3. Temporary System Alert (Battery / Bluetooth) ----------
    RowLayout {
        id: alertLayer
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 8
        opacity: root.alertActive ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Kirigami.Icon {
            Layout.preferredWidth: 17
            Layout.preferredHeight: 17
            source: root.alertIcon
            color: root.alertAccent
        }

        Text {
            Layout.fillWidth: true
            text: root.alertText
            color: root.textColor
            font.pixelSize: 11
            font.bold: true
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }

        Rectangle {
            Layout.preferredWidth: 7
            Layout.preferredHeight: 7
            radius: 3.5
            color: root.alertAccent
        }
    }
}
