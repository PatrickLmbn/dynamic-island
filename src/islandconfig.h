#pragma once

#include <KConfigWatcher>

#include <QColor>
#include <QObject>
#include <QString>

/**
 * Persistent configuration object backed by ~/.config/dynamicislandrc,
 * plus live detection of KDE Plasma top-edge panels.
 */
class IslandConfig : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int colorMode READ colorMode WRITE setColorMode NOTIFY appearanceChanged)
    Q_PROPERTY(QColor customColor READ customColor WRITE setCustomColor NOTIFY appearanceChanged)
    Q_PROPERTY(QColor customAccent READ customAccent WRITE setCustomAccent NOTIFY appearanceChanged)
    Q_PROPERTY(QColor customTextColor READ customTextColor WRITE setCustomTextColor NOTIFY appearanceChanged)
    Q_PROPERTY(qreal opacity READ opacity WRITE setOpacity NOTIFY appearanceChanged)
    Q_PROPERTY(bool darkOutline READ darkOutline WRITE setDarkOutline NOTIFY appearanceChanged)
    Q_PROPERTY(bool hoverToOpen READ hoverToOpen WRITE setHoverToOpen NOTIFY hoverToOpenChanged)
    Q_PROPERTY(bool reserveSpace READ reserveSpace CONSTANT)
    Q_PROPERTY(int topGap READ topGap WRITE setTopGap NOTIFY topGapChanged)
    Q_PROPERTY(bool hasTopPanel READ hasTopPanel NOTIFY hasTopPanelChanged)
    Q_PROPERTY(bool alignTopPanel READ alignTopPanel WRITE setAlignTopPanel NOTIFY alignTopPanelChanged)

    // Section 3 Live Activities toggles
    Q_PROPERTY(bool hudEnabled READ hudEnabled WRITE setHudEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(bool timerEnabled READ timerEnabled WRITE setTimerEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(bool systemAlertsEnabled READ systemAlertsEnabled WRITE setSystemAlertsEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(bool privacyEnabled READ privacyEnabled WRITE setPrivacyEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(bool weatherEnabled READ weatherEnabled WRITE setWeatherEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(bool kdeConnectEnabled READ kdeConnectEnabled WRITE setKdeConnectEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(bool trayEnabled READ trayEnabled WRITE setTrayEnabled NOTIFY activitiesChanged)
    Q_PROPERTY(int trayDirection READ trayDirection WRITE setTrayDirection
               NOTIFY trayDirectionChanged)
    Q_PROPERTY(bool notificationsEnabled READ notificationsEnabled WRITE setNotificationsEnabled
               NOTIFY notificationsConfigChanged)
    Q_PROPERTY(int notificationDirection READ notificationDirection WRITE setNotificationDirection
               NOTIFY notificationDirectionChanged)
    Q_PROPERTY(bool disableNotificationPopups READ disableNotificationPopups
               WRITE setDisableNotificationPopups NOTIFY notificationPopupsChanged)
    Q_PROPERTY(QString preferredScreen READ preferredScreen WRITE setPreferredScreen
               NOTIFY preferredScreenChanged)

public:
    explicit IslandConfig(QObject *parent = nullptr);

    int colorMode() const { return m_colorMode; }
    QColor customColor() const { return m_customColor; }
    QColor customAccent() const { return m_customAccent; }
    QColor customTextColor() const { return m_customTextColor; }
    qreal opacity() const { return m_opacity; }
    bool darkOutline() const { return m_darkOutline; }
    bool hoverToOpen() const { return m_hoverToOpen; }
    bool reserveSpace() const { return m_reserveSpace; }
    int topGap() const { return m_topGap; }
    bool hasTopPanel() const { return m_hasTopPanel; }
    bool alignTopPanel() const { return m_alignTopPanel; }

    bool hudEnabled() const { return m_hudEnabled; }
    bool timerEnabled() const { return m_timerEnabled; }
    bool systemAlertsEnabled() const { return m_systemAlertsEnabled; }
    bool privacyEnabled() const { return m_privacyEnabled; }
    bool weatherEnabled() const { return m_weatherEnabled; }
    bool kdeConnectEnabled() const { return m_kdeConnectEnabled; }
    bool trayEnabled() const { return m_trayEnabled; }
    int trayDirection() const { return m_trayDirection; }
    bool notificationsEnabled() const { return m_notificationsEnabled; }
    int notificationDirection() const { return m_notificationDirection; }
    bool disableNotificationPopups() const { return m_disableNotificationPopups; }
    QString preferredScreen() const { return m_preferredScreen; }

    void setColorMode(int mode);
    void setCustomColor(const QColor &color);
    void setCustomAccent(const QColor &color);
    void setCustomTextColor(const QColor &color);
    void setOpacity(qreal opacity);
    void setDarkOutline(bool enabled);
    void setHoverToOpen(bool enabled);
    void setTopGap(int gap);
    void setAlignTopPanel(bool align);
    void setHudEnabled(bool enabled);
    void setTimerEnabled(bool enabled);
    void setSystemAlertsEnabled(bool enabled);
    void setPrivacyEnabled(bool enabled);
    void setWeatherEnabled(bool enabled);
    void setKdeConnectEnabled(bool enabled);
    void setTrayEnabled(bool enabled);
    void setTrayDirection(int direction);
    void setNotificationsEnabled(bool enabled);
    void setNotificationDirection(int direction);
    void setDisableNotificationPopups(bool enabled);
    void setPreferredScreen(const QString &screenName);

    Q_INVOKABLE bool setCustomColorHex(const QString &hex);
    Q_INVOKABLE bool setCustomAccentHex(const QString &hex);
    Q_INVOKABLE bool setCustomTextColorHex(const QString &hex);
    Q_INVOKABLE void previewTrayDirection(int direction);

Q_SIGNALS:
    void appearanceChanged();
    void hoverToOpenChanged();
    void topGapChanged();
    void hasTopPanelChanged();
    void alignTopPanelChanged();
    void activitiesChanged();
    void trayDirectionChanged();
    void notificationsConfigChanged();
    void notificationDirectionChanged();
    void notificationPopupsChanged();
    void preferredScreenChanged();

private:
    void reloadOwnConfig();
    void refreshTopPanel();
    void syncTopPanels(bool align);

    int m_colorMode = 0;
    QColor m_customColor = QStringLiteral("#111115");
    QColor m_customAccent = QStringLiteral("#ff6b45");
    QColor m_customTextColor = QStringLiteral("#f5f5f7");
    qreal m_opacity = 0.96;
    bool m_darkOutline = true;
    bool m_hoverToOpen = true;
    bool m_reserveSpace = true;
    int m_topGap = 26;
    bool m_hasTopPanel = false;
    bool m_alignTopPanel = true;
    bool m_hasCustomTopGap = false;

    bool m_hudEnabled = true;
    bool m_timerEnabled = true;
    bool m_systemAlertsEnabled = true;
    bool m_privacyEnabled = true;
    bool m_weatherEnabled = true;
    bool m_kdeConnectEnabled = true;
    bool m_trayEnabled = true;
    int m_trayDirection = 0;
    bool m_notificationsEnabled = true;
    int m_notificationDirection = 0;
    bool m_disableNotificationPopups = false;
    QString m_preferredScreen;

    KConfigWatcher::Ptr m_plasmaWatcher;
    KConfigWatcher::Ptr m_selfWatcher;
};
