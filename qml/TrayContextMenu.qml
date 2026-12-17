pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Native island-styled context menu for StatusNotifierItem com.canonical.dbusmenu
// hierarchies. Supports icons, checkmarks/radio buttons, separators, disabled
// entries, and smooth drill-down into nested submenus.
Item {
    id: root

    property string title: ""
    property var menuItems: []
    property color textColor: "#f5f5f7"
    property color accentColor: Kirigami.Theme.highlightColor
    property color surfaceColor: "#050507"

    // Navigation stack for nested submenus: [{ title: string, items: array }]
    property var navStack: []

    readonly property var currentItems: navStack.length > 0
                                        ? navStack[navStack.length - 1].items
                                        : (menuItems || [])
    readonly property string currentTitle: navStack.length > 0
                                           ? navStack[navStack.length - 1].title
                                           : title

    signal itemTriggered(int menuId)
    signal closeRequested

    onMenuItemsChanged: navStack = []

    function tint(alpha) {
        return Qt.rgba(textColor.r, textColor.g, textColor.b, alpha);
    }

    function accent(alpha) {
        return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, alpha);
    }

    function popSubmenu() {
        if (navStack.length === 0) {
            return;
        }
        navStack = navStack.slice(0, navStack.length - 1);
    }

    function pushSubmenu(subTitle, subItems) {
        const next = navStack.slice();
        next.push({ title: subTitle, items: subItems });
        navStack = next;
    }

    width: 248
    height: Math.min(360, Math.max(76, headerRow.height + listColumn.implicitHeight + 24))

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.98)
        border.width: 1
        border.color: root.tint(0.12)
    }

    // Header
    RowLayout {
        id: headerRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        anchors.topMargin: 7
        height: 24
        spacing: 5

        IconButton {
            visible: root.navStack.length > 0
            Layout.alignment: Qt.AlignVCenter
            size: 20
            source: "go-previous-symbolic"
            text: qsTr("Back")
            accentColor: root.accentColor
            textColor: root.tint(0.85)
            onClicked: root.popSubmenu()
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: root.currentTitle
            color: root.tint(0.70)
            font.pixelSize: 10
            font.bold: true
            elide: Text.ElideRight
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 20
            source: "window-close-symbolic"
            text: qsTr("Close")
            accentColor: root.accentColor
            textColor: root.tint(0.70)
            onClicked: root.closeRequested()
        }
    }

    Rectangle {
        id: headerDivider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerRow.bottom
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 4
        height: 1
        color: root.tint(0.08)
    }

    Flickable {
        id: menuFlick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerDivider.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        anchors.topMargin: 5
        anchors.bottomMargin: 6
        clip: true
        contentWidth: width
        contentHeight: listColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: listColumn
            width: parent.width
            spacing: 2

            Repeater {
                model: root.currentItems

                delegate: Item {
                    id: rowWrapper
                    required property var modelData
                    readonly property bool isSep: modelData.isSeparator === true
                    readonly property bool isEnabled: modelData.enabled !== false
                    readonly property bool hasSub: modelData.hasChildren === true

                    Layout.fillWidth: true
                    Layout.preferredHeight: isSep ? 9 : 28

                    // Separator
                    Rectangle {
                        visible: rowWrapper.isSep
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        height: 1
                        color: root.tint(0.10)
                    }

                    // Menu entry
                    Rectangle {
                        visible: !rowWrapper.isSep
                        anchors.fill: parent
                        radius: 8
                        color: (rowMouse.containsMouse && rowWrapper.isEnabled)
                               ? root.accent(0.22)
                               : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 7

                            // Toggle indicator (checkmark / radio) or icon
                            Item {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                Layout.alignment: Qt.AlignVCenter
                                visible: rowWrapper.modelData.toggleType !== ""
                                         || rowWrapper.modelData.iconData !== ""
                                         || rowWrapper.modelData.icon !== ""

                                // Checkmark / radio
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: rowWrapper.modelData.toggleType !== ""
                                    width: 12
                                    height: 12
                                    radius: rowWrapper.modelData.toggleType === "radio" ? 6 : 3
                                    color: rowWrapper.modelData.toggleState === 1
                                           ? root.accentColor
                                           : "transparent"
                                    border.width: 1.5
                                    border.color: rowWrapper.modelData.toggleState === 1
                                                  ? root.accentColor
                                                  : root.tint(0.45)

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        visible: rowWrapper.modelData.toggleState === 1
                                                 && rowWrapper.modelData.toggleType === "checkmark"
                                        width: 9
                                        height: 9
                                        source: "checkmark-symbolic"
                                        color: "#ffffff"
                                    }

                                    Rectangle {
                                        anchors.centerIn: parent
                                        visible: rowWrapper.modelData.toggleState === 1
                                                 && rowWrapper.modelData.toggleType === "radio"
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: "#ffffff"
                                    }
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
                                    visible: rowWrapper.modelData.toggleType === ""
                                             && rowWrapper.modelData.iconData !== ""
                                    source: rowWrapper.modelData.iconData
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    opacity: rowWrapper.isEnabled ? 1.0 : 0.4
                                }

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
                                    visible: rowWrapper.modelData.toggleType === ""
                                             && rowWrapper.modelData.iconData === ""
                                             && rowWrapper.modelData.icon !== ""
                                    source: rowWrapper.modelData.icon
                                    color: rowWrapper.isEnabled ? root.tint(0.85) : root.tint(0.35)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: rowWrapper.modelData.label
                                color: rowWrapper.isEnabled
                                       ? (rowMouse.containsMouse ? root.textColor : root.tint(0.88))
                                       : root.tint(0.38)
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Kirigami.Icon {
                                visible: rowWrapper.hasSub
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                Layout.alignment: Qt.AlignVCenter
                                source: "go-next-symbolic"
                                color: root.tint(0.6)
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: rowWrapper.isEnabled
                            cursorShape: !rowWrapper.isEnabled
                                         ? Qt.ArrowCursor
                                         : (busyCursor.busy ? Qt.BusyCursor : Qt.PointingHandCursor)
                            onClicked: {
                                if (rowWrapper.hasSub) {
                                    root.pushSubmenu(rowWrapper.modelData.label,
                                                     rowWrapper.modelData.children);
                                } else {
                                    busyCursor.pulse(700);
                                    root.itemTriggered(rowWrapper.modelData.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
