#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

#include <functional>

class QTimer;

/**
 * Watches and controls the Wi-Fi radio through NetworkManager's `nmcli`.
 * Reports whether Wi-Fi is available/enabled, the active SSID and signal,
 * a short list of nearby networks, and can connect to saved/open networks.
 */
class NetworkController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY statusChanged)
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY statusChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY statusChanged)
    Q_PROPERTY(QString ssid READ ssid NOTIFY statusChanged)
    Q_PROPERTY(int signal READ signal NOTIFY statusChanged)
    Q_PROPERTY(QString interfaceName READ interfaceName NOTIFY statusChanged)
    Q_PROPERTY(QString connectionName READ connectionName NOTIFY statusChanged)
    Q_PROPERTY(qreal rxRate READ rxRate NOTIFY statusChanged)
    Q_PROPERTY(qreal txRate READ txRate NOTIFY statusChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QString connectingSsid READ connectingSsid NOTIFY busyChanged)
    Q_PROPERTY(bool disconnecting READ disconnecting NOTIFY busyChanged)
    Q_PROPERTY(QString iconName READ iconName NOTIFY statusChanged)
    Q_PROPERTY(QVariantList networks READ networks NOTIFY networksChanged)

public:
    explicit NetworkController(QObject *parent = nullptr);

    bool available() const { return m_available; }
    bool wifiEnabled() const { return m_enabled; }
    bool connected() const { return m_connected; }
    QString ssid() const { return m_ssid; }
    int signal() const { return m_signal; }
    QString interfaceName() const { return m_iface; }
    QString connectionName() const { return m_connectionName; }
    qreal rxRate() const { return m_rxRate; }
    qreal txRate() const { return m_txRate; }
    bool scanning() const { return m_scanning; }
    QString connectingSsid() const { return m_connectingSsid; }
    bool disconnecting() const { return m_disconnecting; }
    QString iconName() const;
    QVariantList networks() const { return m_networks; }

    Q_INVOKABLE void setWifiEnabled(bool enabled);
    Q_INVOKABLE void connectTo(const QString &ssid);
    Q_INVOKABLE void disconnectNetwork();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void rescan();
    Q_INVOKABLE void openSettings();

Q_SIGNALS:
    void statusChanged();
    void networksChanged();
    void scanningChanged();
    void busyChanged();

private:
    void poll();
    void runScan(const QString &program, const QStringList &arguments);
    void finishPoll(bool available, bool enabled, const QVariantList &networks,
                    const QString &iface, const QString &connectionName);

    QTimer *m_timer = nullptr;
    bool m_busy = false;

    bool m_available = false;
    bool m_enabled = false;
    bool m_connected = false;
    QString m_ssid;
    int m_signal = 0;
    QString m_iface;
    QString m_connectionName;
    qreal m_rxRate = 0;
    qreal m_txRate = 0;
    qint64 m_lastRx = 0;
    qint64 m_lastTx = 0;
    qint64 m_lastSampleAt = 0;
    bool m_scanning = false;
    QString m_connectingSsid;
    bool m_disconnecting = false;
    QVariantList m_networks;
};
