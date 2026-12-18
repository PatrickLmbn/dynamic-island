#include "islandconfig.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <kconfig_version.h>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QTimer>
#include <QtGlobal>

IslandConfig::IslandConfig(QObject *parent)
    : QObject(parent)
{
    auto plasmaConfig = KSharedConfig::openConfig(QStringLiteral("plasma-org.kde.plasma.desktop-appletsrc"));
    m_plasmaWatcher = KConfigWatcher::create(plasmaConfig);
    connect(m_plasmaWatcher.data(), &KConfigWatcher::configChanged, this, [this]() {
        refreshTopPanel();
    });

    auto selfConfig = KSharedConfig::openConfig(QStringLiteral("dynamicislandrc"));
    m_selfWatcher = KConfigWatcher::create(selfConfig);
    connect(m_selfWatcher.data(), &KConfigWatcher::configChanged, this, [this]() {
        reloadOwnConfig();
    });

    refreshTopPanel();
    reloadOwnConfig();

    // With phase-0 autostart the shell's panel may not be in its config yet.
    // Re-read once it has had time to appear so the top gap stays correct.
    QTimer::singleShot(1200, this, &IslandConfig::refreshTopPanel);
}

void IslandConfig::reloadOwnConfig()
{
    auto config = KSharedConfig::openConfig(QStringLiteral("dynamicislandrc"));
    config->reparseConfiguration();
    const KConfigGroup group = config->group(QStringLiteral("General"));

    const int nextMode = qBound(0, group.readEntry("colorMode", 0), 2);
    const QColor nextColor = group.readEntry("customColor", QColor(QStringLiteral("#111115")));
    const QColor nextAccent = group.readEntry("customAccent", QColor(QStringLiteral("#ff6b45")));
    const QColor nextText = group.readEntry("customTextColor", QColor(QStringLiteral("#f5f5f7")));
    const qreal nextOpacity = qBound(0.35, group.readEntry("opacity", 96) / 100.0, 1.0);
    const bool nextDarkOutline = group.readEntry("darkOutline", true);
    const bool envNoHover = qEnvironmentVariableIsSet("DYNAMIC_ISLAND_NO_HOVER");
    const bool nextHover = envNoHover ? false : group.readEntry("hoverToOpen", true);
    const bool nextAlign = group.readEntry("alignTopPanel", true);

    m_reserveSpace = group.readEntry("reserveSpace", true);
    m_hasCustomTopGap = group.hasKey("topGap");
    const int defaultGap = (m_hasTopPanel && nextAlign) ? 38 : 26;
    const int nextGap = qBound(0, group.readEntry("topGap", defaultGap), 48);

    const bool nextHud = group.readEntry("hudEnabled", true);
    const bool nextTimer = group.readEntry("timerEnabled", true);
    const bool nextAlerts = group.readEntry("systemAlertsEnabled", true);
    const bool nextPrivacy = group.readEntry("privacyEnabled", true);
    const bool nextWeather = group.readEntry("weatherEnabled", true);
    const bool nextKdeConnect = group.readEntry("kdeConnectEnabled", true);
    const bool nextTray = group.readEntry("trayEnabled", true);
    const int nextTrayDirection = qBound(0, group.readEntry("trayDirection", 0), 2);
    const bool nextNotifs = group.readEntry("notificationsEnabled", true);
    const int nextNotifDirection = qBound(0, group.readEntry("notificationDirection", 0), 2);
    const bool nextDisablePopups = group.readEntry("disableNotificationPopups", false);
    const QString nextPreferredScreen = group.readEntry("preferredScreen", QString()).trimmed();

    const bool appChanged = (m_colorMode != nextMode || m_customColor != nextColor
                             || m_customAccent != nextAccent || m_customTextColor != nextText
                             || !qFuzzyCompare(m_opacity, nextOpacity)
                             || m_darkOutline != nextDarkOutline);
    m_colorMode = nextMode;
    m_customColor = nextColor;
    m_customAccent = nextAccent;
    m_customTextColor = nextText;
    m_opacity = nextOpacity;
    m_darkOutline = nextDarkOutline;
    if (appChanged) {
        Q_EMIT appearanceChanged();
    }

    if (m_hoverToOpen != nextHover) {
        m_hoverToOpen = nextHover;
        Q_EMIT hoverToOpenChanged();
    }
    if (m_alignTopPanel != nextAlign) {
        m_alignTopPanel = nextAlign;
        Q_EMIT alignTopPanelChanged();
    }
    if (m_topGap != nextGap) {
        m_topGap = nextGap;
        Q_EMIT topGapChanged();
    }

    const bool actChanged = (m_hudEnabled != nextHud || m_timerEnabled != nextTimer
                             || m_systemAlertsEnabled != nextAlerts
                             || m_privacyEnabled != nextPrivacy
                             || m_weatherEnabled != nextWeather
                             || m_kdeConnectEnabled != nextKdeConnect
                             || m_trayEnabled != nextTray);
    m_hudEnabled = nextHud;
    m_timerEnabled = nextTimer;
    m_systemAlertsEnabled = nextAlerts;
    m_privacyEnabled = nextPrivacy;
    m_weatherEnabled = nextWeather;
    m_kdeConnectEnabled = nextKdeConnect;
    m_trayEnabled = nextTray;

    const bool directionChanged = (m_trayDirection != nextTrayDirection);
    m_trayDirection = nextTrayDirection;
    const bool notifChanged = (m_notificationsEnabled != nextNotifs);
    m_notificationsEnabled = nextNotifs;
    const bool notifDirChanged = (m_notificationDirection != nextNotifDirection);
    m_notificationDirection = nextNotifDirection;
    const bool popupsChanged = (m_disableNotificationPopups != nextDisablePopups);
    m_disableNotificationPopups = nextDisablePopups;
    const bool prefScreenChanged = (m_preferredScreen != nextPreferredScreen);
    m_preferredScreen = nextPreferredScreen;
    if (actChanged) {
        Q_EMIT activitiesChanged();
    }
    if (directionChanged) {
        Q_EMIT trayDirectionChanged();
    }
    if (notifChanged) {
        Q_EMIT notificationsConfigChanged();
    }
    if (notifDirChanged) {
        Q_EMIT notificationDirectionChanged();
    }
    if (popupsChanged) {
        Q_EMIT notificationPopupsChanged();
    }
    if (prefScreenChanged) {
        Q_EMIT preferredScreenChanged();
    }
}

void IslandConfig::refreshTopPanel()
{
    auto plasmaConfig = KSharedConfig::openConfig(QStringLiteral("plasma-org.kde.plasma.desktop-appletsrc"));
    plasmaConfig->reparseConfiguration();

    bool found = false;
    const KConfigGroup containments = plasmaConfig->group(QStringLiteral("Containments"));
    for (const QString &id : containments.groupList()) {
        const KConfigGroup panel = containments.group(id);
        if (panel.readEntry(QStringLiteral("plugin"), QString()) == QLatin1String("org.kde.panel")
            && panel.readEntry(QStringLiteral("location"), 0) == 3) {
            found = true;
            break;
        }
    }

    const bool changed = (m_hasTopPanel != found);
    if (changed) {
        m_hasTopPanel = found;
        Q_EMIT hasTopPanelChanged();
        if (!m_hasCustomTopGap) {
            const int nextGap = (m_hasTopPanel && m_alignTopPanel) ? 38 : 26;
            if (m_topGap != nextGap) {
                m_topGap = nextGap;
                Q_EMIT topGapChanged();
            }
        }
    }

    if (m_hasTopPanel && m_alignTopPanel) {
        syncTopPanels(true);
    }
}

void IslandConfig::syncTopPanels(bool align)
{
    const QString script = align
        ? QStringLiteral(
              "var ps = panels();"
              "for (var i = 0; i < ps.length; i++) {"
              "  if (ps[i].location === 'top') {"
              "    if (ps[i].hiding !== 'dodgewindows') ps[i].hiding = 'dodgewindows';"
              "    if (ps[i].height !== 34) ps[i].height = 34;"
              "  }"
              "}")
        : QStringLiteral(
              "var ps = panels();"
              "for (var i = 0; i < ps.length; i++) {"
              "  if (ps[i].location === 'top' && ps[i].hiding === 'dodgewindows') {"
              "    ps[i].hiding = 'none';"
              "  }"
              "}");

    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.kde.plasmashell"),
        QStringLiteral("/PlasmaShell"),
        QStringLiteral("org.kde.PlasmaShell"),
        QStringLiteral("evaluateScript"));
    msg << script;
    QDBusConnection::sessionBus().asyncCall(msg);
}

static void saveEntry(const char *key, const QVariant &value)
{
    KConfigGroup group = KSharedConfig::openConfig(QStringLiteral("dynamicislandrc"))
                             ->group(QStringLiteral("General"));
    group.writeEntry(key, value);
#if KCONFIG_VERSION >= QT_VERSION_CHECK(6, 33, 0)
    group.syncNow();
#else
    group.sync();
#endif
}

void IslandConfig::setColorMode(int mode)
{
    const int clamped = qBound(0, mode, 2);
    if (m_colorMode == clamped) {
        return;
    }
    m_colorMode = clamped;
    saveEntry("colorMode", m_colorMode);
    Q_EMIT appearanceChanged();
}

static QColor parseHexColor(const QString &raw)
{
    QString s = raw.trimmed();
    if (!s.startsWith(QLatin1Char('#'))) {
        s.prepend(QLatin1Char('#'));
    }
    if (s.size() != 7 && s.size() != 9) {
        return {};
    }
    return QColor::fromString(s);
}

void IslandConfig::setCustomColor(const QColor &color)
{
    if (!color.isValid() || m_customColor == color) {
        return;
    }
    m_customColor = color;
    saveEntry("customColor", m_customColor.name(QColor::HexRgb));
    Q_EMIT appearanceChanged();
}

void IslandConfig::setCustomAccent(const QColor &color)
{
    if (!color.isValid() || m_customAccent == color) {
        return;
    }
    m_customAccent = color;
    saveEntry("customAccent", m_customAccent.name(QColor::HexRgb));
    Q_EMIT appearanceChanged();
}

void IslandConfig::setCustomTextColor(const QColor &color)
{
    if (!color.isValid() || m_customTextColor == color) {
        return;
    }
    m_customTextColor = color;
    saveEntry("customTextColor", m_customTextColor.name(QColor::HexRgb));
    Q_EMIT appearanceChanged();
}

bool IslandConfig::setCustomColorHex(const QString &hex)
{
    const QColor c = parseHexColor(hex);
    if (!c.isValid()) {
        return false;
    }
    setCustomColor(c);
    return true;
}

bool IslandConfig::setCustomAccentHex(const QString &hex)
{
    const QColor c = parseHexColor(hex);
    if (!c.isValid()) {
        return false;
    }
    setCustomAccent(c);
    return true;
}

bool IslandConfig::setCustomTextColorHex(const QString &hex)
{
    const QColor c = parseHexColor(hex);
    if (!c.isValid()) {
        return false;
    }
    setCustomTextColor(c);
    return true;
}

void IslandConfig::setOpacity(qreal opacity)
{
    const qreal clamped = qBound(0.35, opacity, 1.0);
    if (qFuzzyCompare(m_opacity, clamped)) {
        return;
    }
    m_opacity = clamped;
    saveEntry("opacity", qRound(m_opacity * 100.0));
    Q_EMIT appearanceChanged();
}

void IslandConfig::setDarkOutline(bool enabled)
{
    if (m_darkOutline == enabled) {
        return;
    }
    m_darkOutline = enabled;
    saveEntry("darkOutline", m_darkOutline);
    Q_EMIT appearanceChanged();
}

void IslandConfig::setHoverToOpen(bool enabled)
{
    if (m_hoverToOpen == enabled) {
        return;
    }
    m_hoverToOpen = enabled;
    saveEntry("hoverToOpen", m_hoverToOpen);
    Q_EMIT hoverToOpenChanged();
}

void IslandConfig::setAlignTopPanel(bool align)
{
    if (m_alignTopPanel == align) {
        return;
    }
    m_alignTopPanel = align;
    saveEntry("alignTopPanel", m_alignTopPanel);

    if (m_hasTopPanel) {
        syncTopPanels(m_alignTopPanel);
    }
    Q_EMIT alignTopPanelChanged();
}

void IslandConfig::setTopGap(int gap)
{
    const int clamped = qBound(0, gap, 48);
    if (m_topGap == clamped) {
        return;
    }
    m_topGap = clamped;
    m_hasCustomTopGap = true;
    saveEntry("topGap", m_topGap);
    Q_EMIT topGapChanged();
}

void IslandConfig::setHudEnabled(bool enabled)
{
    if (m_hudEnabled == enabled) {
        return;
    }
    m_hudEnabled = enabled;
    saveEntry("hudEnabled", m_hudEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setTimerEnabled(bool enabled)
{
    if (m_timerEnabled == enabled) {
        return;
    }
    m_timerEnabled = enabled;
    saveEntry("timerEnabled", m_timerEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setSystemAlertsEnabled(bool enabled)
{
    if (m_systemAlertsEnabled == enabled) {
        return;
    }
    m_systemAlertsEnabled = enabled;
    saveEntry("systemAlertsEnabled", m_systemAlertsEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setPrivacyEnabled(bool enabled)
{
    if (m_privacyEnabled == enabled) {
        return;
    }
    m_privacyEnabled = enabled;
    saveEntry("privacyEnabled", m_privacyEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setWeatherEnabled(bool enabled)
{
    if (m_weatherEnabled == enabled) {
        return;
    }
    m_weatherEnabled = enabled;
    saveEntry("weatherEnabled", m_weatherEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setKdeConnectEnabled(bool enabled)
{
    if (m_kdeConnectEnabled == enabled) {
        return;
    }
    m_kdeConnectEnabled = enabled;
    saveEntry("kdeConnectEnabled", m_kdeConnectEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setTrayEnabled(bool enabled)
{
    if (m_trayEnabled == enabled) {
        return;
    }
    m_trayEnabled = enabled;
    saveEntry("trayEnabled", m_trayEnabled);
    Q_EMIT activitiesChanged();
}

void IslandConfig::setTrayDirection(int direction)
{
    const int clamped = qBound(0, direction, 2);
    if (m_trayDirection == clamped) {
        return;
    }
    m_trayDirection = clamped;
    saveEntry("trayDirection", m_trayDirection);
    Q_EMIT trayDirectionChanged();
}

void IslandConfig::previewTrayDirection(int direction)
{
    const int clamped = qBound(0, direction, 2);
    if (m_trayDirection == clamped) {
        return;
    }
    m_trayDirection = clamped;
    Q_EMIT trayDirectionChanged();
}

void IslandConfig::setNotificationsEnabled(bool enabled)
{
    if (m_notificationsEnabled == enabled) {
        return;
    }
    m_notificationsEnabled = enabled;
    saveEntry("notificationsEnabled", m_notificationsEnabled);
    Q_EMIT notificationsConfigChanged();
}

void IslandConfig::setNotificationDirection(int direction)
{
    const int clamped = qBound(0, direction, 2);
    if (m_notificationDirection == clamped) {
        return;
    }
    m_notificationDirection = clamped;
    saveEntry("notificationDirection", m_notificationDirection);
    Q_EMIT notificationDirectionChanged();
}

void IslandConfig::setDisableNotificationPopups(bool enabled)
{
    if (m_disableNotificationPopups == enabled) {
        return;
    }
    m_disableNotificationPopups = enabled;
    saveEntry("disableNotificationPopups", m_disableNotificationPopups);
    Q_EMIT notificationPopupsChanged();
}

void IslandConfig::setPreferredScreen(const QString &screenName)
{
    const QString trimmed = screenName.trimmed();
    if (m_preferredScreen == trimmed) {
        return;
    }
    m_preferredScreen = trimmed;
    saveEntry("preferredScreen", m_preferredScreen);
    Q_EMIT preferredScreenChanged();
}
