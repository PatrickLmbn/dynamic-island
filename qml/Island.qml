import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.dynamicisland 1.0

Window {
    id: win

    // ---------- geometry ----------
    // Widths include the outward-flaring concave waterdrop ears on both sides.
    readonly property int collapsedWidth: 264
    readonly property int collapsedHeight: 34
    readonly property int alertCollapsedWidth: 304
    readonly property int expandedWidth: 468
    readonly property int expandedHeight: 148

    // Fixed surface padding gives room for liquid overshoot and drop shadow
    // without resizing the Wayland layer-shell surface during animations.
    readonly property int windowPadX: 50
    readonly property int windowPadBottom: 56

    property bool expanded: false
    property bool pointerHovering: false
    property bool trayHovered: false
    property int traySection: -1
    property bool notificationPanelOpen: false
    property bool calendarPanelOpen: false
    property bool clipboardPanelOpen: false
    property bool shelfPanelOpen: false
    property bool fullscreenPeek: false
    property int peekHoverToken: 0
    readonly property bool fullscreenHidden: fullscreen.active && !fullscreenPeek
    readonly property bool bellVisible: !win.expanded && config.notificationsEnabled
                                        && notifications.hasUnread && !notifications.dnd
                                        && !win.fullscreenHidden
    readonly property bool copyVisible: !win.expanded && copyJob.active
                                        && !win.fullscreenHidden
    // The hover feedback is independent of "open on hover": hovering always
    // gives the collapsed pill a small springy bounce so it feels alive, but
    // the island only opens on hover when hoverToOpen is enabled (a click
    // still opens it either way).
    property real hoverSwell: (!expanded && pointerHovering) ? 1.0 : 0.0

    // Section 3 transient HUD & System Alert state
    property bool hudActive: false
    property string hudIcon: ""
    property int hudPercent: 0
    property bool hudMuted: false

    property bool alertActive: false
    property string alertIcon: ""
    property string alertText: ""
    property color alertAccent: accentColor

    Behavior on hoverSwell {
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutBack
            easing.overshoot: 1.6
        }
    }

    width: expandedWidth + windowPadX * 2
    height: expandedHeight + windowPadBottom

    visible: !screenInfo.windowsSuspended
    color: "transparent"
    flags: Qt.FramelessWindowHint

    // ---------- layer shell: standalone top-centre overlay ----------
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.exclusionZone: {
        if (config.hasTopPanel && !config.alignTopPanel) {
            return -1;
        }
        return (config.reserveSpace && config.topGap > 0) ? config.topGap : -1;
    }
    LayerShell.Window.onExclusionZoneChanged: win.requestUpdate()
    LayerShell.Window.screen: screenInfo.primaryScreen
    LayerShell.Window.wantsToBeOnActiveScreen: config.preferredScreen === "active"
    LayerShell.Window.keyboardInteractivity: (win.expanded && expandedView.needsKeyboard)
        ? LayerShell.Window.KeyboardInteractivityOnDemand
        : LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.scope: "dynamic-island"

    // ---------- data ----------
    MprisController { id: mpris }
    SessionController { id: session }
    VolumeMonitor {
        id: volumeMonitor
        onVolumeHud: (vol, muted, icon) => {
            if (config.hudEnabled && !win.expanded) {
                win.hudIcon = icon;
                win.hudPercent = vol;
                win.hudMuted = muted;
                win.hudActive = true;
                hudTimer.restart();
            }
        }
    }
    BrightnessMonitor {
        id: brightnessMonitor
        onBrightnessHud: (percent, icon) => {
            if (config.hudEnabled && !win.expanded) {
                win.hudIcon = icon;
                win.hudPercent = percent;
                win.hudMuted = false;
                win.hudActive = true;
                hudTimer.restart();
            }
        }
    }
    AudioMonitor {
        id: audioMonitor
        active: mpris.playing
    }
    SystemMonitor {
        id: systemMonitor
        enabled: config.systemAlertsEnabled
        onAlertTriggered: (icon, text, accentHex) => {
            if (config.systemAlertsEnabled) {
                win.alertIcon = icon;
                win.alertText = text;
                win.alertAccent = accentHex;
                win.alertActive = true;
                alertTimer.restart();
                win.updateInputMask();
            }
        }
    }
    IslandScreen {
        id: screenInfo
        preferredScreen: config.preferredScreen
    }
    FullscreenController {
        id: fullscreen
        screenName: screenInfo.primaryScreen ? screenInfo.primaryScreen.name : ""
    }
    IslandConfig { id: config; objectName: "islandConfig" }
    WallpaperColor { id: wallpaper }
    NetworkController { id: network }
    BluetoothController { id: bluetooth }
    PowerController { id: power }
    NotificationController { id: notifications }
    JobProgressController { id: copyJob }
    CalendarController { id: calendarData }
    ClipboardController { id: clipboard }
    ShelfController { id: shelf }
    GlobalShortcutController {
        id: globalShortcut
        onToggleIslandRequested: win.expanded = !win.expanded
        onToggleCalendarRequested: {
            if (win.expanded && win.calendarPanelOpen) {
                win.calendarPanelOpen = false;
                win.expanded = false;
            } else {
                win.expanded = true;
                win.calendarPanelOpen = true;
            }
        }
        onToggleClipboardRequested: {
            if (win.expanded && win.clipboardPanelOpen) {
                win.clipboardPanelOpen = false;
                win.expanded = false;
            } else {
                win.expanded = true;
                win.clipboardPanelOpen = true;
            }
        }
        onToggleShelfRequested: {
            if (win.expanded && win.shelfPanelOpen) {
                win.shelfPanelOpen = false;
                win.expanded = false;
            } else {
                win.expanded = true;
                win.shelfPanelOpen = true;
            }
        }
    }
    PrivacyMonitor {
        id: privacyMonitor
        enabled: config.privacyEnabled
    }
    KdeConnectController {
        id: kdeConnect
        onPhoneAlert: (icon, text, accentHex) => {
            if (config.kdeConnectEnabled && config.systemAlertsEnabled) {
                win.alertIcon = icon;
                win.alertText = text;
                win.alertAccent = accentHex;
                win.alertActive = true;
                alertTimer.restart();
                win.updateInputMask();
            }
        }
    }

    // While a copy job runs and plasmashell still owns org.kde.kuiserver, let
    // Plasma draw its job notification for pause/resume/cancel controls. Once
    // Dynamic Island owns org.kde.kuiserver directly, handle it inline.
    Binding {
        target: notifications
        property: "popupsDisabled"
        value: config.disableNotificationPopups && (!copyJob.active || copyJob.servingDirect)
    }
    AudioController { id: audio }
    StatusNotifierController { id: statusNotifier }

    // ---------- Quick Timer / Pomodoro / Stopwatch model ----------
    QtObject {
        id: quickTimer
        property int mode: 0              // 0 = Timer, 1 = Pomodoro, 2 = Stopwatch
        property int totalSeconds: 300
        property int remainingSeconds: 300
        property int elapsedSeconds: 0
        property bool pomodoroBreak: false
        property int pomodoroCount: 1
        property bool running: false

        readonly property int displaySeconds: mode === 2 ? elapsedSeconds : remainingSeconds
        readonly property string formatted: {
            const m = Math.floor(displaySeconds / 60);
            const s = displaySeconds % 60;
            return (m < 10 ? "0" + m : "" + m) + ":" + (s < 10 ? "0" + s : "" + s);
        }
        readonly property string statusLabel: {
            if (mode === 1) {
                return pomodoroBreak ? qsTr("Break") : qsTr("Work #%1").arg(pomodoroCount);
            }
            if (mode === 2) {
                return running ? qsTr("Running") : (elapsedSeconds > 0 ? qsTr("Paused") : qsTr("Ready"));
            }
            return running ? qsTr("Running") : (remainingSeconds > 0 ? qsTr("Paused") : qsTr("Ready"));
        }

        function setMode(nextMode) {
            if (mode === nextMode) return;
            running = false;
            mode = nextMode;
            if (mode === 1) {
                pomodoroBreak = false;
                totalSeconds = 1500;
                remainingSeconds = 1500;
            } else if (mode === 2) {
                elapsedSeconds = 0;
            } else {
                totalSeconds = 300;
                remainingSeconds = 300;
            }
        }
        function setMinutes(mins) {
            running = false;
            if (mode === 2) {
                mode = 0;
            }
            totalSeconds = Math.max(60, mins * 60);
            remainingSeconds = totalSeconds;
        }
        function adjustSeconds(delta) {
            if (mode === 2) return;
            const next = Math.max(0, Math.min(5400, remainingSeconds + delta));
            remainingSeconds = next;
            if (!running) {
                totalSeconds = Math.max(60, next);
            }
        }
        function toggle() {
            if (mode !== 2 && remainingSeconds <= 0) {
                remainingSeconds = totalSeconds;
            }
            running = !running;
        }
        function reset() {
            running = false;
            if (mode === 2) {
                elapsedSeconds = 0;
            } else if (mode === 1) {
                pomodoroBreak = false;
                totalSeconds = 1500;
                remainingSeconds = 1500;
            } else {
                remainingSeconds = totalSeconds;
            }
        }
    }

    Timer {
        interval: 1000
        running: quickTimer.running && config.timerEnabled
        repeat: true
        onTriggered: {
            if (quickTimer.mode === 2) {
                quickTimer.elapsedSeconds += 1;
                return;
            }
            if (quickTimer.remainingSeconds > 1) {
                quickTimer.remainingSeconds -= 1;
            } else if (quickTimer.mode === 1) {
                session.playTimerChime();
                if (!quickTimer.pomodoroBreak) {
                    quickTimer.pomodoroBreak = true;
                    quickTimer.totalSeconds = 300;
                    quickTimer.remainingSeconds = 300;
                    systemMonitor.sendNotification(qsTr("Pomodoro Work Done"), qsTr("Time for a 5-minute break!"));
                } else {
                    quickTimer.pomodoroBreak = false;
                    quickTimer.pomodoroCount += 1;
                    quickTimer.totalSeconds = 1500;
                    quickTimer.remainingSeconds = 1500;
                    systemMonitor.sendNotification(qsTr("Break Finished"), qsTr("Starting Pomodoro #%1.").arg(quickTimer.pomodoroCount));
                }
            } else {
                quickTimer.remainingSeconds = 0;
                quickTimer.running = false;
                session.playTimerChime();
                systemMonitor.sendNotification(qsTr("Timer Finished"), qsTr("Your Dynamic Island countdown ended."));
                if (config.systemAlertsEnabled) {
                    win.alertIcon = "chronometer";
                    win.alertText = qsTr("Timer Done");
                    win.alertAccent = win.accentColor;
                    win.alertActive = true;
                    alertTimer.restart();
                    win.updateInputMask();
                }
            }
        }
    }

    Connections {
        target: config
        function onActivitiesChanged() {
            if (!config.hudEnabled) {
                win.hudActive = false;
                hudTimer.stop();
            }
            if (!config.systemAlertsEnabled) {
                win.alertActive = false;
                alertTimer.stop();
                win.updateInputMask();
            }
            if (!config.timerEnabled) {
                quickTimer.running = false;
            }
        }
    }

    Timer {
        id: hudTimer
        interval: 1600
        repeat: false
        onTriggered: win.hudActive = false
    }

    Timer {
        id: alertTimer
        interval: 2800
        repeat: false
        onTriggered: {
            win.alertActive = false;
            win.updateInputMask();
        }
    }

    // ---------- colors ----------
    readonly property color defaultNotchColor: "#050507"
    readonly property color schemeAccent: Kirigami.Theme.highlightColor

    property color baseColor: {
        if (config.colorMode === 1) {
            return wallpaper.color.a > 0.001 ? wallpaper.color : defaultNotchColor;
        }
        if (config.colorMode === 2) {
            return config.customColor;
        }
        return defaultNotchColor;
    }

    property color textColor: {
        if (config.colorMode === 0) {
            return "#f5f5f7";
        }
        if (config.colorMode === 2) {
            return config.customTextColor;
        }
        const lum = baseColor.r * 0.299 + baseColor.g * 0.587 + baseColor.b * 0.114;
        return lum > 0.55 ? "#16161a" : "#f5f5f7";
    }

    property color accentColor: {
        if (config.colorMode === 1) {
            return wallpaper.accent.a > 0.001 ? wallpaper.accent : schemeAccent;
        }
        if (config.colorMode === 2) {
            return config.customAccent;
        }
        return (mpris.hasPlayer && mpris.artAccent.a > 0.001) ? mpris.artAccent : schemeAccent;
    }

    property color surfaceColor: Qt.rgba(
        baseColor.r,
        baseColor.g,
        baseColor.b,
        config.colorMode === 0 ? Math.max(0.96, config.opacity) : config.opacity
    )

    property color rimGlowColor: {
        if (win.alertActive) {
            return Qt.rgba(win.alertAccent.r, win.alertAccent.g, win.alertAccent.b, 0.35);
        }
        if (config.colorMode === 0 && !config.darkOutline) {
            return Qt.rgba(0, 0, 0, 0);
        }
        if (mpris.playing && mpris.artAccent.a > 0.001 && config.colorMode === 0) {
            return Qt.rgba(mpris.artAccent.r, mpris.artAccent.g, mpris.artAccent.b, 0.28);
        }
        return Qt.rgba(win.textColor.r, win.textColor.g, win.textColor.b, 0.09);
    }

    Behavior on rimGlowColor { ColorAnimation { duration: 350 } }

    readonly property int activeCollapsedWidth: win.alertActive
        ? win.alertCollapsedWidth
        : win.collapsedWidth

    function updateInputMask() {
        if (win.expanded || collapseTransition.running) {
            if (config.trayDirection === 0) {
                const extra = config.trayEnabled ? trayBar.height + 4 : 0;
                const maskWidth = Math.max(expandedWidth + 8,
                                           config.trayEnabled ? trayBar.width + 14 : 0);
                const mx = Math.round((win.width - maskWidth) / 2);
                screenInfo.setInputMask(win, mx, 0, maskWidth, expandedHeight + 6 + extra);
            } else if (config.trayDirection === 1) {
                screenInfo.setInputMask(win, 2, 0, windowPadX + expandedWidth - 2,
                                        expandedHeight + 6);
            } else {
                screenInfo.setInputMask(win, windowPadX, 0, win.width - windowPadX,
                                        expandedHeight + 6);
            }
        } else {
            let left = Math.round((win.width - activeCollapsedWidth) / 2) - 6;
            let right = left + activeCollapsedWidth + 12;
            const top = 0;
            let bottom = collapsedHeight + 6;
            const badges = [];
            if (win.bellVisible) {
                badges.push(notificationBell);
            }
            if (win.copyVisible) {
                badges.push(copyProgress);
            }
            if (!collapseTransition.running) {
                for (let i = 0; i < badges.length; i++) {
                    const badge = badges[i];
                    if (config.notificationDirection === 0) {
                        bottom = Math.max(bottom, badge.y + badge.height + 6);
                        left = Math.min(left, Math.max(0, badge.x - 6));
                        right = Math.max(right, Math.min(win.width, badge.x + badge.width + 6));
                    } else if (config.notificationDirection === 1) {
                        left = Math.min(left, Math.max(0, badge.x - 6));
                    } else {
                        right = Math.max(right, Math.min(win.width, badge.x + badge.width + 6));
                    }
                }
            }
            screenInfo.setInputMask(win, Math.round(left), top,
                                    Math.round(right - left), Math.round(bottom - top));
        }
    }

    function updateTrayMask() {
        if (!trayWindow.visible) {
            screenInfo.setInputMask(trayWindow, 0, 0, 1, 1);
            return;
        }
        const mx = Math.round(Math.max(0, trayWindow.panelX - 4));
        const my = Math.round(Math.max(0, trayWindow.panelY - 4));
        const maskWidth = Math.min(trayPanel.width + 8, trayWindow.width - mx);
        const maskHeight = Math.min(trayPanel.height + 8, trayWindow.height - my);
        screenInfo.setInputMask(trayWindow, mx, my, maskWidth, maskHeight);
    }

    function updateNotificationMask() {
        if (!notificationWindow.visible) {
            screenInfo.setInputMask(notificationWindow, 0, 0, 1, 1);
            return;
        }
        const mx = Math.round(Math.max(0, notificationWindow.panelX - 4));
        const my = Math.round(Math.max(0, notificationWindow.panelY - 4));
        const maskWidth = Math.min(notificationPanel.width + 8, notificationWindow.width - mx);
        const maskHeight = Math.min(notificationPanel.height + 8, notificationWindow.height - my);
        screenInfo.setInputMask(notificationWindow, mx, my, maskWidth, maskHeight);
    }

    function updateTrayMenuMask() {
        if (!trayMenuWindow.visible) {
            screenInfo.setInputMask(trayMenuWindow, 0, 0, 1, 1);
            return;
        }
        const mx = Math.round(Math.max(0, trayMenuWindow.menuX - 4));
        const my = Math.round(Math.max(0, trayMenuWindow.menuY - 4));
        const maskWidth = Math.min(trayContextMenu.width + 8, trayMenuWindow.width - mx);
        const maskHeight = Math.min(trayContextMenu.height + 8, trayMenuWindow.height - my);
        screenInfo.setInputMask(trayMenuWindow, mx, my, maskWidth, maskHeight);
    }

    function updateCalendarMask() {
        if (!calendarWindow.visible) {
            screenInfo.setInputMask(calendarWindow, 0, 0, 1, 1);
            return;
        }
        const mx = Math.round(Math.max(0, calendarWindow.panelX - 4));
        const my = Math.round(Math.max(0, calendarWindow.panelY - 4));
        const maskWidth = Math.min(calendarPanel.width + 8, calendarWindow.width - mx);
        const maskHeight = Math.min(calendarPanel.height + 8, calendarWindow.height - my);
        screenInfo.setInputMask(calendarWindow, mx, my, maskWidth, maskHeight);
    }

    function updateClipboardMask() {
        if (!clipboardWindow.visible) {
            screenInfo.setInputMask(clipboardWindow, 0, 0, 1, 1);
            return;
        }
        const mx = Math.round(Math.max(0, clipboardWindow.panelX - 4));
        const my = Math.round(Math.max(0, clipboardWindow.panelY - 4));
        const maskWidth = Math.min(clipboardPanel.width + 8, clipboardWindow.width - mx);
        const maskHeight = Math.min(clipboardPanel.height + 8, clipboardWindow.height - my);
        screenInfo.setInputMask(clipboardWindow, mx, my, maskWidth, maskHeight);
    }

    function updateShelfMask() {
        if (!shelfWindow.visible) {
            screenInfo.setInputMask(shelfWindow, 0, 0, 1, 1);
            return;
        }
        const mx = Math.round(Math.max(0, shelfWindow.panelX - 4));
        const my = Math.round(Math.max(0, shelfWindow.panelY - 4));
        const maskWidth = Math.min(shelfPanel.width + 8, shelfWindow.width - mx);
        const maskHeight = Math.min(shelfPanel.height + 8, shelfWindow.height - my);
        screenInfo.setInputMask(shelfWindow, mx, my, maskWidth, maskHeight);
    }

    Component.onCompleted: {
        updateInputMask();
        updateTrayMask();
        updateNotificationMask();
        updateTrayMenuMask();
        updateCalendarMask();
        updateClipboardMask();
        updateShelfMask();
    }
    onExpandedChanged: {
        if (expanded) {
            hoverTimer.stop();
            pointerHovering = false;
            hudActive = false;
            hudTimer.stop();
            if (config.notificationsEnabled && notifications.hasUnread
                && !notifications.dnd && traySection < 0) {
                notificationPanelOpen = true;
            }
        } else {
            hoverCollapseTimer.stop();
            traySection = -1;
            trayHovered = false;
            calendarPanelOpen = false;
            clipboardPanelOpen = false;
            shelfPanelOpen = false;
            statusNotifier.closeContextMenu();
            if (notificationPanelOpen) {
                notificationPanelOpen = false;
                notifications.markAllRead();
            }
            if (fullscreen.active && !pointerHovering) {
                peekHideTimer.token = ++peekHoverToken;
                peekHideTimer.restart();
            }
        }
        updateInputMask();
        updateTrayMask();
        updateNotificationMask();
        updateTrayMenuMask();
        updateCalendarMask();
        updateClipboardMask();
        updateShelfMask();
    }

    onTraySectionChanged: {
        statusNotifier.closeContextMenu();
        if (traySection >= 0) {
            notificationPanelOpen = false;
            calendarPanelOpen = false;
            clipboardPanelOpen = false;
            shelfPanelOpen = false;
            audio.refresh();
            if (traySection === 2) {
                network.rescan();
            }
            bluetooth.refresh();
            power.refresh();
            statusNotifier.refresh();
        }
        updateHoverCollapse();
        updateTrayMask();
    }

    onNotificationPanelOpenChanged: {
        if (notificationPanelOpen) {
            traySection = -1;
            calendarPanelOpen = false;
            clipboardPanelOpen = false;
            shelfPanelOpen = false;
        } else if (expanded) {
            notifications.markAllRead();
        }
        updateHoverCollapse();
        updateNotificationMask();
    }

    onCalendarPanelOpenChanged: {
        if (calendarPanelOpen) {
            traySection = -1;
            notificationPanelOpen = false;
            clipboardPanelOpen = false;
            shelfPanelOpen = false;
            statusNotifier.closeContextMenu();
            calendarPanel.refreshToday(true);
            calendarData.refreshEvents();
        }
        updateHoverCollapse();
        updateCalendarMask();
    }

    onClipboardPanelOpenChanged: {
        if (clipboardPanelOpen) {
            traySection = -1;
            notificationPanelOpen = false;
            calendarPanelOpen = false;
            shelfPanelOpen = false;
            statusNotifier.closeContextMenu();
            clipboard.refresh();
        }
        updateHoverCollapse();
        updateClipboardMask();
    }

    onShelfPanelOpenChanged: {
        if (shelfPanelOpen) {
            traySection = -1;
            notificationPanelOpen = false;
            calendarPanelOpen = false;
            clipboardPanelOpen = false;
            statusNotifier.closeContextMenu();
        }
        updateHoverCollapse();
        updateShelfMask();
    }

    Connections {
        target: notifications
        function onItemsChanged() {
            win.updateInputMask();
        }
        function onDndChanged() {
            win.updateInputMask();
        }
    }

    Connections {
        target: copyJob
        function onStateChanged() {
            win.updateInputMask();
        }
    }

    Connections {
        target: fullscreen
        function onActiveChanged() {
            ++win.peekHoverToken;
            if (fullscreen.active) {
                win.fullscreenPeek = win.pointerHovering || shellHover.hovered;
                win.notificationPanelOpen = false;
                win.calendarPanelOpen = false;
                win.traySection = -1;
                win.expanded = false;
            } else {
                win.fullscreenPeek = false;
            }
            peekHideTimer.stop();
            win.updateInputMask();
            win.updateTrayMask();
            win.updateNotificationMask();
            win.updateCalendarMask();
        }
    }

    // While a fullscreen window is active the island is transparent; hovering
    // its normal spot temporarily reveals it, even with hover-to-open off.
    Timer {
        id: peekHideTimer
        property int token: 0
        interval: 280
        onTriggered: {
            if (fullscreen.active && !win.expanded && token === win.peekHoverToken) {
                win.fullscreenPeek = false;
            }
        }
    }

    Connections {
        target: config
        function onActivitiesChanged() {
            if (!config.trayEnabled) {
                win.traySection = -1;
                win.trayHovered = false;
                hoverCollapseTimer.stop();
            }
            win.updateInputMask();
            win.updateTrayMask();
        }
        function onTrayDirectionChanged() {
            win.trayHovered = false;
            win.updateInputMask();
            win.updateTrayMask();
            win.updateNotificationMask();
            win.updateHoverCollapse();
        }
        function onNotificationsConfigChanged() {
            if (!config.notificationsEnabled) {
                win.notificationPanelOpen = false;
            }
            win.updateInputMask();
            win.updateNotificationMask();
        }
        function onNotificationDirectionChanged() {
            win.updateInputMask();
            win.updateNotificationMask();
        }
        function onHoverToOpenChanged() {
            if (!config.hoverToOpen) {
                hoverTimer.stop();
                hoverCollapseTimer.stop();
            } else {
                win.updateHoverCollapse();
            }
        }
    }

    Connections {
        target: statusNotifier
        function onContextMenuChanged() {
            win.updateHoverCollapse();
            win.updateTrayMenuMask();
        }
    }

    function updateHoverCollapse() {
        if (!win.expanded || !config.hoverToOpen) {
            hoverCollapseTimer.stop();
            return;
        }
        if (win.traySection >= 0 || win.trayHovered || win.notificationPanelOpen
            || win.calendarPanelOpen || win.clipboardPanelOpen || win.shelfPanelOpen
            || statusNotifier.contextMenuOpen
            || shellHover.hovered || expandedView.interacting) {
            hoverCollapseTimer.stop();
        } else {
            hoverCollapseTimer.restart();
        }
    }

    // ---------- open / close behaviour ----------
    Timer {
        id: hoverTimer
        interval: 210
        repeat: false
        onTriggered: win.expanded = true
    }

    Timer {
        id: hoverCollapseTimer
        interval: 140
        repeat: false
        onTriggered: {
            if (win.expanded && config.hoverToOpen && win.traySection < 0
                && !win.trayHovered && !win.notificationPanelOpen
                && !win.calendarPanelOpen && !win.clipboardPanelOpen && !win.shelfPanelOpen
                && !statusNotifier.contextMenuOpen
                && !shellHover.hovered && !expandedView.interacting) {
                win.expanded = false;
            }
        }
    }

    // Catch clicks in the tiny shadow margin around the expanded island.
    MouseArea {
        anchors.fill: parent
        enabled: win.expanded
        onPressed: win.expanded = false
    }

    // ---------- single continuous morphing liquid notch ----------
    Item {
        id: islandShell

        anchors.horizontalCenter: parent.horizontalCenter
        y: 0

        property real visualWidth: win.collapsedWidth
        property real visualHeight: win.collapsedHeight
        property real earRadius: 11
        property real bottomRadius: 14

        property real collapsedOpacity: 1.0
        property real collapsedScale: 1.0
        property real expandedOpacity: 0.0
        property real expandedScale: 0.90
        property real expandedOffsetY: -10

        // Smooth width changes coming from alert pill swaps...
        property real restWidth: win.activeCollapsedWidth
        Behavior on restWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // ...while the hover bounce is layered on top so it keeps its spring.
        property real targetCollapsedWidth: islandShell.restWidth + 8 * Math.max(0, win.hoverSwell)

        width: visualWidth
        height: visualHeight
        transformOrigin: Item.Top
        opacity: win.fullscreenHidden ? 0.0 : 1.0
        scale: win.fullscreenHidden ? 0.88 : 1.0

        Behavior on opacity {
            NumberAnimation {
                duration: win.fullscreenHidden ? 260 : 190
                easing.type: win.fullscreenHidden ? Easing.InCubic : Easing.OutBack
                easing.overshoot: win.fullscreenHidden ? 0 : 1.15
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: win.fullscreenHidden ? 260 : 240
                easing.type: win.fullscreenHidden ? Easing.InCubic : Easing.OutBack
                easing.overshoot: win.fullscreenHidden ? 0 : 1.2
            }
        }

        states: [
            State {
                name: "collapsed"
                when: !win.expanded
                PropertyChanges {
                    islandShell.visualWidth: islandShell.targetCollapsedWidth
                    islandShell.visualHeight: win.collapsedHeight + 3 * Math.max(0, win.hoverSwell)
                    islandShell.earRadius: 11
                    islandShell.bottomRadius: 14
                    islandShell.collapsedOpacity: 1.0
                    islandShell.collapsedScale: 1.0 + 0.015 * Math.max(0, win.hoverSwell)
                    islandShell.expandedOpacity: 0.0
                    islandShell.expandedScale: 0.90
                    islandShell.expandedOffsetY: -10
                }
            },
            State {
                name: "expanded"
                when: win.expanded
                PropertyChanges {
                    islandShell.visualWidth: win.expandedWidth
                    islandShell.visualHeight: win.expandedHeight
                    islandShell.earRadius: 16
                    islandShell.bottomRadius: 22
                    islandShell.collapsedOpacity: 0.0
                    islandShell.collapsedScale: 0.86
                    islandShell.expandedOpacity: 1.0
                    islandShell.expandedScale: 1.0
                    islandShell.expandedOffsetY: 0
                }
            }
        ]

        transitions: [
            Transition {
                id: openTransition
                from: "collapsed"
                to: "expanded"
                ParallelAnimation {
                    NumberAnimation {
                        target: islandShell
                        property: "visualWidth"
                        duration: 360
                        easing.type: Easing.OutBack
                        easing.overshoot: 0.55
                    }
                    NumberAnimation {
                        target: islandShell
                        property: "visualHeight"
                        duration: 400
                        easing.type: Easing.OutBack
                        easing.overshoot: 0.85
                    }
                    NumberAnimation {
                        target: islandShell
                        properties: "earRadius,bottomRadius"
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: islandShell
                        property: "collapsedOpacity"
                        duration: 100
                        easing.type: Easing.OutQuad
                    }
                    NumberAnimation {
                        target: islandShell
                        property: "collapsedScale"
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 110 }
                        ParallelAnimation {
                            NumberAnimation {
                                target: islandShell
                                property: "expandedOpacity"
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: islandShell
                                properties: "expandedScale,expandedOffsetY"
                                duration: 270
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            },
            Transition {
                id: collapseTransition
                from: "expanded"
                to: "collapsed"
                onRunningChanged: {
                    if (!running) {
                        win.updateInputMask();
                    }
                }
                ParallelAnimation {
                    NumberAnimation {
                        target: islandShell
                        property: "expandedOpacity"
                        duration: 110
                        easing.type: Easing.OutQuad
                    }
                    NumberAnimation {
                        target: islandShell
                        properties: "expandedScale,expandedOffsetY"
                        duration: 150
                        easing.type: Easing.InCubic
                    }
                    NumberAnimation {
                        target: islandShell
                        properties: "visualWidth,visualHeight,earRadius,bottomRadius"
                        duration: 270
                        easing.type: Easing.InOutCubic
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 105 }
                        ParallelAnimation {
                            NumberAnimation {
                                target: islandShell
                                property: "collapsedOpacity"
                                duration: 165
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: islandShell
                                property: "collapsedScale"
                                duration: 190
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }
        ]

        WaterdropShape {
            anchors.fill: parent
            fillColor: win.surfaceColor
            rimColor: win.rimGlowColor
            earRadius: islandShell.earRadius
            bottomRadius: islandShell.bottomRadius
        }

        // Track pointer exit across the whole open island without interfering
        // with child button clicks or slider drags.
        HoverHandler {
            id: shellHover
            enabled: win.expanded && config.hoverToOpen
            onHoveredChanged: win.updateHoverCollapse()
        }

        // Absorb clicks on the expanded surface itself so they do not bubble
        // to the background dismiss catcher.
        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: islandShell.earRadius
            anchors.rightMargin: islandShell.earRadius
            enabled: win.expanded
        }

        // Notch Drop Zone: dragging files onto the notch opens the File Shelf
        DropArea {
            anchors.fill: parent
            onEntered: drag => {
                if (drag.hasUrls) {
                    win.expanded = true;
                    win.shelfPanelOpen = true;
                }
            }
            onDropped: drop => {
                if (drop.hasUrls) {
                    shelf.addUrls(drop.urls);
                    win.expanded = true;
                    win.shelfPanelOpen = true;
                    drop.acceptProposedAction();
                }
            }
        }

        CollapsedPill {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            width: win.activeCollapsedWidth - 22
            height: win.collapsedHeight
            opacity: islandShell.collapsedOpacity
            scale: islandShell.collapsedScale
            transformOrigin: Item.Top
            visible: opacity > 0.01
            interactive: !win.expanded
            playing: mpris.playing
            artUrl: mpris.artUrl
            accentColor: win.accentColor
            textColor: win.textColor
            audioLevels: audioMonitor.levels
            audioReactive: audioMonitor.hasSignal
            hudActive: win.hudActive
            hudIcon: win.hudIcon
            hudPercent: win.hudPercent
            hudMuted: win.hudMuted
            alertActive: win.alertActive
            alertIcon: win.alertIcon
            alertText: win.alertText
            alertAccent: win.alertAccent
            timerActive: config.timerEnabled && quickTimer.running
            timerText: quickTimer.formatted
            micActive: privacyMonitor.micActive
            cameraActive: privacyMonitor.cameraActive
            recordingActive: privacyMonitor.recordingActive
            recordingDuration: privacyMonitor.recordingDuration
            privacySummary: privacyMonitor.summaryText
            onHovered: {
                win.pointerHovering = true;
                if (fullscreen.active) {
                    win.fullscreenPeek = true;
                    ++win.peekHoverToken;
                    peekHideTimer.stop();
                }
                if (config.hoverToOpen) {
                    hoverTimer.restart();
                }
            }
            onHoverExited: {
                win.pointerHovering = false;
                hoverTimer.stop();
                if (fullscreen.active) {
                    peekHideTimer.token = ++win.peekHoverToken;
                    peekHideTimer.restart();
                }
            }
            onClicked: win.expanded = true
            onDateClicked: {
                win.expanded = true;
                win.calendarPanelOpen = true;
            }
            onPlayPauseClicked: mpris.playPause()
            onVolumeDelta: delta => volumeMonitor.setVolume(volumeMonitor.volume + delta)
        }

        ExpandedView {
            id: expandedView
            objectName: "expandedView"
            anchors.horizontalCenter: parent.horizontalCenter
            y: islandShell.expandedOffsetY
            width: win.expandedWidth - 32
            height: win.expandedHeight
            opacity: islandShell.expandedOpacity
            scale: islandShell.expandedScale
            transformOrigin: Item.Top
            visible: opacity > 0.01
            player: mpris
            volume: volumeMonitor
            session: session
            config: config
            timerModel: quickTimer
            privacy: privacyMonitor
            kdeConnect: kdeConnect
            screenInfo: screenInfo
            textColor: win.textColor
            accentColor: win.accentColor
            notificationCount: notifications.items.length
            hasUnreadNotifications: notifications.hasUnread
            notificationPanelOpen: win.notificationPanelOpen
            calendarPanelOpen: win.calendarPanelOpen
            clipboardPanelOpen: win.clipboardPanelOpen
            shelfPanelOpen: win.shelfPanelOpen
            shelfCount: shelf.count
            onInteractingChanged: win.updateHoverCollapse()
            onSessionActionTriggered: win.expanded = false
            onCollapseRequested: win.expanded = false
            onToggleNotificationsRequested: win.notificationPanelOpen = !win.notificationPanelOpen
            onToggleCalendarRequested: win.calendarPanelOpen = !win.calendarPanelOpen
            onToggleClipboardRequested: win.clipboardPanelOpen = !win.clipboardPanelOpen
            onToggleShelfRequested: win.shelfPanelOpen = !win.shelfPanelOpen
        }
    }

    // ---------- closed-state notification bell circle (below / left / right) ----------
    NotificationBell {
        id: notificationBell
        objectName: "notificationBell"
        x: {
            const shift = (win.copyVisible && win.bellVisible) ? (copyProgress.width + 8) : 0;
            if (config.notificationDirection === 0) {
                return Math.round((win.width - width) / 2) + shift;
            }
            if (config.notificationDirection === 1) {
                return Math.round((win.width - win.activeCollapsedWidth) / 2) - 6 - width - shift;
            }
            return Math.round((win.width + win.activeCollapsedWidth) / 2) + 6 + shift;
        }
        y: config.notificationDirection === 0
           ? win.collapsedHeight + 6
           : Math.round((win.collapsedHeight - height) / 2)
        unreadCount: notifications.unreadCount
        pulseToken: notifications.pulseToken
        textColor: win.textColor
        accentColor: win.accentColor
        surfaceColor: win.surfaceColor
        rimColor: win.rimGlowColor
        opacity: win.bellVisible ? 1.0 : 0.0
        scale: win.bellVisible ? 1.0 : 0.72
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale {
            NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        onClicked: {
            win.traySection = -1;
            win.notificationPanelOpen = true;
            win.expanded = true;
        }
        onHovered: {
            if (fullscreen.active) {
                win.fullscreenPeek = true;
                ++win.peekHoverToken;
                peekHideTimer.stop();
            }
            if (config.hoverToOpen) {
                hoverTimer.restart();
            }
        }
        onHoverExited: {
            hoverTimer.stop();
            if (fullscreen.active) {
                peekHideTimer.token = ++win.peekHoverToken;
                peekHideTimer.restart();
            }
        }
    }

    // ---------- closed-state copy progress circle / pill ----------
    CopyProgress {
        id: copyProgress
        objectName: "copyProgress"
        x: {
            if (config.notificationDirection === 0) {
                return Math.round((win.width - width) / 2);
            }
            if (config.notificationDirection === 1) {
                return Math.max(4, Math.round((win.width - win.activeCollapsedWidth) / 2) - 6 - width);
            }
            return Math.min(win.width - width - 4,
                            Math.round((win.width + win.activeCollapsedWidth) / 2) + 6);
        }
        y: config.notificationDirection === 0
           ? win.collapsedHeight + 6
           : Math.round((win.collapsedHeight - height) / 2)
        percent: copyJob.percent
        paused: copyJob.paused
        servingDirect: copyJob.servingDirect
        suspendable: copyJob.suspendable
        killable: copyJob.killable
        label: copyJob.label
        speedText: copyJob.speedText
        textColor: win.textColor
        accentColor: win.accentColor
        surfaceColor: win.surfaceColor
        opacity: win.copyVisible ? 1.0 : 0.0
        scale: win.copyVisible ? 1.0 : 0.72
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale {
            NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        onWidthChanged: win.updateInputMask()
        onFocusRequested: copyJob.focusFileManager()
        onTogglePauseRequested: copyJob.togglePause()
        onCancelRequested: copyJob.cancel()
    }

    // ---------- system tray bar (below the island) ----------
    TrayBar {
        id: trayBar
        objectName: "trayBar"
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.expandedHeight
        statuses: statusNotifier
        currentSection: win.traySection
        textColor: win.textColor
        accentColor: win.accentColor
        surfaceColor: win.surfaceColor
        opacity: win.expanded ? 1.0 : 0.0
        scale: win.expanded ? 1.0 : 0.88
        transformOrigin: Item.Top
        visible: opacity > 0.01 && config.trayEnabled && config.trayDirection === 0
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale {
            NumberAnimation { duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
        onWidthChanged: win.updateInputMask()
        onSectionClicked: section => {
            statusNotifier.closeContextMenu();
            if (win.traySection === section) {
                win.traySection = -1;
            } else {
                win.traySection = section;
            }
        }
        onConfigureRequested: {
            statusNotifier.closeContextMenu();
            win.traySection = 4;
            trayPanel.configuringEntries = true;
        }
        onHoverChanged: hovered => {
            win.trayHovered = hovered;
            win.updateHoverCollapse();
        }
    }

    // ---------- side strip (left / right of the island) ----------
    TraySideBar {
        id: traySide
        objectName: "traySide"
        statuses: statusNotifier
        side: config.trayDirection
        x: config.trayDirection === 1 ? (windowPadX - 8 - 36)
                                      : (windowPadX + expandedWidth)
        y: 0
        width: 44
        height: win.expandedHeight
        currentSection: win.traySection
        textColor: win.textColor
        accentColor: win.accentColor
        surfaceColor: win.surfaceColor
        opacity: win.expanded ? 1.0 : 0.0
        scale: win.expanded ? 1.0 : 0.90
        transformOrigin: config.trayDirection === 1 ? Item.Right : Item.Left
        visible: opacity > 0.01 && config.trayEnabled && config.trayDirection !== 0
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale {
            NumberAnimation { duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
        onSectionClicked: section => {
            statusNotifier.closeContextMenu();
            if (win.traySection === section) {
                win.traySection = -1;
            } else {
                win.traySection = section;
            }
        }
        onConfigureRequested: {
            statusNotifier.closeContextMenu();
            win.traySection = 4;
            trayPanel.configuringEntries = true;
        }
        onHoverChanged: hovered => {
            win.trayHovered = hovered;
            win.updateHoverCollapse();
        }
    }

    // ---------- system tray settings panel (below / left / right of the bar) ----------
    Window {
        id: trayWindow
        objectName: "trayWindow"

        readonly property int panelWidth: 440
        readonly property int panelHeight: 460
        readonly property real screenWidth: screenInfo.geometry.width
        readonly property real islandScreenLeft: Math.max(0, (screenWidth - win.width) / 2)

        readonly property real panelXTarget: {
            const direction = config.trayDirection;
            const section = Math.max(0, win.traySection);
            let x;
            if (direction === 0) {
                // Below: keep the panel centred under the island.
                x = (screenWidth - panelWidth) / 2;
            } else {
                const sideX = islandScreenLeft + traySide.x;
                x = direction === 1 ? (sideX - 10 - panelWidth)
                                    : (sideX + traySide.width + 10);
            }
            return Math.round(Math.max(10, Math.min(screenWidth - panelWidth - 10, x)));
        }

        readonly property real panelYTarget: {
            const section = Math.max(0, win.traySection);
            if (config.trayDirection === 0) {
                const geometry = trayBar.buttonGeometry(section);
                return Math.round(trayBar.y + geometry.bottom + 8);
            }
            // Side panels always line up with the volume (first) button.
            const geometry = traySide.buttonGeometry(0);
            return Math.round(traySide.y + geometry.top);
        }

        property real panelX: panelXTarget
        property real panelY: panelYTarget
        property real reveal: 0.0

        Behavior on panelX { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on panelY { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on reveal {
            NumberAnimation {
                duration: 340
                easing.type: Easing.OutBack
                easing.overshoot: 0.55
            }
        }

        visible: win.expanded && win.traySection >= 0 && config.trayEnabled
                 && !screenInfo.windowsSuspended && !win.fullscreenHidden
        width: Math.max(1, screenInfo.geometry.width)
        height: Math.min(screenInfo.geometry.height, 720)
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: false
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.scope: "dynamic-island-tray"

        onVisibleChanged: {
            reveal = visible ? 1.0 : 0.0;
            win.updateTrayMask();
        }
        onPanelXChanged: win.updateTrayMask()
        onPanelYChanged: win.updateTrayMask()
        onWidthChanged: win.updateTrayMask()
        onHeightChanged: win.updateTrayMask()

        TrayPanel {
            id: trayPanel
            objectName: "trayPanel"
            x: trayWindow.panelX
               + (config.trayDirection === 1 ? 16.0 : (config.trayDirection === 2 ? -16.0 : 0.0))
                 * (1.0 - trayWindow.reveal)
            y: trayWindow.panelY
               + ((config.trayDirection === 0 ? -14.0 : -10.0)) * (1.0 - trayWindow.reveal)
            opacity: Math.max(0.0, Math.min(1.0, trayWindow.reveal))
            scale: 0.90 + 0.10 * trayWindow.reveal
            transformOrigin: config.trayDirection === 1 ? Item.TopRight
                             : (config.trayDirection === 2 ? Item.TopLeft : Item.Top)
            section: win.traySection
            config: config
            audio: audio
            network: network
            bluetooth: bluetooth
            power: power
            statuses: statusNotifier
            notifications: notifications
            textColor: win.textColor
            accentColor: win.accentColor
            surfaceColor: win.surfaceColor
            onCloseRequested: win.traySection = -1
            onSwitchSectionRequested: section => win.traySection = section
            onOpenSettingsRequested: section => {
                if (section === 0) {
                    volumeMonitor.openSettings();
                } else if (section === 1) {
                    bluetooth.openSettings();
                } else if (section === 2) {
                    network.openSettings();
                } else if (section === 3) {
                    power.openSettings();
                } else {
                    notifications.openSettings();
                }
            }
        }

        Component.onCompleted: win.updateTrayMask()
    }

    // ---------- full notification context panel (below / left / right) ----------
    Window {
        id: notificationWindow
        objectName: "notificationWindow"

        readonly property int panelWidth: 420
        readonly property real screenWidth: screenInfo.geometry.width
        readonly property real islandScreenLeft: Math.max(0, (screenWidth - win.width) / 2)

        readonly property real panelXTarget: {
            const direction = config.notificationDirection;
            let x;
            if (direction === 0) {
                x = (screenWidth - panelWidth) / 2;
            } else if (direction === 1) {
                const anchorLeft = (config.trayEnabled && config.trayDirection === 1)
                    ? (islandScreenLeft + traySide.x)
                    : (islandScreenLeft + win.windowPadX);
                x = anchorLeft - 10 - panelWidth;
            } else {
                const anchorRight = (config.trayEnabled && config.trayDirection === 2)
                    ? (islandScreenLeft + traySide.x + traySide.width)
                    : (islandScreenLeft + win.windowPadX + win.expandedWidth);
                x = anchorRight + 10;
            }
            return Math.round(Math.max(10, Math.min(screenWidth - panelWidth - 10, x)));
        }

        readonly property real panelYTarget: {
            if (config.notificationDirection === 0) {
                return (config.trayEnabled && config.trayDirection === 0)
                    ? Math.round(trayBar.y + trayBar.height + 8)
                    : Math.round(win.expandedHeight + 8);
            }
            return 8;
        }

        property real panelX: panelXTarget
        property real panelY: panelYTarget
        property real reveal: 0.0

        Behavior on panelX { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on panelY { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on reveal {
            NumberAnimation {
                duration: 340
                easing.type: Easing.OutBack
                easing.overshoot: 0.55
            }
        }

        visible: win.expanded && win.notificationPanelOpen && config.notificationsEnabled
                 && !screenInfo.windowsSuspended && !win.fullscreenHidden
        width: Math.max(1, screenInfo.geometry.width)
        height: Math.min(screenInfo.geometry.height, 720)
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: false
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.scope: "dynamic-island-notifications"

        onVisibleChanged: {
            reveal = visible ? 1.0 : 0.0;
            win.updateNotificationMask();
        }
        onPanelXChanged: win.updateNotificationMask()
        onPanelYChanged: win.updateNotificationMask()
        onWidthChanged: win.updateNotificationMask()
        onHeightChanged: win.updateNotificationMask()

        NotificationPanel {
            id: notificationPanel
            objectName: "notificationPanel"
            x: notificationWindow.panelX
               + (config.notificationDirection === 1 ? 16.0 : (config.notificationDirection === 2 ? -16.0 : 0.0))
                 * (1.0 - notificationWindow.reveal)
            y: notificationWindow.panelY
               + ((config.notificationDirection === 0 ? -14.0 : -10.0)) * (1.0 - notificationWindow.reveal)
            opacity: Math.max(0.0, Math.min(1.0, notificationWindow.reveal))
            scale: 0.90 + 0.10 * notificationWindow.reveal
            transformOrigin: config.notificationDirection === 1 ? Item.TopRight
                             : (config.notificationDirection === 2 ? Item.TopLeft : Item.Top)
            notifications: notifications
            textColor: win.textColor
            accentColor: win.accentColor
            surfaceColor: win.surfaceColor
            onHeightChanged: win.updateNotificationMask()
            onCloseRequested: win.notificationPanelOpen = false
            onAppFocused: win.expanded = false
            onOpenSettingsRequested: {
                win.notificationPanelOpen = false;
                expandedView.settingsTab = 3;
                expandedView.activePage = 2;
            }
        }

        Component.onCompleted: win.updateNotificationMask()
    }

    // ---------- StatusNotifier DBusMenu context menu overlay ----------
    Window {
        id: trayMenuWindow
        objectName: "trayMenuWindow"

        readonly property real screenWidth: screenInfo.geometry.width
        readonly property real islandScreenLeft: Math.max(0, (screenWidth - win.width) / 2)

        readonly property real menuX: {
            let x;
            if (win.traySection >= 0) {
                // Anchor beside the open tray panel so it doesn't obscure the grid
                const rightCandidate = trayWindow.panelX + trayWindow.panelWidth + 10;
                if (rightCandidate + trayContextMenu.width <= screenWidth - 10) {
                    x = rightCandidate;
                } else {
                    x = trayWindow.panelX - trayContextMenu.width - 10;
                }
            } else if (config.trayDirection === 1) {
                x = islandScreenLeft + traySide.x - 10 - trayContextMenu.width;
            } else if (config.trayDirection === 2) {
                x = islandScreenLeft + traySide.x + traySide.width + 10;
            } else {
                x = (screenWidth - trayContextMenu.width) / 2;
            }
            return Math.round(Math.max(10, Math.min(screenWidth - trayContextMenu.width - 10, x)));
        }

        readonly property real menuY: {
            if (win.traySection >= 0) {
                return Math.round(trayWindow.panelY + 42);
            }
            if (config.trayDirection === 0) {
                return Math.round(trayBar.y + trayBar.height + 8);
            }
            return 12;
        }

        property real reveal: 0.0
        Behavior on reveal {
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutBack
                easing.overshoot: 0.45
            }
        }

        visible: win.expanded && statusNotifier.contextMenuOpen
                 && !screenInfo.windowsSuspended && !win.fullscreenHidden
        width: Math.max(1, screenInfo.geometry.width)
        height: Math.min(screenInfo.geometry.height, 720)
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: false
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.scope: "dynamic-island-tray-menu"

        onVisibleChanged: {
            reveal = visible ? 1.0 : 0.0;
            win.updateTrayMenuMask();
        }
        onMenuXChanged: win.updateTrayMenuMask()
        onMenuYChanged: win.updateTrayMenuMask()
        onWidthChanged: win.updateTrayMenuMask()
        onHeightChanged: win.updateTrayMenuMask()

        TrayContextMenu {
            id: trayContextMenu
            x: trayMenuWindow.menuX
            y: trayMenuWindow.menuY - 8 * (1.0 - trayMenuWindow.reveal)
            opacity: Math.max(0.0, Math.min(1.0, trayMenuWindow.reveal))
            scale: 0.92 + 0.08 * trayMenuWindow.reveal
            transformOrigin: Item.Top
            title: statusNotifier.contextMenuTitle
            menuItems: statusNotifier.contextMenuItems
            textColor: win.textColor
            accentColor: win.accentColor
            surfaceColor: win.surfaceColor
            onHeightChanged: win.updateTrayMenuMask()
            onItemTriggered: menuId => statusNotifier.triggerMenuItem(menuId)
            onCloseRequested: statusNotifier.closeContextMenu()
        }

        Component.onCompleted: win.updateTrayMenuMask()
    }

    // ---------- floating calendar popover ----------
    Window {
        id: calendarWindow
        objectName: "calendarWindow"

        readonly property real screenWidth: screenInfo.geometry.width
        readonly property real panelX: Math.round(
            Math.max(10, Math.min(screenWidth - calendarPanel.width - 10,
                                  (screenWidth - calendarPanel.width) / 2)))
        readonly property real panelY: (config.trayEnabled && config.trayDirection === 0)
            ? Math.round(trayBar.y + trayBar.height + 8)
            : Math.round(win.expandedHeight + 10)

        property real reveal: 0.0
        Behavior on reveal {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutBack
                easing.overshoot: 0.55
            }
        }

        visible: win.expanded && win.calendarPanelOpen
                 && !screenInfo.windowsSuspended && !win.fullscreenHidden
        width: Math.max(1, screenInfo.geometry.width)
        height: Math.min(screenInfo.geometry.height, 720)
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: false
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.scope: "dynamic-island-calendar"

        onVisibleChanged: {
            reveal = visible ? 1.0 : 0.0;
            win.updateCalendarMask();
        }
        onPanelXChanged: win.updateCalendarMask()
        onPanelYChanged: win.updateCalendarMask()
        onWidthChanged: win.updateCalendarMask()
        onHeightChanged: win.updateCalendarMask()

        CalendarPanel {
            id: calendarPanel
            objectName: "calendarPanel"
            calendarData: calendarData
            showWeather: config.weatherEnabled
            x: calendarWindow.panelX
            y: calendarWindow.panelY - 12 * (1.0 - calendarWindow.reveal)
            opacity: Math.max(0.0, Math.min(1.0, calendarWindow.reveal))
            scale: 0.90 + 0.10 * calendarWindow.reveal
            transformOrigin: Item.Top
            textColor: win.textColor
            accentColor: win.accentColor
            surfaceColor: win.surfaceColor
            onHeightChanged: win.updateCalendarMask()
            onCloseRequested: win.calendarPanelOpen = false
            onOpenDateTimeSettingsRequested: {
                win.calendarPanelOpen = false;
                win.expanded = false;
                session.openDateTimeSettings();
            }
        }

        Component.onCompleted: win.updateCalendarMask()
    }

    // ---------- floating clipboard history popover ----------
    Window {
        id: clipboardWindow
        objectName: "clipboardWindow"

        readonly property real screenWidth: screenInfo.geometry.width
        readonly property real panelX: Math.round(
            Math.max(10, Math.min(screenWidth - clipboardPanel.width - 10,
                                  (screenWidth - clipboardPanel.width) / 2)))
        readonly property real panelY: (config.trayEnabled && config.trayDirection === 0)
            ? Math.round(trayBar.y + trayBar.height + 8)
            : Math.round(win.expandedHeight + 10)

        property real reveal: 0.0
        Behavior on reveal {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutBack
                easing.overshoot: 0.55
            }
        }

        visible: win.expanded && win.clipboardPanelOpen
                 && !screenInfo.windowsSuspended && !win.fullscreenHidden
        width: Math.max(1, screenInfo.geometry.width)
        height: Math.min(screenInfo.geometry.height, 720)
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: config.preferredScreen === "active"
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.scope: "dynamic-island-clipboard"

        onVisibleChanged: {
            reveal = visible ? 1.0 : 0.0;
            win.updateClipboardMask();
        }
        onPanelXChanged: win.updateClipboardMask()
        onPanelYChanged: win.updateClipboardMask()
        onWidthChanged: win.updateClipboardMask()
        onHeightChanged: win.updateClipboardMask()

        ClipboardPanel {
            id: clipboardPanel
            objectName: "clipboardPanel"
            clipboard: clipboard
            x: clipboardWindow.panelX
            y: clipboardWindow.panelY - 12 * (1.0 - clipboardWindow.reveal)
            opacity: Math.max(0.0, Math.min(1.0, clipboardWindow.reveal))
            scale: 0.90 + 0.10 * clipboardWindow.reveal
            transformOrigin: Item.Top
            textColor: win.textColor
            accentColor: win.accentColor
            surfaceColor: win.surfaceColor
            onHeightChanged: win.updateClipboardMask()
            onCloseRequested: win.clipboardPanelOpen = false
        }

        Component.onCompleted: win.updateClipboardMask()
    }

    // ---------- floating file shelf ("Notch Drop Zone") popover ----------
    Window {
        id: shelfWindow
        objectName: "shelfWindow"

        readonly property real screenWidth: screenInfo.geometry.width
        readonly property real panelX: Math.round(
            Math.max(10, Math.min(screenWidth - shelfPanel.width - 10,
                                  (screenWidth - shelfPanel.width) / 2)))
        readonly property real panelY: (config.trayEnabled && config.trayDirection === 0)
            ? Math.round(trayBar.y + trayBar.height + 8)
            : Math.round(win.expandedHeight + 10)

        property real reveal: 0.0
        Behavior on reveal {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutBack
                easing.overshoot: 0.55
            }
        }

        visible: win.expanded && win.shelfPanelOpen
                 && !screenInfo.windowsSuspended && !win.fullscreenHidden
        width: Math.max(1, screenInfo.geometry.width)
        height: Math.min(screenInfo.geometry.height, 720)
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: config.preferredScreen === "active"
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.scope: "dynamic-island-shelf"

        onVisibleChanged: {
            reveal = visible ? 1.0 : 0.0;
            win.updateShelfMask();
        }
        onPanelXChanged: win.updateShelfMask()
        onPanelYChanged: win.updateShelfMask()
        onWidthChanged: win.updateShelfMask()
        onHeightChanged: win.updateShelfMask()

        ShelfPanel {
            id: shelfPanel
            objectName: "shelfPanel"
            shelf: shelf
            x: shelfWindow.panelX
            y: shelfWindow.panelY - 12 * (1.0 - shelfWindow.reveal)
            opacity: Math.max(0.0, Math.min(1.0, shelfWindow.reveal))
            scale: 0.90 + 0.10 * shelfWindow.reveal
            transformOrigin: Item.Top
            textColor: win.textColor
            accentColor: win.accentColor
            surfaceColor: win.surfaceColor
            onHeightChanged: win.updateShelfMask()
            onCloseRequested: win.shelfPanelOpen = false
        }

        Component.onCompleted: win.updateShelfMask()
    }

    // Clicking anywhere outside the island dismisses it.
    Window {
        id: clickCatcher

        property bool armed: false

        visible: win.expanded && !screenInfo.windowsSuspended && !win.fullscreenHidden
        color: "transparent"
        flags: Qt.FramelessWindowHint

        LayerShell.Window.layer: LayerShell.Window.LayerTop
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop
            | LayerShell.Window.AnchorBottom
            | LayerShell.Window.AnchorLeft
            | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.screen: screenInfo.primaryScreen
        LayerShell.Window.wantsToBeOnActiveScreen: false
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        LayerShell.Window.scope: "dynamic-island-catcher"

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: {
                if (clickCatcher.armed) {
                    win.expanded = false;
                }
            }
        }

        Timer {
            id: armTimer
            interval: 120
            repeat: false
            onTriggered: clickCatcher.armed = true
        }

        onVisibleChanged: {
            if (visible) {
                armed = false;
                armTimer.restart();
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        enabled: win.expanded
        onActivated: {
            if (statusNotifier.contextMenuOpen) {
                statusNotifier.closeContextMenu();
            } else if (win.clipboardPanelOpen) {
                win.clipboardPanelOpen = false;
            } else if (win.shelfPanelOpen) {
                win.shelfPanelOpen = false;
            } else if (win.calendarPanelOpen) {
                win.calendarPanelOpen = false;
            } else if (win.notificationPanelOpen) {
                win.notificationPanelOpen = false;
            } else if (win.traySection >= 0) {
                win.traySection = -1;
            } else {
                win.expanded = false;
            }
        }
    }
}
