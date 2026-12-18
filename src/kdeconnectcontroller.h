#pragma once

#include <QObject>
#include <QString>

class QTimer;

/**
 * Integrates with KDE Connect (org.kde.kdeconnect) over session D-Bus to
 * display connected phone battery status and expose quick actions (Ring /
 * Find My Phone, Send Clipboard, Open KDE Connect Settings).
 */
class KdeConnectController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY stateChanged)
    Q_PROPERTY(QString deviceId READ deviceId NOTIFY stateChanged)
    Q_PROPERTY(QString deviceName READ deviceName NOTIFY stateChanged)
    Q_PROPERTY(int batteryCharge READ batteryCharge NOTIFY stateChanged)
    Q_PROPERTY(bool batteryCharging READ batteryCharging NOTIFY stateChanged)

public:
    explicit KdeConnectController(QObject *parent = nullptr);

    bool connected() const { return m_connected; }
    QString deviceId() const { return m_deviceId; }
    QString deviceName() const { return m_deviceName; }
    int batteryCharge() const { return m_batteryCharge; }
    bool batteryCharging() const { return m_batteryCharging; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void ringDevice();
    Q_INVOKABLE void sendClipboard();
    Q_INVOKABLE void openSettings();

Q_SIGNALS:
    void stateChanged();
    void phoneAlert(const QString &icon, const QString &text, const QString &accentHex);

private slots:
    void scheduleRefresh();
    void onBatteryRefreshed(bool isCharging, int charge);

private:
    void queryDevices();
    void connectBatterySignal(const QString &deviceId);

    bool m_connected = false;
    bool m_initialized = false;
    QString m_deviceId;
    QString m_deviceName;
    int m_batteryCharge = -1;
    bool m_batteryCharging = false;
    QString m_watchedBatteryId;

    QTimer *m_pollTimer = nullptr;
    QTimer *m_debounceTimer = nullptr;
};
