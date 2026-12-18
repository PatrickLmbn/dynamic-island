pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Compact expanded liquid-island content:
// Page 0: Media (clickable spinning art, multi-player switcher, scrubber, transport, volume, session actions)
// Page 1: Quick Timer (presets, live countdown, +/- 1m)
// Page 2: Settings (Gap & Look + Section 3 Live Activities toggles)
Item {
    id: root

    required property var player
    required property var volume
    required property var session
    required property var config
    required property var timerModel
    required property var privacy
    required property var kdeConnect
    required property var screenInfo

    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property int notificationCount: 0
    property bool hasUnreadNotifications: false
    property bool notificationPanelOpen: false
    property bool calendarPanelOpen: false
    property bool clipboardPanelOpen: false
    property bool shelfPanelOpen: false
    property int shelfCount: 0
    // 0 = Media, 1 = Timer, 2 = Settings
    property int activePage: 0
    property int settingsTab: 0
    // 0 = Background, 1 = Accent, 2 = Font
    property int colorTarget: 0
    readonly property bool needsKeyboard: activePage === 2 && settingsTab === 0 && config.colorMode === 2
    readonly property bool interacting: volumeSlider.pressed || gapSlider.pressed
                                      || opacitySlider.pressed || progressMouse.pressed
                                      || hueMouse.pressed || hexInput.activeFocus

    signal sessionActionTriggered
    signal collapseRequested
    signal toggleNotificationsRequested
    signal toggleCalendarRequested
    signal toggleClipboardRequested
    signal toggleShelfRequested

    onVisibleChanged: {
        if (!visible) {
            activePage = 0;
            hexInput.focus = false;
        }
    }

    onActivePageChanged: {
        if (activePage !== 2) {
            hexInput.focus = false;
        }
    }

    onSettingsTabChanged: {
        if (settingsTab !== 0) {
            hexInput.focus = false;
        }
    }

    Connections {
        target: root.config
        function onActivitiesChanged() {
            if (!root.config.timerEnabled && root.activePage === 1) {
                root.activePage = 0;
            }
        }
    }

    // Scroll wheel anywhere on the media card (outside the seek bar & sliders)
    // adjusts system volume smoothly.
    MouseArea {
        anchors.fill: parent
        z: -1
        enabled: root.activePage === 0
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            const dy = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y;
            if (dy !== 0) {
                root.volume.setVolume(root.volume.volume + (dy > 0 ? 5 : -5));
                wheel.accepted = true;
            }
        }
    }

    // ---------- Page 0: Media Player ----------
    RowLayout {
        id: mediaView
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        anchors.topMargin: 10
        anchors.bottomMargin: 12
        spacing: 12
        opacity: root.activePage === 0 ? 1.0 : 0.0
        visible: opacity > 0.01
        enabled: root.activePage === 0

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Left column: spinning circular cover + Clipboard & File Shelf quick buttons
        ColumnLayout {
            Layout.preferredWidth: 76
            Layout.alignment: Qt.AlignVCenter
            Layout.topMargin: 20
            spacing: 5

            // Clicking spinning circular cover raises/focuses the playing window
            Item {
                id: artFrame
                Layout.preferredWidth: 68
                Layout.preferredHeight: 68
                Layout.alignment: Qt.AlignHCenter

            property real angle: 0
            scale: artMouse.pressed ? 0.94 : (artMouse.containsMouse && root.player.hasPlayer ? 1.04 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Image {
                id: coverImage
                anchors.fill: parent
                source: root.player.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
                cache: false
                visible: false
                onStatusChanged: coverCanvas.requestPaint()
            }

            Canvas {
                id: coverCanvas
                anchors.fill: parent

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.save();
                    ctx.beginPath();
                    ctx.arc(width / 2, height / 2, Math.min(width, height) / 2, 0, Math.PI * 2);
                    ctx.clip();

                    if (coverImage.status === Image.Ready) {
                        ctx.translate(width / 2, height / 2);
                        ctx.rotate(artFrame.angle * Math.PI / 180);
                        const iw = coverImage.implicitWidth;
                        const ih = coverImage.implicitHeight;
                        if (iw > 0 && ih > 0) {
                            const scale = Math.max(width / iw, height / ih);
                            const dw = iw * scale;
                            const dh = ih * scale;
                            ctx.drawImage(coverImage, -dw / 2, -dh / 2, dw, dh);
                        } else {
                            ctx.drawImage(coverImage, -width / 2, -height / 2, width, height);
                        }
                    } else {
                        ctx.fillStyle = Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30);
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
                border.color: (artMouse.containsMouse && root.player.hasPlayer)
                              ? root.accentColor
                              : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 30
                height: 30
                source: "media-album-cover"
                color: root.accentColor
                visible: coverImage.status !== Image.Ready
            }

            MouseArea {
                id: artMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.player.hasPlayer
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    root.player.focusActivePlayer();
                    root.collapseRequested();
                }
            }

            Timer {
                interval: 40
                running: root.visible && mediaView.visible
                repeat: true
                onTriggered: {
                    artFrame.angle = (artFrame.angle + (root.player.playing ? 1.6 : 0.55)) % 360;
                    coverCanvas.requestPaint();
                }
            }
        }

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4

                IconButton {
                    size: 22
                    primary: root.clipboardPanelOpen
                    source: "edit-paste-symbolic"
                    text: root.clipboardPanelOpen ? qsTr("Hide Clipboard") : qsTr("Clipboard History")
                    accentColor: root.accentColor
                    textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
                    onClicked: root.toggleClipboardRequested()
                }

                Item {
                    width: 22
                    height: 22

                    IconButton {
                        anchors.fill: parent
                        size: 22
                        primary: root.shelfPanelOpen || root.shelfCount > 0
                        source: "folder-symbolic"
                        text: root.shelfPanelOpen ? qsTr("Hide File Shelf") : qsTr("File Shelf (Drop Zone)")
                        accentColor: root.accentColor
                        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
                        onClicked: root.toggleShelfRequested()
                    }

                    Rectangle {
                        visible: root.shelfCount > 0
                        width: 6
                        height: 6
                        radius: 3
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 1
                        anchors.topMargin: 1
                        color: root.accentColor
                        border.width: 1
                        border.color: "#050507"
                    }
                }

                Item {
                    id: bellButton
                    width: 22
                    height: 22
                    visible: root.config.notificationsEnabled && (root.notificationCount > 0 || root.notificationPanelOpen)

                    IconButton {
                        anchors.fill: parent
                        size: 22
                        primary: root.notificationPanelOpen || root.hasUnreadNotifications
                        source: "notification-active-symbolic"
                        text: root.notificationPanelOpen ? qsTr("Hide Notifications") : qsTr("Notifications")
                        accentColor: root.accentColor
                        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
                        onClicked: root.toggleNotificationsRequested()
                    }

                    Rectangle {
                        visible: root.hasUnreadNotifications
                        width: 6
                        height: 6
                        radius: 3
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 1
                        anchors.topMargin: 1
                        color: root.accentColor
                        border.width: 1
                        border.color: "#050507"
                    }
                }
            }
        }

        // Media info & controls
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2

            Item { Layout.fillHeight: true }

            // Title + top-right session actions (logout, restart, shutdown)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    id: titleClip
                    Layout.fillWidth: true
                    Layout.preferredHeight: titleText.implicitHeight
                    Layout.alignment: Qt.AlignVCenter
                    clip: true

                    Text {
                        id: titleText
                        x: 0
                        text: root.player.title !== "" ? root.player.title : qsTr("No media playing")
                        color: root.textColor
                        font.pixelSize: 13
                        font.bold: true

                        readonly property real overflow: Math.max(0, implicitWidth - titleClip.width)

                        onOverflowChanged: {
                            if (overflow <= 0.5) {
                                x = 0;
                            }
                        }

                        SequentialAnimation on x {
                            running: root.visible && mediaView.visible && titleText.overflow > 0.5
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1200 }
                            NumberAnimation {
                                to: -titleText.overflow
                                duration: Math.max(2600, titleText.overflow * 38)
                                easing.type: Easing.InOutQuad
                            }
                            PauseAnimation { duration: 1200 }
                            NumberAnimation {
                                to: 0
                                duration: Math.max(2600, titleText.overflow * 38)
                                easing.type: Easing.InOutQuad
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    spacing: 3

                    // Live Privacy / Screen Recording pill (never overlaps title)
                    Rectangle {
                        id: privacyChip
                        visible: root.privacy && root.privacy.anyActive
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: privacyChipRow.implicitWidth + 10
                        implicitHeight: 20
                        radius: 10
                        color: root.privacy && root.privacy.recordingActive
                               ? Qt.rgba(0.97, 0.44, 0.44, 0.20)
                               : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
                        border.width: 1
                        border.color: root.privacy && root.privacy.recordingActive
                                      ? Qt.rgba(0.97, 0.44, 0.44, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)

                        Row {
                            id: privacyChipRow
                            anchors.centerIn: parent
                            spacing: 4

                            Rectangle {
                                visible: root.privacy && root.privacy.recordingActive
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: "#f87171"
                            }

                            Rectangle {
                                visible: root.privacy && root.privacy.cameraActive
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: "#4ade80"
                            }

                            Rectangle {
                                visible: root.privacy && root.privacy.micActive
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: "#fb923c"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.privacy && root.privacy.recordingActive
                                      ? ("REC " + root.privacy.recordingDuration)
                                      : (root.privacy && root.privacy.cameraActive ? qsTr("CAM") : qsTr("MIC"))
                                color: root.privacy && root.privacy.recordingActive ? "#fca5a5" : root.textColor
                                font.pixelSize: 9
                                font.bold: true
                                font.family: "monospace"
                            }
                        }

                        QQC2.ToolTip.visible: privacyChipHover.hovered && root.privacy && root.privacy.summaryText.length > 0
                        QQC2.ToolTip.delay: 250
                        QQC2.ToolTip.text: root.privacy ? root.privacy.summaryText : ""

                        HoverHandler {
                            id: privacyChipHover
                        }
                    }

                    // KDE Connect paired phone pill (click: Ring, right-click: Send Clipboard)
                    Rectangle {
                        id: phoneChip
                        visible: root.config.kdeConnectEnabled && root.kdeConnect && root.kdeConnect.connected
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: phoneChipRow.implicitWidth + 10
                        implicitHeight: 20
                        radius: 10
                        scale: phoneMouse.pressed ? 0.94 : 1.0
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                        color: phoneMouse.containsMouse
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                               : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
                        border.width: 1
                        border.color: phoneMouse.containsMouse
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)

                        Row {
                            id: phoneChipRow
                            anchors.centerIn: parent
                            spacing: 4

                            Kirigami.Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11
                                height: 11
                                isMask: true
                                source: "smartphone-symbolic"
                                color: root.kdeConnect && root.kdeConnect.batteryCharging
                                       ? "#4ade80"
                                       : root.textColor
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (root.kdeConnect && root.kdeConnect.batteryCharge >= 0)
                                      ? (root.kdeConnect.batteryCharge + "%")
                                      : (root.kdeConnect ? root.kdeConnect.deviceName : "")
                                color: root.textColor
                                font.pixelSize: 9
                                font.bold: true
                                font.family: "monospace"
                            }
                        }

                        QQC2.ToolTip.visible: phoneMouse.containsMouse
                        QQC2.ToolTip.delay: 250
                        QQC2.ToolTip.text: {
                            if (!root.kdeConnect) return "";
                            const bat = root.kdeConnect.batteryCharge >= 0
                                        ? (" · " + root.kdeConnect.batteryCharge + "%" + (root.kdeConnect.batteryCharging ? " ⚡" : ""))
                                        : "";
                            return root.kdeConnect.deviceName + bat + "\n" + qsTr("Click: Ring phone · Right-click: Send clipboard");
                        }

                        MouseArea {
                            id: phoneMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                            onClicked: mouse => {
                                busyCursor.pulse(700);
                                if (mouse.button === Qt.RightButton) {
                                    root.kdeConnect.sendClipboard();
                                } else {
                                    root.kdeConnect.ringDevice();
                                }
                            }
                        }
                    }

                    IconButton {
                        size: 22
                        pulseOnClick: true
                        source: "system-log-out"
                        text: qsTr("Log Out")
                        accentColor: root.accentColor
                        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
                        onClicked: {
                            root.sessionActionTriggered();
                            root.session.logout();
                        }
                    }

                    IconButton {
                        size: 22
                        pulseOnClick: true
                        source: "system-reboot"
                        text: qsTr("Restart")
                        accentColor: root.accentColor
                        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
                        onClicked: {
                            root.sessionActionTriggered();
                            root.session.restart();
                        }
                    }

                    IconButton {
                        size: 22
                        danger: true
                        pulseOnClick: true
                        source: "system-shutdown"
                        text: qsTr("Shut Down")
                        accentColor: root.accentColor
                        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
                        onClicked: {
                            root.sessionActionTriggered();
                            root.session.shutdown();
                        }
                    }
                }
            }

            // Artist + optional multi-player switcher chip
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: root.player.artist !== "" ? root.player.artist
                          : (root.player.hasPlayer ? "" : qsTr("Play something to see it here"))
                    color: root.accentColor
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Rectangle {
                    id: playerSwitcher
                    visible: root.player.players.length > 1
                    implicitWidth: switcherText.implicitWidth + 12
                    implicitHeight: 16
                    radius: 8
                    color: switcherMouse.containsMouse
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)

                    Text {
                        id: switcherText
                        anchors.centerIn: parent
                        text: "⇄ " + root.player.activePlayerName
                        color: root.textColor
                        font.pixelSize: 9
                        font.bold: true
                    }

                    MouseArea {
                        id: switcherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.player.cyclePlayer()
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // Interactive YouTube-style progress scrubber
            Item {
                id: progressContainer
                Layout.fillWidth: true
                Layout.preferredHeight: 12

                readonly property bool seekEnabled: root.player.hasPlayer && root.player.length > 0 && root.player.canSeek
                readonly property bool active: progressMouse.containsMouse || progressMouse.pressed
                property real scrubRatio: 0.0
                property real hoverRatio: 0.0
                readonly property real displayedRatio: progressMouse.pressed ? scrubRatio : root.player.progress

                Item {
                    id: progressTrack
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: progressContainer.active && progressContainer.seekEnabled ? 5 : 3

                    Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.18)
                    }

                    Rectangle {
                        height: parent.height
                        width: parent.width * progressContainer.hoverRatio
                        radius: height / 2
                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.28)
                        visible: progressMouse.containsMouse && !progressMouse.pressed && progressContainer.seekEnabled
                    }

                    Rectangle {
                        height: parent.height
                        width: parent.width * progressContainer.displayedRatio
                        radius: height / 2
                        color: progressContainer.active && progressContainer.seekEnabled ? root.accentColor : root.textColor
                        Behavior on width {
                            enabled: !progressMouse.pressed
                            NumberAnimation { duration: 55 }
                        }
                    }
                }

                Rectangle {
                    id: progressThumb
                    width: 11
                    height: 11
                    radius: 5.5
                    anchors.verticalCenter: progressTrack.verticalCenter
                    x: Math.max(0, Math.min(progressContainer.width - width,
                                            progressContainer.width * progressContainer.displayedRatio - width / 2))
                    color: root.textColor
                    border.width: 1.5
                    border.color: root.accentColor
                    scale: progressMouse.pressed ? 1.22 : (progressContainer.active && progressContainer.seekEnabled ? 1.0 : 0.0)
                    visible: scale > 0.01

                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                Rectangle {
                    id: previewPill
                    readonly property real previewRatio: progressMouse.pressed ? progressContainer.scrubRatio : progressContainer.hoverRatio
                    visible: progressContainer.active && progressContainer.seekEnabled
                    width: previewLabel.implicitWidth + 10
                    height: 16
                    radius: 5
                    y: -15
                    x: Math.max(0, Math.min(progressContainer.width - width,
                                            progressContainer.width * previewRatio - width / 2))
                    color: Qt.rgba(0.06, 0.06, 0.08, 0.94)
                    border.width: 1
                    border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)
                    z: 3

                    Text {
                        id: previewLabel
                        anchors.centerIn: parent
                        text: root.player.formatDuration(Math.round(root.player.length * previewPill.previewRatio))
                        color: root.textColor
                        font.pixelSize: 9
                        font.bold: true
                        font.family: "monospace"
                    }
                }

                MouseArea {
                    id: progressMouse
                    anchors.fill: parent
                    anchors.topMargin: -4
                    anchors.bottomMargin: -4
                    enabled: progressContainer.seekEnabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    function ratioAt(mx) {
                        return Math.max(0, Math.min(1, mx / width));
                    }

                    onPressed: mouse => {
                        progressContainer.scrubRatio = ratioAt(mouse.x);
                        progressContainer.hoverRatio = progressContainer.scrubRatio;
                    }
                    onPositionChanged: mouse => {
                        const r = ratioAt(mouse.x);
                        progressContainer.hoverRatio = r;
                        if (pressed) {
                            progressContainer.scrubRatio = r;
                        }
                    }
                    onReleased: mouse => {
                        const r = ratioAt(mouse.x);
                        progressContainer.scrubRatio = r;
                        root.player.seekTo(Math.round(root.player.length * r));
                    }
                    onWheel: wheel => {
                        const step = wheel.angleDelta.y > 0 ? 5000 : -5000;
                        root.player.seekTo(root.player.position + step);
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: -2
                Text {
                    text: progressMouse.pressed
                          ? root.player.formatDuration(Math.round(root.player.length * progressContainer.scrubRatio))
                          : root.player.formattedPosition
                    color: root.accentColor
                    font.pixelSize: 10
                    font.family: "monospace"
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.player.formattedLength
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.55)
                    font.pixelSize: 10
                    font.family: "monospace"
                }
            }

            // Centred transport controls
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 2
                spacing: 10

                IconButton {
                    size: 28
                    source: "media-skip-backward"
                    text: qsTr("Previous")
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onClicked: root.player.previous()
                }
                IconButton {
                    size: 32
                    primary: true
                    source: root.player.playing ? "media-playback-pause" : "media-playback-start"
                    text: qsTr("Play / Pause")
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onClicked: root.player.playPause()
                }
                IconButton {
                    size: 28
                    source: "media-skip-forward"
                    text: qsTr("Next")
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onClicked: root.player.next()
                }
            }

            // Volume row
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 1
                spacing: 8

                IconButton {
                    size: 22
                    source: root.volume.iconName
                    text: root.volume.muted ? qsTr("Unmute") : qsTr("Mute")
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onClicked: root.volume.toggleMute()
                }

                Slider {
                    id: volumeSlider
                    Layout.preferredWidth: 132
                    from: 0
                    to: 100
                    stepSize: 1
                    value: root.volume.volume
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onMoved: root.volume.setVolume(Math.round(value))
                }

                Text {
                    Layout.preferredWidth: 30
                    horizontalAlignment: Text.AlignRight
                    text: root.volume.volume + "%"
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.72)
                    font.pixelSize: 10
                    font.family: "monospace"
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // ---------- Page 1: Quick Timer ----------
    ColumnLayout {
        id: timerView
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 10
        anchors.bottomMargin: 12
        spacing: 6
        opacity: root.activePage === 1 ? 1.0 : 0.0
        visible: opacity > 0.01
        enabled: root.activePage === 1

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 78
            spacing: 4

            Repeater {
                model: [
                    { label: qsTr("Timer"), idx: 0 },
                    { label: qsTr("Pomodoro"), idx: 1 },
                    { label: qsTr("Stopwatch"), idx: 2 }
                ]

                delegate: Rectangle {
                    id: timerModeChip
                    required property var modelData
                    readonly property bool active: root.timerModel.mode === modelData.idx

                    implicitWidth: tmText.implicitWidth + 10
                    implicitHeight: 20
                    radius: 10
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                           : (tmMouse.containsMouse
                              ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                              : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06))
                    border.width: 1
                    border.color: active
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                    Text {
                        id: tmText
                        anchors.centerIn: parent
                        text: timerModeChip.modelData.label
                        color: timerModeChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        font.pixelSize: 9
                        font.bold: timerModeChip.active
                    }

                    MouseArea {
                        id: tmMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.timerModel.setMode(timerModeChip.modelData.idx)
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                text: root.timerModel.statusLabel
                color: root.timerModel.running ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.55)
                font.pixelSize: 10
                font.bold: root.timerModel.running
            }
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 12

            Rectangle {
                implicitWidth: 32
                implicitHeight: 24
                radius: 12
                color: minusMouse.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
                                                : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.07)
                Text {
                    anchors.centerIn: parent
                    text: "-1m"
                    color: root.textColor
                    font.pixelSize: 10
                    font.bold: true
                }
                MouseArea {
                    id: minusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.timerModel.adjustSeconds(-60)
                }
            }

            Text {
                text: root.timerModel.formatted
                color: root.timerModel.running ? root.accentColor : root.textColor
                font.pixelSize: 28
                font.bold: true
                font.family: "monospace"
            }

            Rectangle {
                implicitWidth: 32
                implicitHeight: 24
                radius: 12
                color: plusMouse.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14)
                                               : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.07)
                Text {
                    anchors.centerIn: parent
                    text: "+1m"
                    color: root.textColor
                    font.pixelSize: 10
                    font.bold: true
                }
                MouseArea {
                    id: plusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.timerModel.adjustSeconds(60)
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            IconButton {
                size: 30
                primary: true
                source: root.timerModel.running ? "chronometer-pause" : "chronometer-start"
                text: root.timerModel.running ? qsTr("Pause") : qsTr("Start")
                accentColor: root.accentColor
                textColor: root.textColor
                onClicked: root.timerModel.toggle()
            }

            IconButton {
                size: 28
                source: "chronometer-reset"
                text: qsTr("Reset")
                accentColor: root.accentColor
                textColor: root.textColor
                onClicked: root.timerModel.reset()
            }

            Repeater {
                model: [1, 5, 15, 25]

                delegate: Rectangle {
                    id: minChip
                    required property int modelData
                    readonly property bool active: !root.timerModel.running && root.timerModel.totalSeconds === modelData * 60

                    implicitWidth: minLabel.implicitWidth + 12
                    implicitHeight: 22
                    radius: 11
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                           : (minMouse.containsMouse
                              ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                              : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06))
                    border.width: 1
                    border.color: active
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                    Text {
                        id: minLabel
                        anchors.centerIn: parent
                        text: minChip.modelData + "m"
                        color: minChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.85)
                        font.pixelSize: 10
                        font.bold: minChip.active
                    }

                    MouseArea {
                        id: minMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.timerModel.setMinutes(minChip.modelData)
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }

    // ---------- Page 2: Settings (Gap & Look + Section 3 Activities) ----------
    ColumnLayout {
        id: settingsView
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 6
        opacity: root.activePage === 2 ? 1.0 : 0.0
        visible: opacity > 0.01
        enabled: root.activePage === 2

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Segmented sub-tab header
        RowLayout {
            z: 2
            Layout.fillWidth: true
            Layout.leftMargin: 78
            Layout.preferredHeight: 22
            Layout.alignment: Qt.AlignTop
            spacing: 6

            Repeater {
                model: [
                    { label: qsTr("Gap & Look"), idx: 0 },
                    { label: qsTr("Activities"), idx: 1 },
                    { label: qsTr("Tray"), idx: 2 },
                    { label: qsTr("Notifs"), idx: 3 }
                ]

                delegate: Rectangle {
                    id: tabChip
                    required property var modelData
                    readonly property bool active: root.settingsTab === modelData.idx

                    implicitWidth: tabText.implicitWidth + 14
                    implicitHeight: 22
                    radius: 11
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                           : (tabMouse.containsMouse
                              ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                              : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.05))
                    border.width: 1
                    border.color: active
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                    Text {
                        id: tabText
                        anchors.centerIn: parent
                        text: tabChip.modelData.label
                        color: tabChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        font.pixelSize: 11
                        font.bold: tabChip.active
                    }

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.settingsTab = tabChip.modelData.idx
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: root.settingsTab === 0
                text: root.config.topGap + " px"
                color: root.accentColor
                font.pixelSize: 11
                font.bold: true
                font.family: "monospace"
            }
        }

        // Sub-tab 0: Gap, Theme, Outline, Opacity, Hover, Custom Hex Picker
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            spacing: 4
            visible: root.settingsTab === 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: qsTr("Gap")
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.65)
                    font.pixelSize: 10
                    Layout.preferredWidth: 38
                }

                Slider {
                    id: gapSlider
                    Layout.fillWidth: true
                    from: 0
                    to: 48
                    stepSize: 1
                    wheelStep: 1
                    value: root.config.topGap
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onMoved: root.config.topGap = Math.round(value)
                }

                Rectangle {
                    id: alignChip
                    visible: root.config.hasTopPanel
                    readonly property bool active: root.config.alignTopPanel

                    implicitWidth: alignText.implicitWidth + 10
                    implicitHeight: 20
                    radius: 10
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
                    border.width: 1
                    border.color: active
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)

                    Text {
                        id: alignText
                        anchors.centerIn: parent
                        text: qsTr("Align Panel")
                        color: alignChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        font.pixelSize: 10
                        font.bold: alignChip.active
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.config.alignTopPanel = !root.config.alignTopPanel
                    }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 6

                Repeater {
                    model: (root.config.hasTopPanel && root.config.alignTopPanel)
                           ? [
                               { label: qsTr("Touch (34)"), value: 34 },
                               { label: qsTr("Subtle (38)"), value: 38 },
                               { label: qsTr("Medium (42)"), value: 42 },
                               { label: qsTr("Airy (46)"), value: 46 }
                           ]
                           : [
                               { label: qsTr("Flush (0)"), value: 0 },
                               { label: qsTr("Tight (20)"), value: 20 },
                               { label: qsTr("Subtle (26)"), value: 26 },
                               { label: qsTr("Island (34)"), value: 34 }
                           ]

                    delegate: Rectangle {
                        id: presetChip
                        required property var modelData
                        readonly property bool active: root.config.topGap === modelData.value

                        implicitWidth: presetText.implicitWidth + 12
                        implicitHeight: 20
                        radius: 10
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                               : (presetMouse.containsMouse
                                  ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06))
                        border.width: 1
                        border.color: active
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                        Text {
                            id: presetText
                            anchors.centerIn: parent
                            text: presetChip.modelData.label
                            color: presetChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.82)
                            font.pixelSize: 10
                            font.bold: presetChip.active
                        }

                        MouseArea {
                            id: presetMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.config.topGap = presetChip.modelData.value
                        }
                    }
                }
            }

            // Theme, Hover-to-open, Opacity row
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { label: qsTr("Dark"), mode: 0 },
                        { label: qsTr("Wall"), mode: 1 },
                        { label: qsTr("Custom"), mode: 2 }
                    ]

                    delegate: Rectangle {
                        id: modeChip
                        required property var modelData
                        readonly property bool active: root.config.colorMode === modelData.mode

                        implicitWidth: modeText.implicitWidth + 10
                        implicitHeight: 20
                        radius: 10
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                               : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
                        border.width: 1
                        border.color: active
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                        Text {
                            id: modeText
                            anchors.centerIn: parent
                            text: modeChip.modelData.label
                            color: modeChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                            font.pixelSize: 10
                            font.bold: modeChip.active
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.config.colorMode = modeChip.modelData.mode
                        }
                    }
                }

                Rectangle {
                    id: outlineChip
                    visible: root.config.colorMode === 0
                    readonly property bool active: root.config.darkOutline

                    implicitWidth: outlineText.implicitWidth + 10
                    implicitHeight: 20
                    radius: 10
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
                    border.width: 1
                    border.color: active
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                    Text {
                        id: outlineText
                        anchors.centerIn: parent
                        text: qsTr("Outline")
                        color: outlineChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        font.pixelSize: 10
                        font.bold: outlineChip.active
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.config.darkOutline = !root.config.darkOutline
                    }
                }

                Rectangle {
                    id: hoverChip
                    readonly property bool active: root.config.hoverToOpen

                    implicitWidth: hoverChipText.implicitWidth + 10
                    implicitHeight: 20
                    radius: 10
                    color: active
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
                    border.width: 1
                    border.color: active
                                  ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                    Text {
                        id: hoverChipText
                        anchors.centerIn: parent
                        text: qsTr("Hover")
                        color: hoverChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                        font.pixelSize: 10
                        font.bold: hoverChip.active
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.config.hoverToOpen = !root.config.hoverToOpen
                    }
                }

                Slider {
                    id: opacitySlider
                    Layout.fillWidth: true
                    from: 35
                    to: 100
                    stepSize: 1
                    value: Math.round(root.config.opacity * 100)
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onMoved: root.config.opacity = Math.round(value) / 100.0
                }

                Text {
                    text: Math.round(root.config.opacity * 100) + "%"
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.65)
                    font.pixelSize: 10
                    font.family: "monospace"
                }
            }

            // Custom Hex Color Picker (visible when colorMode === Custom)
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: root.config.colorMode === 2

                readonly property color targetColor: {
                    if (root.colorTarget === 1) return root.config.customAccent;
                    if (root.colorTarget === 2) return root.config.customTextColor;
                    return root.config.customColor;
                }

                // Target selector: Bg / Acc / Font
                Repeater {
                    model: [
                        { label: qsTr("Bg"), idx: 0 },
                        { label: qsTr("Acc"), idx: 1 },
                        { label: qsTr("Font"), idx: 2 }
                    ]

                    delegate: Rectangle {
                        id: targetChip
                        required property var modelData
                        readonly property bool active: root.colorTarget === modelData.idx

                        implicitWidth: targetChipText.implicitWidth + 8
                        implicitHeight: 20
                        radius: 10
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                               : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
                        border.width: 1
                        border.color: active
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                        Text {
                            id: targetChipText
                            anchors.centerIn: parent
                            text: targetChip.modelData.label
                            color: targetChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                            font.pixelSize: 10
                            font.bold: targetChip.active
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.colorTarget = targetChip.modelData.idx
                        }
                    }
                }

                // Interactive Hue spectrum bar
                Rectangle {
                    id: hueBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 14
                    radius: 7
                    border.width: 1
                    border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.00; color: "#ff2a2a" }
                        GradientStop { position: 0.17; color: "#facc15" }
                        GradientStop { position: 0.33; color: "#4ade80" }
                        GradientStop { position: 0.50; color: "#22d3ee" }
                        GradientStop { position: 0.67; color: "#3b82f6" }
                        GradientStop { position: 0.83; color: "#c084fc" }
                        GradientStop { position: 1.00; color: "#ff2a2a" }
                    }

                    MouseArea {
                        id: hueMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor

                        function pickAt(mx) {
                            const h = Math.max(0, Math.min(0.999, mx / width));
                            if (root.colorTarget === 1) {
                                root.config.customAccent = Qt.hsva(h, 0.82, 0.95, 1.0);
                            } else if (root.colorTarget === 2) {
                                root.config.customTextColor = Qt.hsva(h, 0.45, 0.96, 1.0);
                            } else {
                                root.config.customColor = Qt.hsva(h, 0.52, 0.18, 1.0);
                            }
                        }

                        onPressed: mouse => pickAt(mouse.x)
                        onPositionChanged: mouse => { if (pressed) pickAt(mouse.x); }
                    }
                }

                // Quick swatches
                Repeater {
                    model: root.colorTarget === 1
                           ? ["#ff6b45", "#60a5fa", "#4ade80", "#c084fc"]
                           : (root.colorTarget === 2
                              ? ["#f5f5f7", "#16161a", "#fde68a", "#bae6fd"]
                              : ["#111115", "#191526", "#0e1f1c", "#241418"])

                    delegate: Rectangle {
                        id: swatchDot
                        required property string modelData
                        width: 14
                        height: 14
                        radius: 7
                        color: modelData
                        border.width: 1.5
                        border.color: (swatchMouse.containsMouse || hexInput.text.toLowerCase() === modelData)
                                      ? root.textColor
                                      : Qt.rgba(1, 1, 1, 0.25)

                        MouseArea {
                            id: swatchMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.colorTarget === 1) {
                                    root.config.setCustomAccentHex(swatchDot.modelData);
                                } else if (root.colorTarget === 2) {
                                    root.config.setCustomTextColorHex(swatchDot.modelData);
                                } else {
                                    root.config.setCustomColorHex(swatchDot.modelData);
                                }
                            }
                        }
                    }
                }

                // Hex input (#RRGGBB) with live swatch preview
                Rectangle {
                    id: hexBox
                    readonly property string formattedHex: {
                        const c = root.colorTarget === 1
                            ? root.config.customAccent
                            : (root.colorTarget === 2 ? root.config.customTextColor : root.config.customColor);
                        const hex2 = v => {
                            const s = Math.round(v * 255).toString(16);
                            return s.length < 2 ? "0" + s : s;
                        };
                        return "#" + hex2(c.r) + hex2(c.g) + hex2(c.b);
                    }
                    implicitWidth: 74
                    implicitHeight: 20
                    radius: 10
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
                    border.width: 1
                    border.color: hexInput.activeFocus
                                  ? root.accentColor
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.18)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 5
                        anchors.rightMargin: 5
                        spacing: 4

                        Rectangle {
                            Layout.preferredWidth: 10
                            Layout.preferredHeight: 10
                            radius: 5
                            color: root.colorTarget === 1
                                ? root.config.customAccent
                                : (root.colorTarget === 2 ? root.config.customTextColor : root.config.customColor)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.30)
                        }

                        TextInput {
                            id: hexInput
                            Layout.fillWidth: true
                            color: root.textColor
                            font.pixelSize: 10
                            font.family: "monospace"
                            maximumLength: 7
                            selectByMouse: true
                            clip: true
                            validator: RegularExpressionValidator {
                                regularExpression: /^#?[0-9A-Fa-f]{0,6}$/
                            }
                            text: hexBox.formattedHex

                            function applyHex(val) {
                                if (root.colorTarget === 1) {
                                    root.config.setCustomAccentHex(val);
                                } else if (root.colorTarget === 2) {
                                    root.config.setCustomTextColorHex(val);
                                } else {
                                    root.config.setCustomColorHex(val);
                                }
                            }

                            onTextEdited: {
                                const clean = text.startsWith("#") ? text.slice(1) : text;
                                if (clean.length === 6) {
                                    applyHex(clean);
                                }
                            }
                            onAccepted: {
                                applyHex(text);
                                focus = false;
                            }
                        }
                    }

                    Binding {
                        target: hexInput
                        property: "text"
                        value: hexBox.formattedHex
                        when: !hexInput.activeFocus
                        restoreMode: Binding.RestoreBindingOrValue
                    }
                }
            }

            // Display / Monitor Picker (always visible across all color modes)
            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                Text {
                    text: qsTr("Display")
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.62)
                    font.pixelSize: 10
                    Layout.preferredWidth: 42
                }

                Repeater {
                    model: {
                        const list = [
                            { label: qsTr("Primary"), value: "" },
                            { label: qsTr("Active"), value: "active" }
                        ];
                        if (root.screenInfo && root.screenInfo.availableScreens) {
                            for (let i = 0; i < root.screenInfo.availableScreens.length; ++i) {
                                const name = root.screenInfo.availableScreens[i];
                                list.push({ label: name, value: name });
                            }
                        }
                        return list;
                    }

                    delegate: Rectangle {
                        id: monChip
                        required property var modelData
                        readonly property bool active: root.config.preferredScreen === modelData.value

                        implicitWidth: monText.implicitWidth + 10
                        implicitHeight: 19
                        radius: 9.5
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                               : (monMouse.containsMouse
                                  ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06))
                        border.width: 1
                        border.color: active
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                        Text {
                            id: monText
                            anchors.centerIn: parent
                            text: monChip.modelData.label
                            color: monChip.active ? root.accentColor : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                            font.pixelSize: 9
                            font.bold: monChip.active
                        }

                        MouseArea {
                            id: monMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.config.preferredScreen = monChip.modelData.value
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Item { Layout.fillHeight: true }
        }

        // Sub-tab 1: Section 3 Live Activities Toggles
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            columns: 2
            rowSpacing: 4
            columnSpacing: 5
            visible: root.settingsTab === 1

            Repeater {
                model: [
                    {
                        key: "hud",
                        title: qsTr("Vol & Bright HUD"),
                        desc: qsTr("Level bar in the notch"),
                        enabled: root.config.hudEnabled
                    },
                    {
                        key: "timer",
                        title: qsTr("Timer / Pomodoro"),
                        desc: qsTr("Countdown & stopwatch"),
                        enabled: root.config.timerEnabled
                    },
                    {
                        key: "alerts",
                        title: qsTr("Battery & BT Alerts"),
                        desc: qsTr("Charger & device pills"),
                        enabled: root.config.systemAlertsEnabled
                    },
                    {
                        key: "privacy",
                        title: qsTr("Mic / Cam / Rec"),
                        desc: qsTr("PipeWire privacy dots"),
                        enabled: root.config.privacyEnabled
                    },
                    {
                        key: "weather",
                        title: qsTr("Calendar Weather"),
                        desc: qsTr("Live temp in calendar"),
                        enabled: root.config.weatherEnabled
                    },
                    {
                        key: "kdeconnect",
                        title: qsTr("KDE Connect"),
                        desc: qsTr("Phone battery & ring"),
                        enabled: root.config.kdeConnectEnabled
                    }
                ]

                delegate: Rectangle {
                    id: actRow
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 8
                    color: actMouse.containsMouse
                           ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.04)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 4

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: actRow.modelData.title
                                color: root.textColor
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: actRow.modelData.desc
                                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.55)
                                font.pixelSize: 8
                                elide: Text.ElideRight
                            }
                        }

                        ToggleSwitch {
                            Layout.alignment: Qt.AlignVCenter
                            checked: actRow.modelData.enabled
                            interactive: false
                            accentColor: root.accentColor
                            textColor: root.textColor
                        }
                    }

                    MouseArea {
                        id: actMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (actRow.modelData.key === "hud") {
                                root.config.hudEnabled = !root.config.hudEnabled;
                            } else if (actRow.modelData.key === "timer") {
                                root.config.timerEnabled = !root.config.timerEnabled;
                            } else if (actRow.modelData.key === "alerts") {
                                root.config.systemAlertsEnabled = !root.config.systemAlertsEnabled;
                            } else if (actRow.modelData.key === "privacy") {
                                root.config.privacyEnabled = !root.config.privacyEnabled;
                            } else if (actRow.modelData.key === "weather") {
                                root.config.weatherEnabled = !root.config.weatherEnabled;
                            } else if (actRow.modelData.key === "kdeconnect") {
                                root.config.kdeConnectEnabled = !root.config.kdeConnectEnabled;
                            }
                        }
                    }
                }
            }

            Item {
                Layout.columnSpan: 2
                Layout.fillHeight: true
            }
        }

        // Sub-tab 2: System tray bar + panel placement
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            spacing: 6
            visible: root.settingsTab === 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ToggleSwitch {
                    checked: root.config.trayEnabled
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.config.trayEnabled = !root.config.trayEnabled
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Show system tray bar")
                        color: root.textColor
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Quick controls attached under the island")
                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.55)
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 5

                Text {
                    Layout.preferredWidth: 58
                    text: qsTr("Placement")
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.6)
                    font.pixelSize: 10
                    verticalAlignment: Text.AlignVCenter
                }

                Repeater {
                    model: [
                        { label: qsTr("Below"), idx: 0, icon: "arrow-down-symbolic" },
                        { label: qsTr("Left"), idx: 1, icon: "arrow-left-symbolic" },
                        { label: qsTr("Right"), idx: 2, icon: "arrow-right-symbolic" }
                    ]

                    delegate: Rectangle {
                        id: dirChip
                        required property var modelData
                        readonly property bool active: root.config.trayDirection === modelData.idx

                        implicitWidth: dirRow.width + 12
                        implicitHeight: 20
                        radius: 10
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                               : (dirMouse.containsMouse
                                  ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06))
                        border.width: 1
                        border.color: active
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                        Row {
                            id: dirRow
                            anchors.centerIn: parent
                            spacing: 4

                            Kirigami.Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12
                                height: 12
                                source: dirChip.modelData.icon
                                color: dirChip.active ? root.accentColor
                                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.75)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: dirChip.modelData.label
                                color: dirChip.active
                                       ? root.accentColor
                                       : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                                font.pixelSize: 10
                                font.bold: dirChip.active
                            }
                        }

                        MouseArea {
                            id: dirMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.config.trayDirection = dirChip.modelData.idx
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Text {
                Layout.fillWidth: true
                text: qsTr("The category buttons dock on this side of the island. Below: the panel stays centred under the island. Left/right: panels align with the volume button. A spring animation runs on open.")
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.45)
                font.pixelSize: 9
                wrapMode: Text.WordWrap
            }

            Item { Layout.fillHeight: true }
        }

        // Sub-tab 3: Notifications bell placement + context panel
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            spacing: 6
            visible: root.settingsTab === 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ToggleSwitch {
                    checked: root.config.notificationsEnabled
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.config.notificationsEnabled = !root.config.notificationsEnabled
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Show notification alerts")
                        color: root.textColor
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Bell alert on closed island, full context on open")
                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.55)
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ToggleSwitch {
                    checked: root.config.disableNotificationPopups
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.config.disableNotificationPopups = !root.config.disableNotificationPopups
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Disable default Notification popups")
                        color: root.textColor
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Only the island shows alerts; Plasma popup banners stay hidden")
                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.55)
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 5

                Text {
                    Layout.preferredWidth: 58
                    text: qsTr("Placement")
                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.6)
                    font.pixelSize: 10
                    verticalAlignment: Text.AlignVCenter
                }

                Repeater {
                    model: [
                        { label: qsTr("Below"), idx: 0, icon: "arrow-down-symbolic" },
                        { label: qsTr("Left"), idx: 1, icon: "arrow-left-symbolic" },
                        { label: qsTr("Right"), idx: 2, icon: "arrow-right-symbolic" }
                    ]

                    delegate: Rectangle {
                        id: notifDirChip
                        required property var modelData
                        readonly property bool active: root.config.notificationDirection === modelData.idx

                        implicitWidth: notifDirRow.width + 12
                        implicitHeight: 20
                        radius: 10
                        color: active
                               ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                               : (notifDirMouse.containsMouse
                                  ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
                                  : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06))
                        border.width: 1
                        border.color: active
                                      ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                                      : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

                        Row {
                            id: notifDirRow
                            anchors.centerIn: parent
                            spacing: 4

                            Kirigami.Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12
                                height: 12
                                source: notifDirChip.modelData.icon
                                color: notifDirChip.active ? root.accentColor
                                                           : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.75)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: notifDirChip.modelData.label
                                color: notifDirChip.active
                                       ? root.accentColor
                                       : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.80)
                                font.pixelSize: 10
                                font.bold: notifDirChip.active
                            }
                        }

                        MouseArea {
                            id: notifDirMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.config.notificationDirection = notifDirChip.modelData.idx
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // ---------- upper-left toolbar: gear settings + timer + notifications ----------
    IconButton {
        id: gearButton
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 10
        anchors.topMargin: 8
        z: 3
        size: 22
        primary: root.activePage === 2
        source: "settings-configure"
        text: root.activePage === 2 ? qsTr("Back to Media") : qsTr("Settings")
        accentColor: root.accentColor
        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
        onClicked: root.activePage = (root.activePage === 2 ? 0 : 2)
    }

    IconButton {
        id: timerButton
        anchors.left: gearButton.right
        anchors.top: parent.top
        anchors.leftMargin: 4
        anchors.topMargin: 8
        z: 3
        size: 22
        visible: root.config.timerEnabled
        primary: root.activePage === 1 || root.timerModel.running
        source: "chronometer"
        text: root.activePage === 1 ? qsTr("Back to Media") : qsTr("Quick Timer")
        accentColor: root.accentColor
        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
        onClicked: root.activePage = (root.activePage === 1 ? 0 : 1)
    }

    IconButton {
        id: calendarButton
        anchors.left: timerButton.visible ? timerButton.right : gearButton.right
        anchors.top: parent.top
        anchors.leftMargin: 4
        anchors.topMargin: 8
        z: 3
        size: 22
        primary: root.calendarPanelOpen
        source: "view-calendar-symbolic"
        text: root.calendarPanelOpen ? qsTr("Hide Calendar") : qsTr("Calendar")
        accentColor: root.accentColor
        textColor: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.78)
        onClicked: root.toggleCalendarRequested()
    }

    // Keep sliders in sync without fighting user drags
    Binding {
        target: volumeSlider
        property: "value"
        value: root.volume.volume
        when: !volumeSlider.pressed
        restoreMode: Binding.RestoreBindingOrValue
    }

    Binding {
        target: gapSlider
        property: "value"
        value: root.config.topGap
        when: !gapSlider.pressed
        restoreMode: Binding.RestoreBindingOrValue
    }

    Binding {
        target: opacitySlider
        property: "value"
        value: Math.round(root.config.opacity * 100)
        when: !opacitySlider.pressed
        restoreMode: Binding.RestoreBindingOrValue
    }
}
