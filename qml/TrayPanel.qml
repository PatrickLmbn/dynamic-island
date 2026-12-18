pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Full system-tray settings panel shown below the island. Header + one of
// five detail sections (audio, Bluetooth, networks, power, status items).
Item {
    id: root

    required property var config
    required property var audio
    required property var network
    required property var bluetooth
    required property var power
    required property var statuses
    required property var notifications

    property int section: 0
    property bool audioDevices: true
    property bool configuringEntries: false
    property string networkSearch: ""
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    signal closeRequested
    signal openSettingsRequested(int section)
    signal switchSectionRequested(int section)

    onSectionChanged: {
        if (section !== 4) {
            configuringEntries = false;
        }
    }

    readonly property int safeSection: Math.max(0, Math.min(4, section))
    readonly property var sectionTitles: [
        qsTr("Audio Volume"),
        qsTr("Bluetooth"),
        qsTr("Networks"),
        qsTr("Power & Battery"),
        qsTr("Status and Notifications")
    ]
    readonly property var sectionIcons: [
        "audio-volume-high-symbolic",
        "network-bluetooth-activated-symbolic",
        "network-wireless-symbolic",
        "battery-good-symbolic",
        "notification-active-symbolic"
    ]

    function tint(alpha) {
        return Qt.rgba(textColor.r, textColor.g, textColor.b, alpha);
    }

    function accent(alpha) {
        return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, alpha);
    }

    function formatRate(bytesPerSecond) {
        if (bytesPerSecond >= 1048576) {
            return (bytesPerSecond / 1048576).toFixed(1) + " MB/s";
        }
        if (bytesPerSecond >= 1024) {
            return (bytesPerSecond / 1024).toFixed(1) + " KB/s";
        }
        return Math.round(bytesPerSecond) + " B/s";
    }

    function isConnectedDevice(device) {
        return device && device.connected === true;
    }

    width: 440
    height: 460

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
            Layout.preferredWidth: 17
            Layout.preferredHeight: 17
            source: root.sectionIcons[root.safeSection]
            color: root.accentColor
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: (root.section === 4 && root.configuringEntries)
                  ? qsTr("System Tray Entries")
                  : root.sectionTitles[root.safeSection]
            color: root.textColor
            font.pixelSize: 15
            font.bold: true
            elide: Text.ElideRight
        }

        // Plasma-style Configure Entries toggle (only on Status & Tray section)
        Rectangle {
            visible: root.section === 4
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: entriesBtnRow.width + 12
            implicitHeight: 22
            radius: 11
            color: root.configuringEntries
                   ? root.accent(0.24)
                   : (entriesBtnMouse.containsMouse ? root.tint(0.10) : root.tint(0.05))
            border.width: 1
            border.color: root.configuringEntries ? root.accent(0.55) : root.tint(0.10)

            Row {
                id: entriesBtnRow
                anchors.centerIn: parent
                spacing: 4

                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11
                    height: 11
                    source: root.configuringEntries ? "view-grid-symbolic" : "view-list-icons"
                    color: root.configuringEntries ? root.accentColor : root.tint(0.78)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.configuringEntries ? qsTr("Icons") : qsTr("Entries")
                    color: root.configuringEntries ? root.accentColor : root.tint(0.82)
                    font.pixelSize: 10
                    font.bold: root.configuringEntries
                }
            }

            MouseArea {
                id: entriesBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.configuringEntries = !root.configuringEntries
            }
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 22
            pulseOnClick: true
            source: "settings-configure"
            text: qsTr("Open system settings")
            accentColor: root.accentColor
            textColor: root.tint(0.72)
            onClicked: root.openSettingsRequested(root.section)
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

    // =====================================================================
    // 0 — Audio Volume
    // =====================================================================
    Item {
        id: audioSection
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 4
        visible: root.section === 0

        RowLayout {
            id: audioTabs
            anchors.left: parent.left
            anchors.top: parent.top
            spacing: 5

            Repeater {
                model: [
                    { label: qsTr("Devices"), idx: 0 },
                    { label: qsTr("Applications"), idx: 1 }
                ]

                delegate: Rectangle {
                    id: audioTab
                    required property var modelData
                    readonly property bool active: (root.audioDevices ? 0 : 1) === modelData.idx
                    implicitWidth: audioTabText.implicitWidth + 16
                    implicitHeight: 22
                    radius: 11
                    color: active ? root.accent(0.22)
                                 : (audioTabMouse.containsMouse ? root.tint(0.10) : root.tint(0.04))
                    border.width: 1
                    border.color: active ? root.accent(0.5) : root.tint(0.10)

                    Text {
                        id: audioTabText
                        anchors.centerIn: parent
                        text: audioTab.modelData.label
                        color: audioTab.active ? root.accentColor : root.tint(0.8)
                        font.pixelSize: 10
                        font.bold: audioTab.active
                    }

                    MouseArea {
                        id: audioTabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.audioDevices = (audioTab.modelData.idx === 0)
                    }
                }
            }
        }

        // Devices
        Flickable {
            id: audioDevicesView
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: audioTabs.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: 6
            visible: root.audioDevices
            clip: true
            contentWidth: width
            contentHeight: audioDevicesColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: audioDevicesColumn
                width: parent.width
                spacing: 2

                Text {
                    Layout.topMargin: 2
                    Layout.leftMargin: 2
                    text: qsTr("Output Devices")
                    color: root.tint(0.55)
                    font.pixelSize: 10
                    font.bold: true
                }

                Repeater {
                    model: root.audio.sinks

                    delegate: Rectangle {
                        id: sinkRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        radius: 10
                        color: sinkMouse.containsMouse ? root.tint(0.05) : "transparent"

                        MouseArea {
                            id: sinkMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.audio.setDefaultSink(sinkRow.modelData.name)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            anchors.topMargin: 5
                            anchors.bottomMargin: 5
                            spacing: 1

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: sinkRow.modelData.isDefault ? root.accentColor : "transparent"
                                    border.width: 1.5
                                    border.color: sinkRow.modelData.isDefault ? root.accentColor : root.tint(0.35)

                                    Rectangle {
                                        anchors.centerIn: parent
                                        visible: sinkRow.modelData.isDefault
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: root.surfaceColor
                                    }
                                }

                                Kirigami.Icon {
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    source: sinkRow.modelData.icon
                                    color: root.tint(0.8)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: sinkRow.modelData.description
                                    color: root.textColor
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                IconButton {
                                    size: 18
                                    source: sinkRow.modelData.muted ? "audio-volume-muted-symbolic"
                                                                    : "audio-volume-high-symbolic"
                                    text: sinkRow.modelData.muted ? qsTr("Unmute") : qsTr("Mute")
                                    accentColor: root.accentColor
                                    textColor: sinkRow.modelData.muted ? "#f87171" : root.tint(0.75)
                                    onClicked: root.audio.toggleSinkMute(sinkRow.modelData.index)
                                }

                                Slider {
                                    id: sinkSlider
                                    Layout.fillWidth: true
                                    from: 0
                                    to: root.audio.raiseMaxVolume ? 150 : 100
                                    stepSize: 1
                                    accentColor: root.accentColor
                                    textColor: root.textColor
                                    onMoved: root.audio.setSinkVolume(sinkRow.modelData.index, Math.round(value))

                                    Binding on value {
                                        value: sinkRow.modelData.volume
                                        when: !sinkSlider.pressed
                                        restoreMode: Binding.RestoreBindingOrValue
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                    text: sinkRow.modelData.volume + "%"
                                    color: root.tint(0.72)
                                    font.pixelSize: 10
                                    font.family: "monospace"
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.topMargin: 6
                    Layout.leftMargin: 2
                    text: qsTr("Input Devices")
                    color: root.tint(0.55)
                    font.pixelSize: 10
                    font.bold: true
                }

                Repeater {
                    model: root.audio.sources

                    delegate: Rectangle {
                        id: sourceRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        radius: 10
                        color: sourceMouse.containsMouse ? root.tint(0.05) : "transparent"

                        MouseArea {
                            id: sourceMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.audio.setDefaultSource(sourceRow.modelData.name)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            anchors.topMargin: 5
                            anchors.bottomMargin: 5
                            spacing: 1

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: sourceRow.modelData.isDefault ? root.accentColor : "transparent"
                                    border.width: 1.5
                                    border.color: sourceRow.modelData.isDefault ? root.accentColor : root.tint(0.35)

                                    Rectangle {
                                        anchors.centerIn: parent
                                        visible: sourceRow.modelData.isDefault
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: root.surfaceColor
                                    }
                                }

                                Kirigami.Icon {
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    source: "audio-input-microphone-symbolic"
                                    color: root.tint(0.8)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: sourceRow.modelData.description
                                    color: root.textColor
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                IconButton {
                                    size: 18
                                    source: sourceRow.modelData.muted ? "microphone-sensitivity-muted-symbolic"
                                                                      : "audio-input-microphone-symbolic"
                                    text: sourceRow.modelData.muted ? qsTr("Unmute") : qsTr("Mute")
                                    accentColor: root.accentColor
                                    textColor: sourceRow.modelData.muted ? "#f87171" : root.tint(0.75)
                                    onClicked: root.audio.toggleSourceMute(sourceRow.modelData.index)
                                }

                                Slider {
                                    id: sourceSlider
                                    Layout.fillWidth: true
                                    from: 0
                                    to: root.audio.raiseMaxVolume ? 150 : 100
                                    stepSize: 1
                                    accentColor: root.accentColor
                                    textColor: root.textColor
                                    onMoved: root.audio.setSourceVolume(sourceRow.modelData.index, Math.round(value))

                                    Binding on value {
                                        value: sourceRow.modelData.volume
                                        when: !sourceSlider.pressed
                                        restoreMode: Binding.RestoreBindingOrValue
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                    text: sourceRow.modelData.volume + "%"
                                    color: root.tint(0.72)
                                    font.pixelSize: 10
                                    font.family: "monospace"
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    ToggleSwitch {
                        checked: root.audio.raiseMaxVolume
                        accentColor: root.accentColor
                        textColor: root.textColor
                        onToggled: root.audio.raiseMaxVolume = !root.audio.raiseMaxVolume
                    }

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Raise maximum volume")
                        color: root.tint(0.72)
                        font.pixelSize: 11
                    }
                }

                Item { Layout.preferredHeight: 8 }
            }
        }

        // Applications
        Flickable {
            id: audioStreamsView
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: audioTabs.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: 6
            visible: !root.audioDevices
            clip: true
            contentWidth: width
            contentHeight: audioStreamsColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: audioStreamsColumn
                width: parent.width
                spacing: 4

                Repeater {
                    model: root.audio.streams

                    delegate: Rectangle {
                        id: streamRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 52
                        radius: 10
                        color: streamMouse.containsMouse ? root.tint(0.05) : "transparent"

                        MouseArea {
                            id: streamMouse
                            anchors.fill: parent
                            hoverEnabled: true
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 1

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                Kirigami.Icon {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    source: streamRow.modelData.icon
                                    color: root.tint(0.85)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: streamRow.modelData.name
                                    color: root.textColor
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                IconButton {
                                    size: 18
                                    source: streamRow.modelData.muted ? "audio-volume-muted-symbolic"
                                                                      : "audio-volume-high-symbolic"
                                    text: streamRow.modelData.muted ? qsTr("Unmute") : qsTr("Mute")
                                    accentColor: root.accentColor
                                    textColor: streamRow.modelData.muted ? "#f87171" : root.tint(0.72)
                                    onClicked: root.audio.toggleStreamMute(streamRow.modelData.index)
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Slider {
                                    id: streamSlider
                                    Layout.fillWidth: true
                                    from: 0
                                    to: root.audio.raiseMaxVolume ? 150 : 100
                                    stepSize: 1
                                    accentColor: root.accentColor
                                    textColor: root.textColor
                                    onMoved: root.audio.setStreamVolume(streamRow.modelData.index, Math.round(value))

                                    Binding on value {
                                        value: streamRow.modelData.volume
                                        when: !streamSlider.pressed
                                        restoreMode: Binding.RestoreBindingOrValue
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                    text: streamRow.modelData.volume + "%"
                                    color: root.tint(0.72)
                                    font.pixelSize: 10
                                    font.family: "monospace"
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    visible: root.audio.streams.length === 0
                    text: qsTr("No applications are playing audio")
                    color: root.tint(0.5)
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                }

                Item { Layout.preferredHeight: 8 }
            }
        }
    }

    // =====================================================================
    // 1 — Bluetooth
    // =====================================================================
    Flickable {
        id: bluetoothSection
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        visible: root.section === 1
        clip: true
        contentWidth: width
        contentHeight: bluetoothColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: bluetoothColumn
            width: parent.width
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                spacing: 8

                Kirigami.Icon {
                    Layout.preferredWidth: 17
                    Layout.preferredHeight: 17
                    source: root.bluetooth.iconName
                    color: root.bluetooth.powered ? root.accentColor : root.tint(0.5)
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Enable Bluetooth")
                    color: root.textColor
                    font.pixelSize: 11
                }

                ToggleSwitch {
                    checked: root.bluetooth.powered
                    interactive: root.bluetooth.available
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.bluetooth.setPowered(!root.bluetooth.powered)
                }
            }

            Text {
                Layout.topMargin: 6
                Layout.leftMargin: 2
                visible: root.bluetooth.powered
                text: qsTr("Connected")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: {
                    const out = [];
                    const list = root.bluetooth.devices;
                    for (let i = 0; i < list.length; ++i) {
                        if (list[i].connected) {
                            out.push(list[i]);
                        }
                    }
                    return out;
                }

                delegate: Rectangle {
                    id: btConnectedRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 10
                    color: btConnectedMouse.containsMouse ? root.tint(0.05) : "transparent"

                    MouseArea {
                        id: btConnectedMouse
                        anchors.fill: parent
                        hoverEnabled: true
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 7
                        spacing: 8

                        Kirigami.Icon {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            source: btConnectedRow.modelData.icon
                            color: root.accentColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: btConnectedRow.modelData.name
                                color: root.textColor
                                font.pixelSize: 11
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: (btConnectedRow.modelData.battery > 0
                                       ? btConnectedRow.modelData.battery + "% Battery · " : "")
                                      + btConnectedRow.modelData.type
                                color: root.tint(0.55)
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }

                        TextButton {
                            readonly property bool isDisconnecting: root.bluetooth.busyAddress === btConnectedRow.modelData.address
                                                                    && root.bluetooth.busyAction === "disconnecting"
                            busy: isDisconnecting
                            text: isDisconnecting ? qsTr("Disconnecting…") : qsTr("Disconnect")
                            accentColor: root.accentColor
                            textColor: root.textColor
                            onClicked: root.bluetooth.disconnectDevice(btConnectedRow.modelData.address)
                        }
                    }
                }
            }

            Text {
                Layout.topMargin: 8
                Layout.leftMargin: 2
                visible: root.bluetooth.powered && root.bluetooth.devices.length > 0
                text: qsTr("Available")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: {
                    const out = [];
                    const list = root.bluetooth.devices;
                    for (let i = 0; i < list.length; ++i) {
                        if (!list[i].connected) {
                            out.push(list[i]);
                        }
                    }
                    return out;
                }

                delegate: Rectangle {
                    id: btAvailableRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 10
                    color: btAvailableMouse.containsMouse ? root.tint(0.05) : "transparent"

                    MouseArea {
                        id: btAvailableMouse
                        anchors.fill: parent
                        hoverEnabled: true
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 7
                        spacing: 8

                        Kirigami.Icon {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            source: btAvailableRow.modelData.icon
                            color: root.tint(0.7)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: btAvailableRow.modelData.name
                                color: root.textColor
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: btAvailableRow.modelData.type
                                color: root.tint(0.55)
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }

                        TextButton {
                            readonly property bool isConnecting: root.bluetooth.busyAddress === btAvailableRow.modelData.address
                                                                 && root.bluetooth.busyAction === "connecting"
                            busy: isConnecting
                            text: isConnecting ? qsTr("Connecting…") : qsTr("Connect")
                            accentColor: root.accentColor
                            textColor: root.textColor
                            onClicked: root.bluetooth.connectDevice(btAvailableRow.modelData.address)
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 10
                visible: !root.bluetooth.powered
                text: root.bluetooth.available ? qsTr("Bluetooth is off")
                                               : qsTr("No Bluetooth adapter found")
                color: root.tint(0.5)
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
            }

            Item { Layout.preferredHeight: 8 }
        }
    }

    // =====================================================================
    // 2 — Networks
    // =====================================================================
    Flickable {
        id: networkSection
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        visible: root.section === 2
        clip: true
        contentWidth: width
        contentHeight: networkColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: networkColumn
            width: parent.width
            spacing: 2
            readonly property int availableCount: Math.max(
                0, root.network.networks.length - (root.network.connected ? 1 : 0))

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                spacing: 8

                Kirigami.Icon {
                    Layout.preferredWidth: 17
                    Layout.preferredHeight: 17
                    source: root.network.iconName
                    color: root.network.wifiEnabled ? root.accentColor : root.tint(0.5)
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Wi-Fi")
                    color: root.textColor
                    font.pixelSize: 11
                }

                ToggleSwitch {
                    checked: root.network.wifiEnabled
                    interactive: root.network.available
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.network.setWifiEnabled(!root.network.wifiEnabled)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.preferredHeight: 28
                radius: 14
                color: root.tint(0.06)
                border.width: 1
                border.color: searchInput.activeFocus ? root.accent(0.6) : root.tint(0.12)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Kirigami.Icon {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        source: "edit-find-symbolic"
                        color: root.tint(0.55)
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        color: root.textColor
                        font.pixelSize: 11
                        selectByMouse: true
                        clip: true
                        text: root.networkSearch
                        onTextChanged: root.networkSearch = text

                        Text {
                            anchors.fill: parent
                            visible: searchInput.text === ""
                            text: qsTr("Search networks…")
                            color: root.tint(0.4)
                            font.pixelSize: 11
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            Text {
                Layout.topMargin: 8
                Layout.leftMargin: 2
                visible: root.network.connected
                text: qsTr("Connected")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Rectangle {
                id: connectedNetworkRow
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                visible: root.network.connected
                radius: 10
                color: root.tint(0.04)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 7
                    anchors.rightMargin: 7
                    spacing: 8

                    Kirigami.Icon {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        source: root.network.iconName
                        color: root.accentColor
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: root.network.ssid
                                  + (root.network.interfaceName !== ""
                                     ? " (" + root.network.interfaceName + ")" : "")
                            color: root.textColor
                            font.pixelSize: 11
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "↓ " + root.formatRate(root.network.rxRate)
                                  + "   ↑ " + root.formatRate(root.network.txRate)
                            color: root.tint(0.55)
                            font.pixelSize: 9
                            font.family: "monospace"
                        }
                    }

                    TextButton {
                        busy: root.network.disconnecting
                        text: root.network.disconnecting ? qsTr("Disconnecting…") : qsTr("Disconnect")
                        accentColor: root.accentColor
                        textColor: root.textColor
                        onClicked: root.network.disconnectNetwork()
                    }
                }
            }

            Text {
                Layout.topMargin: 8
                Layout.leftMargin: 2
                visible: root.network.wifiEnabled
                text: qsTr("Available")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: {
                    const out = [];
                    const list = root.network.networks;
                    const query = root.networkSearch.toLowerCase();
                    if (!root.network.wifiEnabled) {
                        return out;
                    }
                    for (let i = 0; i < list.length; ++i) {
                        const network = list[i];
                        if (network.active) {
                            continue;
                        }
                        if (query !== "" && network.ssid.toLowerCase().indexOf(query) < 0) {
                            continue;
                        }
                        out.push(network);
                    }
                    return out;
                }

                delegate: Rectangle {
                    id: networkRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: 10
                    color: networkMouse.containsMouse ? root.tint(0.05) : "transparent"

                    MouseArea {
                        id: networkMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.network.connectTo(networkRow.modelData.ssid)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 7
                        spacing: 8

                        Kirigami.Icon {
                            Layout.preferredWidth: 17
                            Layout.preferredHeight: 17
                            source: "network-wireless-symbolic"
                            color: root.tint(0.72)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: networkRow.modelData.ssid
                            color: root.textColor
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Kirigami.Icon {
                            Layout.preferredWidth: 12
                            Layout.preferredHeight: 12
                            visible: networkRow.modelData.security !== ""
                            source: "object-locked-symbolic"
                            color: root.tint(0.5)
                        }

                        Text {
                            text: networkRow.modelData.signal + "%"
                            color: root.tint(0.55)
                            font.pixelSize: 9
                            font.family: "monospace"
                        }

                        TextButton {
                            readonly property bool isConnecting: root.network.connectingSsid === networkRow.modelData.ssid
                            busy: isConnecting
                            text: isConnecting ? qsTr("Connecting…") : qsTr("Connect")
                            accentColor: root.accentColor
                            textColor: root.textColor
                            onClicked: root.network.connectTo(networkRow.modelData.ssid)
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 10
                visible: !root.network.wifiEnabled || networkColumn.availableCount === 0
                text: {
                    if (!root.network.wifiEnabled) {
                        return qsTr("Wi-Fi is off");
                    }
                    if (root.network.scanning) {
                        return qsTr("Scanning for networks…");
                    }
                    if (root.networkSearch !== "") {
                        return qsTr("No matching networks");
                    }
                    return qsTr("No other networks found");
                }
                color: root.tint(0.5)
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
            }

            Item { Layout.preferredHeight: 8 }
        }
    }

    // =====================================================================
    // 3 — Power & Battery
    // =====================================================================
    Flickable {
        id: powerSection
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        visible: root.section === 3
        clip: true
        contentWidth: width
        contentHeight: powerColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: powerColumn
            width: parent.width
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Kirigami.Icon {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    source: "speedometer-symbolic"
                    color: root.accentColor
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Power Profile")
                    color: root.textColor
                    font.pixelSize: 11
                }

                Text {
                    text: {
                        const profile = root.power.profile;
                        if (profile === "power-saver") {
                            return qsTr("Power Saver");
                        }
                        if (profile === "balanced") {
                            return qsTr("Balanced");
                        }
                        if (profile === "performance") {
                            return qsTr("Performance");
                        }
                        return profile;
                    }
                    color: root.accentColor
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            Slider {
                id: profileSlider
                Layout.fillWidth: true
                from: 0
                to: Math.max(0, root.power.profiles.length - 1)
                stepSize: 1
                accentColor: root.accentColor
                textColor: root.textColor
                onMoved: {
                    const index = Math.max(0, Math.min(root.power.profiles.length - 1,
                                                        Math.round(value)));
                    if (root.power.profiles.length > 0) {
                        root.power.setProfile(root.power.profiles[index]);
                    }
                }

                Binding on value {
                    value: Math.max(0, root.power.profiles.indexOf(root.power.profile))
                    when: !profileSlider.pressed
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: root.power.profiles

                    delegate: Text {
                        required property string modelData
                        Layout.fillWidth: true
                        text: modelData === "power-saver" ? qsTr("Power Saver")
                              : (modelData === "balanced" ? qsTr("Balanced")
                              : (modelData === "performance" ? qsTr("Performance") : modelData))
                        color: modelData === root.power.profile ? root.accentColor : root.tint(0.45)
                        font.pixelSize: 8
                        horizontalAlignment: modelData === root.power.profiles[0]
                                             ? Text.AlignLeft
                                             : (modelData === root.power.profiles[root.power.profiles.length - 1]
                                                ? Text.AlignRight : Text.AlignHCenter)
                        elide: Text.ElideRight
                    }
                }

            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 8
                Layout.preferredHeight: 1
                color: root.tint(0.08)
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 7

                Kirigami.Icon {
                    Layout.preferredWidth: 17
                    Layout.preferredHeight: 17
                    source: root.power.hasBattery ? root.power.batteryIcon : "battery-ups-symbolic"
                    color: root.power.charging ? "#4ade80" : root.tint(0.8)
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Battery")
                    color: root.textColor
                    font.pixelSize: 11
                }

                Text {
                    text: root.power.hasBattery
                          ? root.power.batteryState + " " + root.power.batteryPercent + "%"
                          : qsTr("AC Power")
                    color: root.tint(0.72)
                    font.pixelSize: 10
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                visible: root.power.hasBattery
                radius: 3
                color: root.tint(0.15)

                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, root.power.batteryPercent / 100.0))
                    height: parent.height
                    radius: 3
                    color: root.power.charging ? "#4ade80" : root.accentColor
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                visible: root.power.batteryHealth > 0
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Battery Health")
                    color: root.tint(0.6)
                    font.pixelSize: 10
                }
                Text {
                    text: root.power.batteryHealth + "%"
                    color: root.tint(0.72)
                    font.pixelSize: 10
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.power.chargeHint !== ""
                text: root.power.chargeHint
                color: root.tint(0.45)
                font.pixelSize: 9
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: {
                    const out = [];
                    const list = root.bluetooth.devices;
                    for (let i = 0; i < list.length; ++i) {
                        if (list[i].battery > 0) {
                            out.push(list[i]);
                        }
                    }
                    return out;
                }

                delegate: RowLayout {
                    id: btBatteryRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 7

                    Kirigami.Icon {
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        source: btBatteryRow.modelData.icon
                        color: root.tint(0.7)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: btBatteryRow.modelData.name
                        color: root.tint(0.8)
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Text {
                        text: btBatteryRow.modelData.battery + "%"
                        color: root.tint(0.72)
                        font.pixelSize: 10
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 8
                Layout.preferredHeight: 1
                color: root.tint(0.08)
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 8

                ToggleSwitch {
                    checked: root.power.manualBlock
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.power.setManualBlock(!root.power.manualBlock)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        text: qsTr("Manually Block Sleep and Screen Locking")
                        color: root.tint(0.8)
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                    Text {
                        text: qsTr("Prevents the system from sleeping while active")
                        color: root.tint(0.45)
                        font.pixelSize: 8
                        elide: Text.ElideRight
                    }
                }
            }

            Text {
                Layout.topMargin: 6
                Layout.leftMargin: 2
                visible: root.power.inhibitors.length > 0
                text: qsTr("Blocking sleep")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: root.power.inhibitors

                delegate: RowLayout {
                    id: inhibitorRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 7

                    Kirigami.Icon {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: "dialog-warning"
                        color: "#f59e0b"
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: inhibitorRow.modelData.reason
                            color: root.tint(0.82)
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: inhibitorRow.modelData.who
                            color: root.tint(0.45)
                            font.pixelSize: 8
                            elide: Text.ElideRight
                        }
                    }

                    TextButton {
                        text: qsTr("Unblock")
                        subtle: true
                        accentColor: root.accentColor
                        textColor: root.textColor
                        onClicked: root.power.unblockInhibitor(inhibitorRow.modelData.who,
                                                              inhibitorRow.modelData.reason)
                    }
                }
            }

            Item { Layout.preferredHeight: 8 }
        }
    }

    // =====================================================================
    // 4 — Status and Notifications (Plasma System Tray Drawer + Entries)
    // =====================================================================
    Flickable {
        id: statusSection
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        visible: root.section === 4
        clip: true
        contentWidth: width
        contentHeight: root.configuringEntries
                       ? entriesColumn.implicitHeight
                       : statusColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        readonly property var builtinDefinitions: [
            { key: "builtin:audio", title: qsTr("Audio Volume"), icon: "audio-volume-high-symbolic", idx: 0 },
            { key: "builtin:bluetooth", title: qsTr("Bluetooth"), icon: "network-bluetooth-activated-symbolic", idx: 1 },
            { key: "builtin:network", title: qsTr("Networks"), icon: "network-wireless-symbolic", idx: 2 },
            { key: "builtin:power", title: qsTr("Power & Battery"), icon: "battery-good-symbolic", idx: 3 }
        ]

        readonly property var hiddenBuiltins: {
            const _vis = root.statuses ? root.statuses.builtinVisibilities : null;
            const _all = root.statuses ? root.statuses.showAllEntries : false;
            void(_vis);
            void(_all);
            if (!root.statuses || root.statuses.showAllEntries) {
                return [];
            }
            return builtinDefinitions.filter(b => root.statuses.isBuiltinVisibleInDrawer(b.key));
        }

        // ---- Default View: Do Not Disturb + Plasma System Tray Grid ----
        ColumnLayout {
            id: statusColumn
            width: parent.width
            visible: !root.configuringEntries
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                spacing: 8

                Kirigami.Icon {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    source: root.notifications.dnd ? "notification-disabled-symbolic"
                                                   : "notification-active-symbolic"
                    color: root.notifications.dnd ? root.tint(0.55) : root.accentColor
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Do Not Disturb")
                    color: root.textColor
                    font.pixelSize: 11
                }

                ToggleSwitch {
                    checked: root.notifications.dnd
                    interactive: root.notifications.available
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.notifications.dnd = !root.notifications.dnd
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.preferredHeight: 1
                color: root.tint(0.08)
            }

            // Hidden built-in system services (when set to "Hidden" in Entries)
            Text {
                visible: statusSection.hiddenBuiltins.length > 0
                Layout.topMargin: 4
                Layout.leftMargin: 2
                text: qsTr("Hidden System Controls")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            GridLayout {
                visible: statusSection.hiddenBuiltins.length > 0
                Layout.fillWidth: true
                Layout.topMargin: 2
                columns: 3
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: statusSection.hiddenBuiltins

                    delegate: Rectangle {
                        id: hiddenBuiltinTile
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 58
                        radius: 10
                        color: hbMouse.containsMouse ? root.tint(0.09) : root.tint(0.04)
                        border.width: 1
                        border.color: hbMouse.containsMouse ? root.accent(0.35) : root.tint(0.08)

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            spacing: 4

                            Kirigami.Icon {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                source: hiddenBuiltinTile.modelData.icon
                                color: root.accentColor
                            }

                            Text {
                                Layout.fillWidth: true
                                text: hiddenBuiltinTile.modelData.title
                                color: root.tint(0.86)
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: hbMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.switchSectionRequested(hiddenBuiltinTile.modelData.idx)
                        }
                    }
                }
            }

            // Application StatusNotifier icons
            RowLayout {
                visible: root.statuses.items.length > 0
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.leftMargin: 2

                Text {
                    Layout.fillWidth: true
                    text: qsTr("System Tray Icons")
                    color: root.tint(0.55)
                    font.pixelSize: 10
                    font.bold: true
                }

                Text {
                    text: qsTr("Right-click for menu")
                    color: root.tint(0.38)
                    font.pixelSize: 9
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                columns: 3
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: root.statuses.items

                    delegate: Rectangle {
                        id: statusTile
                        required property var modelData
                        required property int index
                        readonly property bool needsAttention: modelData.status === "NeedsAttention"
                        readonly property bool isPassive: modelData.status === "Passive"

                        Layout.fillWidth: true
                        Layout.preferredHeight: 64
                        radius: 10
                        scale: statusMouse.pressed ? 0.95 : 1.0
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                        color: statusMouse.containsMouse
                               ? root.tint(0.09)
                               : (needsAttention ? root.accent(0.12) : root.tint(0.04))
                        border.width: 1
                        border.color: needsAttention
                                      ? root.accent(0.55)
                                      : (statusMouse.containsMouse ? root.accent(0.35) : root.tint(0.08))

                        // Status / visibility badge dot in top-right
                        Rectangle {
                            visible: statusTile.needsAttention || statusTile.modelData.visibility === "hidden"
                            width: 6
                            height: 6
                            radius: 3
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.rightMargin: 6
                            anchors.topMargin: 6
                            color: statusTile.needsAttention ? root.accentColor : root.tint(0.32)
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            spacing: 3
                            opacity: statusTile.isPassive ? 0.65 : 1.0

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                visible: statusTile.modelData.iconData !== ""
                                source: statusTile.modelData.iconData
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Kirigami.Icon {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                visible: statusTile.modelData.iconData === ""
                                source: statusTile.modelData.icon
                                color: root.tint(0.85)
                            }

                            Text {
                                Layout.fillWidth: true
                                text: statusTile.modelData.title
                                color: root.tint(0.86)
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }
                        }

                        QQC2.ToolTip.visible: statusMouse.containsMouse
                        QQC2.ToolTip.delay: 350
                        QQC2.ToolTip.text: {
                            const t = statusTile.modelData.tooltipTitle || statusTile.modelData.title;
                            const b = statusTile.modelData.tooltipBody || "";
                            return b.length > 0 ? (t + "\n" + b) : t;
                        }

                        MouseArea {
                            id: statusMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                            onClicked: mouse => {
                                busyCursor.pulse(750);
                                if (mouse.button === Qt.RightButton) {
                                    root.statuses.openContextMenu(statusTile.modelData.service,
                                                                  statusTile.modelData.path);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    root.statuses.secondaryActivateItem(statusTile.modelData.service,
                                                                        statusTile.modelData.path);
                                } else {
                                    root.statuses.activateItem(statusTile.modelData.service,
                                                               statusTile.modelData.path);
                                }
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y !== 0) {
                                    root.statuses.scrollItem(statusTile.modelData.service,
                                                             statusTile.modelData.path,
                                                             wheel.angleDelta.y, "vertical");
                                }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 12
                visible: root.statuses.items.length === 0 && statusSection.hiddenBuiltins.length === 0
                text: qsTr("No active tray icons")
                color: root.tint(0.5)
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
            }

            Item { Layout.preferredHeight: 8 }
        }

        // ---- Plasma-style Entries Configuration View ----
        ColumnLayout {
            id: entriesColumn
            width: parent.width
            visible: root.configuringEntries
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Always show all entries")
                        color: root.textColor
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Pin every enabled tray icon directly to the tray bar")
                        color: root.tint(0.50)
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }

                ToggleSwitch {
                    checked: root.statuses.showAllEntries
                    accentColor: root.accentColor
                    textColor: root.textColor
                    onToggled: root.statuses.showAllEntries = !root.statuses.showAllEntries
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.tint(0.08)
            }

            Text {
                Layout.topMargin: 2
                Layout.leftMargin: 2
                text: qsTr("System Services")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: statusSection.builtinDefinitions

                delegate: Rectangle {
                    id: builtinEntryRow
                    required property var modelData
                    readonly property string currentVis: {
                        const map = root.statuses.builtinVisibilities;
                        return (map && map[modelData.key]) ? map[modelData.key] : "shown";
                    }

                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 8
                    color: root.tint(0.04)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6

                        Kirigami.Icon {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            source: builtinEntryRow.modelData.icon
                            color: root.tint(0.85)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: builtinEntryRow.modelData.title
                            color: root.textColor
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }

                        Row {
                            spacing: 2

                            Repeater {
                                model: [
                                    { value: "auto", label: qsTr("Auto") },
                                    { value: "shown", label: qsTr("Shown") },
                                    { value: "hidden", label: qsTr("Hidden") },
                                    { value: "disabled", label: qsTr("Off") }
                                ]

                                delegate: Rectangle {
                                    id: visChip
                                    required property var modelData
                                    readonly property bool active: builtinEntryRow.currentVis === modelData.value

                                    width: visLabel.implicitWidth + 10
                                    height: 20
                                    radius: 10
                                    color: active
                                           ? root.accent(0.24)
                                           : (visMouse.containsMouse ? root.tint(0.10) : "transparent")
                                    border.width: 1
                                    border.color: active ? root.accent(0.55) : root.tint(0.08)

                                    Text {
                                        id: visLabel
                                        anchors.centerIn: parent
                                        text: visChip.modelData.label
                                        color: visChip.active ? root.accentColor : root.tint(0.72)
                                        font.pixelSize: 9
                                        font.bold: visChip.active
                                    }

                                    MouseArea {
                                        id: visMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.statuses.setEntryVisibility(
                                                       builtinEntryRow.modelData.key,
                                                       visChip.modelData.value)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.topMargin: 4
                Layout.leftMargin: 2
                text: qsTr("Application Icons")
                color: root.tint(0.55)
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: root.statuses.allEntries

                delegate: Rectangle {
                    id: appEntryRow
                    required property var modelData
                    readonly property string currentVis: modelData.visibility || "auto"

                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 8
                    color: root.tint(0.04)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6

                        Image {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            visible: appEntryRow.modelData.iconData !== ""
                            source: appEntryRow.modelData.iconData
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Kirigami.Icon {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            visible: appEntryRow.modelData.iconData === ""
                            source: appEntryRow.modelData.icon
                            color: root.tint(0.85)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: appEntryRow.modelData.title
                                color: root.textColor
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: appEntryRow.modelData.status
                                color: appEntryRow.modelData.status === "NeedsAttention"
                                       ? root.accentColor
                                       : root.tint(0.42)
                                font.pixelSize: 8
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            spacing: 2

                            Repeater {
                                model: [
                                    { value: "auto", label: qsTr("Auto") },
                                    { value: "shown", label: qsTr("Shown") },
                                    { value: "hidden", label: qsTr("Hidden") },
                                    { value: "disabled", label: qsTr("Off") }
                                ]

                                delegate: Rectangle {
                                    id: appVisChip
                                    required property var modelData
                                    readonly property bool active: appEntryRow.currentVis === modelData.value

                                    width: appVisLabel.implicitWidth + 10
                                    height: 20
                                    radius: 10
                                    color: active
                                           ? root.accent(0.24)
                                           : (appVisMouse.containsMouse ? root.tint(0.10) : "transparent")
                                    border.width: 1
                                    border.color: active ? root.accent(0.55) : root.tint(0.08)

                                    Text {
                                        id: appVisLabel
                                        anchors.centerIn: parent
                                        text: appVisChip.modelData.label
                                        color: appVisChip.active ? root.accentColor : root.tint(0.72)
                                        font.pixelSize: 9
                                        font.bold: appVisChip.active
                                    }

                                    MouseArea {
                                        id: appVisMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.statuses.setEntryVisibility(
                                                       appEntryRow.modelData.id,
                                                       appVisChip.modelData.value)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 6
                visible: root.statuses.allEntries.length === 0
                text: qsTr("No background application tray icons detected")
                color: root.tint(0.45)
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
            }

            Item { Layout.preferredHeight: 8 }
        }
    }
}
