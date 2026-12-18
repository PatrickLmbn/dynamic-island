#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

class QTimer;

/**
 * Watches and controls the Bluetooth adapter and paired devices through
 * `bluetoothctl`: adapter power, paired/connected devices, and connecting or
 * disconnecting a device.
 */
class BluetoothController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY statusChanged)
    Q_PROPERTY(bool powered READ powered NOTIFY statusChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY statusChanged)
    Q_PROPERTY(QString iconName READ iconName NOTIFY statusChanged)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(QString busyAddress READ busyAddress NOTIFY busyChanged)
    Q_PROPERTY(QString busyAction READ busyAction NOTIFY busyChanged)

public:
    explicit BluetoothController(QObject *parent = nullptr);

    bool available() const { return m_available; }
    bool powered() const { return m_powered; }
    QString statusText() const;
    QString iconName() const;
    QVariantList devices() const { return m_devices; }
    QString busyAddress() const { return m_busyAddress; }
    QString busyAction() const { return m_busyAction; }

    Q_INVOKABLE void setPowered(bool powered);
    Q_INVOKABLE void connectDevice(const QString &address);
    Q_INVOKABLE void disconnectDevice(const QString &address);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void openSettings();

Q_SIGNALS:
    void statusChanged();
    void devicesChanged();
    void busyChanged();

private:
    void poll();
    void finishPoll(bool available, bool powered, const QVariantList &devices);

    QTimer *m_timer = nullptr;
    bool m_busy = false;

    bool m_available = false;
    bool m_powered = false;
    QVariantList m_devices;
    QString m_connectedName;
    QString m_busyAddress;
    QString m_busyAction;
};
