#include "kdeconnectcontroller.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusReply>
#include <QProcess>
#include <QTimer>

namespace {
const QString kService = QStringLiteral("org.kde.kdeconnect");
const QString kDaemonPath = QStringLiteral("/modules/kdeconnect");
const QString kDaemonIface = QStringLiteral("org.kde.kdeconnect.daemon");
const QString kDeviceIface = QStringLiteral("org.kde.kdeconnect.device");
const QString kBatteryIface = QStringLiteral("org.kde.kdeconnect.device.battery");
const QString kFindMyPhoneIface = QStringLiteral("org.kde.kdeconnect.device.findmyphone");
const QString kClipboardIface = QStringLiteral("org.kde.kdeconnect.device.clipboard");
} // namespace

KdeConnectController::KdeConnectController(QObject *parent)
    : QObject(parent)
{
    m_debounceTimer = new QTimer(this);
    m_debounceTimer->setSingleShot(true);
    m_debounceTimer->setInterval(300);
    connect(m_debounceTimer, &QTimer::timeout, this, &KdeConnectController::queryDevices);

    m_pollTimer = new QTimer(this);
    m_pollTimer->setInterval(20000);
    connect(m_pollTimer, &QTimer::timeout, this, &KdeConnectController::queryDevices);
    m_pollTimer->start();

    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kDaemonPath, kDaemonIface, QStringLiteral("deviceAdded"),
                this, SLOT(scheduleRefresh()));
    bus.connect(kService, kDaemonPath, kDaemonIface, QStringLiteral("deviceRemoved"),
                this, SLOT(scheduleRefresh()));
    bus.connect(kService, kDaemonPath, kDaemonIface, QStringLiteral("deviceVisibilityChanged"),
                this, SLOT(scheduleRefresh()));

    QTimer::singleShot(1400, this, &KdeConnectController::queryDevices);
}

void KdeConnectController::scheduleRefresh()
{
    if (!m_debounceTimer->isActive()) {
        m_debounceTimer->start();
    }
}

void KdeConnectController::refresh()
{
    queryDevices();
}

void KdeConnectController::connectBatterySignal(const QString &deviceId)
{
    if (m_watchedBatteryId == deviceId) {
        return;
    }
    auto bus = QDBusConnection::sessionBus();
    if (!m_watchedBatteryId.isEmpty()) {
        bus.disconnect(kService,
                       QStringLiteral("/modules/kdeconnect/devices/%1/battery").arg(m_watchedBatteryId),
                       kBatteryIface, QStringLiteral("refreshed"),
                       this, SLOT(onBatteryRefreshed(bool,int)));
    }
    m_watchedBatteryId = deviceId;
    if (!m_watchedBatteryId.isEmpty()) {
        bus.connect(kService,
                    QStringLiteral("/modules/kdeconnect/devices/%1/battery").arg(m_watchedBatteryId),
                    kBatteryIface, QStringLiteral("refreshed"),
                    this, SLOT(onBatteryRefreshed(bool,int)));
    }
}

void KdeConnectController::onBatteryRefreshed(bool isCharging, int charge)
{
    const int clamped = (charge >= 0 && charge <= 100) ? charge : -1;
    if (m_batteryCharging != isCharging || m_batteryCharge != clamped) {
        m_batteryCharging = isCharging;
        m_batteryCharge = clamped;
        Q_EMIT stateChanged();
    }
}

void KdeConnectController::queryDevices()
{
    QDBusMessage msg = QDBusMessage::createMethodCall(
        kService, kDaemonPath, kDaemonIface, QStringLiteral("devices"));
    msg << true << true; // onlyReachable, onlyPaired
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 600);

    bool nextConnected = false;
    QString nextId;
    QString nextName;
    int nextCharge = -1;
    bool nextCharging = false;

    if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
        const QStringList ids = reply.arguments().at(0).toStringList();
        if (!ids.isEmpty()) {
            nextId = ids.first();
            nextConnected = true;

            QDBusInterface devIface(
                kService,
                QStringLiteral("/modules/kdeconnect/devices/%1").arg(nextId),
                kDeviceIface,
                QDBusConnection::sessionBus());
            if (devIface.isValid()) {
                nextName = devIface.property("name").toString().trimmed();
            }
            if (nextName.isEmpty()) {
                nextName = tr("Phone");
            }

            QDBusInterface batIface(
                kService,
                QStringLiteral("/modules/kdeconnect/devices/%1/battery").arg(nextId),
                kBatteryIface,
                QDBusConnection::sessionBus());
            if (batIface.isValid()) {
                const QVariant c = batIface.property("charge");
                const QVariant ch = batIface.property("isCharging");
                if (c.isValid()) {
                    const int val = c.toInt();
                    if (val >= 0 && val <= 100) {
                        nextCharge = val;
                    }
                }
                if (ch.isValid()) {
                    nextCharging = ch.toBool();
                }
            }
        }
    }

    const bool wasConnected = m_connected;
    const QString prevName = m_deviceName;

    connectBatterySignal(nextId);

    const bool changed = (m_connected != nextConnected
                          || m_deviceId != nextId
                          || m_deviceName != nextName
                          || m_batteryCharge != nextCharge
                          || m_batteryCharging != nextCharging);

    m_connected = nextConnected;
    m_deviceId = nextId;
    m_deviceName = nextName;
    m_batteryCharge = nextCharge;
    m_batteryCharging = nextCharging;

    if (changed) {
        Q_EMIT stateChanged();
    }

    if (m_initialized && wasConnected != nextConnected) {
        if (nextConnected) {
            const QString label = nextCharge >= 0
                ? tr("%1 · %2%").arg(nextName).arg(nextCharge)
                : tr("%1 Connected").arg(nextName);
            Q_EMIT phoneAlert(QStringLiteral("smartphone-symbolic"), label, QStringLiteral("#60a5fa"));
        } else if (!prevName.isEmpty()) {
            Q_EMIT phoneAlert(QStringLiteral("smartphone-symbolic"),
                              tr("%1 Disconnected").arg(prevName), QStringLiteral("#94a3b8"));
        }
    }
    m_initialized = true;
}

void KdeConnectController::ringDevice()
{
    if (!m_connected || m_deviceId.isEmpty()) {
        return;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(
        kService,
        QStringLiteral("/modules/kdeconnect/devices/%1/findmyphone").arg(m_deviceId),
        kFindMyPhoneIface,
        QStringLiteral("ring"));
    QDBusConnection::sessionBus().asyncCall(msg);
}

void KdeConnectController::sendClipboard()
{
    if (!m_connected || m_deviceId.isEmpty()) {
        return;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(
        kService,
        QStringLiteral("/modules/kdeconnect/devices/%1/clipboard").arg(m_deviceId),
        kClipboardIface,
        QStringLiteral("sendClipboard"));
    QDBusConnection::sessionBus().asyncCall(msg);
}

void KdeConnectController::openSettings()
{
    if (!QProcess::startDetached(QStringLiteral("kdeconnect-settings"), {})) {
        QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_kdeconnect")});
    }
}
