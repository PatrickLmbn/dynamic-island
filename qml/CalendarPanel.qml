pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Floating island-styled month calendar popover shown beneath the expanded
// Dynamic Island, using the same visual language as TrayPanel & NotificationPanel.
Item {
    id: root

    required property var calendarData
    property bool showWeather: true
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    property int displayYear: new Date().getFullYear()
    property int displayMonth: new Date().getMonth() // 0..11
    property int todayYear: new Date().getFullYear()
    property int todayMonth: new Date().getMonth()
    property int todayDay: new Date().getDate()
    property int selectedYear: todayYear
    property int selectedMonth: todayMonth
    property int selectedDay: todayDay

    signal closeRequested
    signal openDateTimeSettingsRequested

    readonly property color accentContrastText: {
        const lum = accentColor.r * 0.299 + accentColor.g * 0.587 + accentColor.b * 0.114;
        return lum > 0.58 ? "#111115" : "#ffffff";
    }

    function tint(alpha) {
        return Qt.rgba(textColor.r, textColor.g, textColor.b, alpha);
    }

    function accent(alpha) {
        return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, alpha);
    }

    function refreshToday(resetView) {
        const now = new Date();
        todayYear = now.getFullYear();
        todayMonth = now.getMonth();
        todayDay = now.getDate();
        if (resetView) {
            displayYear = todayYear;
            displayMonth = todayMonth;
            selectedYear = todayYear;
            selectedMonth = todayMonth;
            selectedDay = todayDay;
        }
    }

    function stepMonth(delta) {
        let m = displayMonth + delta;
        let y = displayYear;
        while (m < 0) {
            m += 12;
            y -= 1;
        }
        while (m > 11) {
            m -= 12;
            y += 1;
        }
        displayYear = y;
        displayMonth = m;
    }

    function selectDay(y, m, d) {
        selectedYear = y;
        selectedMonth = m;
        selectedDay = d;
        displayYear = y;
        displayMonth = m;
    }

    readonly property string monthYearTitle: Qt.formatDate(new Date(displayYear, displayMonth, 1), "MMMM yyyy")
    readonly property string selectedDateLabel: Qt.formatDate(new Date(selectedYear, selectedMonth, selectedDay), "dddd, MMMM d, yyyy")
    readonly property bool isViewingCurrentMonth: displayYear === todayYear && displayMonth === todayMonth

    readonly property var dayCells: {
        const firstDay = new Date(displayYear, displayMonth, 1);
        const startWeekday = firstDay.getDay(); // 0 = Sunday
        const daysInMonth = new Date(displayYear, displayMonth + 1, 0).getDate();
        const prevMonthDate = new Date(displayYear, displayMonth, 0);
        const daysInPrevMonth = prevMonthDate.getDate();
        const prevYear = prevMonthDate.getFullYear();
        const prevMonth = prevMonthDate.getMonth();

        const nextMonthDate = new Date(displayYear, displayMonth + 1, 1);
        const nextYear = nextMonthDate.getFullYear();
        const nextMonth = nextMonthDate.getMonth();

        const totalCells = (startWeekday + daysInMonth > 35) ? 42 : 35;
        const cells = [];

        for (let i = 0; i < totalCells; ++i) {
            let y, m, d, inMonth;
            if (i < startWeekday) {
                y = prevYear;
                m = prevMonth;
                d = daysInPrevMonth - startWeekday + 1 + i;
                inMonth = false;
            } else if (i < startWeekday + daysInMonth) {
                y = displayYear;
                m = displayMonth;
                d = i - startWeekday + 1;
                inMonth = true;
            } else {
                y = nextYear;
                m = nextMonth;
                d = i - (startWeekday + daysInMonth) + 1;
                inMonth = false;
            }
            const col = i % 7;
            cells.push({
                year: y,
                month: m,
                day: d,
                inMonth: inMonth,
                isWeekend: (col === 0 || col === 6),
                isToday: (y === todayYear && m === todayMonth && d === todayDay),
                isSelected: (y === selectedYear && m === selectedMonth && d === selectedDay),
                hasEvent: root.calendarData ? root.calendarData.hasEventsOnDate(y, m + 1, d) : false
            });
        }
        return cells;
    }

    readonly property var selectedEvents: {
        if (!root.calendarData) return [];
        return root.calendarData.eventsForDate(selectedYear, selectedMonth + 1, selectedDay);
    }

    readonly property int gridRows: dayCells.length / 7

    width: 316
    height: 122 + gridRows * 34 + (selectedEvents.length > 0 ? Math.min(68, selectedEvents.length * 22 + 10) : 0)

    // Keep "today" accurate if the system stays running past midnight.
    Timer {
        interval: 60000
        running: root.visible
        repeat: true
        onTriggered: root.refreshToday(false)
    }

    // Wheel scrolling on the calendar switches months smoothly.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            const dy = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y;
            if (dy !== 0) {
                root.stepMonth(dy > 0 ? -1 : 1);
                wheel.accepted = true;
            }
        }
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
        spacing: 6

        // ---------- Header: < Month Year >   [Today]  x ----------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 4

            IconButton {
                Layout.alignment: Qt.AlignVCenter
                size: 22
                source: "go-previous-symbolic"
                text: qsTr("Previous month")
                accentColor: root.accentColor
                textColor: root.tint(0.84)
                onClicked: root.stepMonth(-1)
            }

            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: root.monthYearTitle
                color: root.textColor
                font.pixelSize: 13
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            IconButton {
                Layout.alignment: Qt.AlignVCenter
                size: 22
                source: "go-next-symbolic"
                text: qsTr("Next month")
                accentColor: root.accentColor
                textColor: root.tint(0.84)
                onClicked: root.stepMonth(1)
            }

            Rectangle {
                visible: root.showWeather && root.calendarData && root.calendarData.weatherText.length > 0
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: weatherLabel.implicitWidth + 10
                implicitHeight: 20
                radius: 10
                color: root.tint(0.06)
                border.width: 1
                border.color: root.tint(0.10)

                Text {
                    id: weatherLabel
                    anchors.centerIn: parent
                    text: root.calendarData ? root.calendarData.weatherText : ""
                    color: root.tint(0.84)
                    font.pixelSize: 10
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 2
                implicitWidth: todayText.implicitWidth + 14
                implicitHeight: 22
                radius: 11
                color: root.isViewingCurrentMonth
                       ? root.accent(0.16)
                       : (todayMouse.containsMouse ? root.accent(0.30) : root.accent(0.22))
                border.width: 1
                border.color: root.accent(root.isViewingCurrentMonth ? 0.35 : 0.60)

                Text {
                    id: todayText
                    anchors.centerIn: parent
                    text: qsTr("Today")
                    color: root.accentColor
                    font.pixelSize: 10
                    font.bold: true
                }

                MouseArea {
                    id: todayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.refreshToday(true)
                }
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

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.tint(0.08)
        }

        // ---------- Weekday Labels ----------
        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 2

            Repeater {
                model: [
                    { label: qsTr("Su"), weekend: true },
                    { label: qsTr("Mo"), weekend: false },
                    { label: qsTr("Tu"), weekend: false },
                    { label: qsTr("We"), weekend: false },
                    { label: qsTr("Th"), weekend: false },
                    { label: qsTr("Fr"), weekend: false },
                    { label: qsTr("Sa"), weekend: true }
                ]

                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    text: modelData.label
                    color: modelData.weekend ? root.accent(0.75) : root.tint(0.48)
                    font.pixelSize: 10
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // ---------- Month Days Grid ----------
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7
            columnSpacing: 2
            rowSpacing: 2

            Repeater {
                model: root.dayCells

                delegate: Item {
                    id: dayCell
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredHeight: 32

                    Rectangle {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        radius: 14
                        color: dayCell.modelData.isToday
                               ? root.accentColor
                               : (dayCell.modelData.isSelected
                                  ? root.accent(0.24)
                                  : (dayMouse.containsMouse ? root.tint(0.10) : "transparent"))
                        border.width: (dayCell.modelData.isSelected && !dayCell.modelData.isToday) ? 1 : 0
                        border.color: root.accent(0.65)

                        Text {
                            anchors.centerIn: parent
                            text: dayCell.modelData.day
                            color: dayCell.modelData.isToday
                                   ? root.accentContrastText
                                   : (dayCell.modelData.inMonth
                                      ? (dayCell.modelData.isWeekend ? root.tint(0.68) : root.tint(0.88))
                                      : root.tint(0.26))
                            font.pixelSize: 11
                            font.bold: dayCell.modelData.isToday || dayCell.modelData.isSelected
                        }

                        // Subtle event dot for dates with .ics calendar events
                        Rectangle {
                            visible: dayCell.modelData.hasEvent === true
                            width: 4
                            height: 4
                            radius: 2
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 2
                            color: dayCell.modelData.isToday ? root.accentContrastText : root.accentColor
                        }
                    }

                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectDay(dayCell.modelData.year,
                                                  dayCell.modelData.month,
                                                  dayCell.modelData.day)
                    }
                }
            }
        }

        // Selected date's .ics events (if any)
        ColumnLayout {
            visible: root.selectedEvents.length > 0
            Layout.fillWidth: true
            spacing: 3

            Repeater {
                model: root.selectedEvents

                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 4
                        height: 12
                        radius: 2
                        color: root.accentColor
                    }

                    Text {
                        visible: modelData.time !== ""
                        text: modelData.time
                        color: root.accentColor
                        font.pixelSize: 9
                        font.bold: true
                        font.family: "monospace"
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.summary
                        color: root.tint(0.86)
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.tint(0.08)
        }

        // ---------- Footer: Selected Date + Date & Time Settings ----------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            spacing: 6

            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: root.selectedDateLabel
                color: root.tint(0.72)
                font.pixelSize: 10
                elide: Text.ElideRight
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: dtText.implicitWidth + 14
                implicitHeight: 22
                radius: 11
                color: dtMouse.containsMouse ? root.tint(0.12) : root.tint(0.06)
                border.width: 1
                border.color: root.tint(0.10)

                Text {
                    id: dtText
                    anchors.centerIn: parent
                    text: qsTr("Date & Time")
                    color: root.tint(0.80)
                    font.pixelSize: 10
                }

                MouseArea {
                    id: dtMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor
                    onClicked: {
                        busyCursor.pulse(850);
                        root.openDateTimeSettingsRequested();
                    }
                }
            }
        }
    }
}
