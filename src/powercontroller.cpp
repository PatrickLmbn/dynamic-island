#include "powercontroller.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusReply>
#include <QDBusVariant>
#include <QProcess>
#include <QTimer>
#include <QVariantMap>

namespace {
const QString kUPowerService = QStringLiteral("org.freedesktop.UPower");
const QString kDisplayDevicePath = QStringLiteral("/org/freedesktop/UPower/devices/DisplayDevice");
const QString kDeviceInterface = QStringLiteral("org.freedesktop.UPower.Device");

const QString kPowerDevilService = QStringLiteral("org.kde.Solid.PowerManagement");
const QString kPowerProfilePath = QStringLiteral("/org/kde/Solid/PowerManagement/Actions/PowerProfile");
const QString kPowerProfileInterface =
    QStringLiteral("org.kde.Solid.PowerManagement.Actions.PowerProfile");
const QString kPolicyAgentPath = QStringLiteral("/org/kde/Solid/PowerManagement/PolicyAgent");
const QString kPolicyAgentInterface =
    QStringLiteral("org.kde.Solid.PowerManagement.PolicyAgent");

QString formatDuration(qint64 seconds)
{
    if (seconds <= 0) {
        return {};
    }
    const qint64 hours = seconds / 3600;
    const qint64 minutes = (seconds % 3600) / 60;
    if (hours > 0) {
        return QStringLiteral("%1h %2m").arg(hours).arg(minutes);
    }
    return QStringLiteral("%1m").arg(minutes);
}

QVariant unwrapVariant(const QVariant &value)
{
    if (value.userType() == qMetaTypeId<QDBusVariant>()) {
        return value.value<QDBusVariant>().variant();
    }
    return value;
}

} // namespace

PowerController::PowerController(QObject *parent)
    : QObject(parent)
{
    m_batteryTimer = new QTimer(this);
    m_batteryTimer->setInterval(10000);
    connect(m_batteryTimer, &QTimer::timeout, this, &PowerController::readBattery);
    m_batteryTimer->start();

    m_inhibitorTimer = new QTimer(this);
    m_inhibitorTimer->setInterval(10000);
    connect(m_inhibitorTimer, &QTimer::timeout, this, &PowerController::readInhibitions);
    m_inhibitorTimer->start();

    QDBusConnection::systemBus().connect(
        kUPowerService, kDisplayDevicePath,
        QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("PropertiesChanged"), this,
        SLOT(onUPowerPropertiesChanged(QString,QVariantMap,QStringList)));

    QDBusConnection::sessionBus().connect(
        kPowerDevilService, kPowerProfilePath, kPowerProfileInterface,
        QStringLiteral("currentProfileChanged"), this, SLOT(onProfileChanged(QString)));
    QDBusConnection::sessionBus().connect(
        kPowerDevilService, kPowerProfilePath, kPowerProfileInterface,
        QStringLiteral("profileChoicesChanged"), this,
        SLOT(onProfilesChanged(QStringList)));

    QDBusConnection::sessionBus().connect(
        kPowerDevilService, kPolicyAgentPath,
        QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("PropertiesChanged"), this,
        SLOT(onPolicyAgentChanged(QString,QVariantMap,QStringList)));

    readBattery();
    readProfile();
    readInhibitions();
}

PowerController::~PowerController()
{
    if (m_manualCookie != 0) {
        QDBusMessage message = QDBusMessage::createMethodCall(
            kPowerDevilService, kPolicyAgentPath, kPolicyAgentInterface,
            QStringLiteral("ReleaseInhibition"));
        message << m_manualCookie;
        QDBusConnection::sessionBus().call(message, QDBus::NoBlock);
    }
}

void PowerController::readBattery()
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        kUPowerService, kDisplayDevicePath,
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    message << kDeviceInterface;
    const QDBusMessage reply = QDBusConnection::systemBus().call(message);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return;
    }

    const QVariant argument = unwrapVariant(reply.arguments().at(0));
    if (argument.userType() != qMetaTypeId<QDBusArgument>()) {
        return;
    }
    QDBusArgument dbusArgument = argument.value<QDBusArgument>();
    const QVariantMap properties = qdbus_cast<QVariantMap>(dbusArgument);

    m_hasBattery = properties.value(QStringLiteral("IsPresent")).toBool();
    m_batteryPercent = qRound(properties.value(QStringLiteral("Percentage")).toDouble());

    int health = properties.value(QStringLiteral("Capacity")).toInt();
    if (health <= 0) {
        const double full = properties.value(QStringLiteral("EnergyFull")).toDouble();
        const double design = properties.value(QStringLiteral("EnergyFullDesign")).toDouble();
        if (design > 0.0) {
            health = qRound(full / design * 100.0);
        }
    }
    m_batteryHealth = qBound(0, health, 100);

    const uint endThreshold = properties.value(QStringLiteral("ChargeEndThreshold")).toUInt();
    if (endThreshold > 0 && endThreshold < 100) {
        m_chargeHint = QStringLiteral(
            "Battery is configured to charge up to approximately %1%.")
                           .arg(endThreshold);
    } else {
        m_chargeHint.clear();
    }

    const uint state = properties.value(QStringLiteral("State")).toUInt();
    switch (state) {
    case 1:
        m_batteryState = QStringLiteral("Charging");
        m_charging = true;
        break;
    case 2:
        m_batteryState = QStringLiteral("Not charging");
        m_charging = false;
        break;
    case 3:
        m_batteryState = QStringLiteral("Battery empty");
        m_charging = false;
        break;
    case 4:
        m_batteryState = QStringLiteral("Fully charged");
        m_charging = true;
        break;
    case 5:
        m_batteryState = QStringLiteral("Not charging");
        m_charging = false;
        break;
    case 6:
        m_batteryState = QStringLiteral("Discharging");
        m_charging = false;
        break;
    default:
        m_batteryState = QStringLiteral("Unknown");
        m_charging = false;
        break;
    }

    if (state == 1) {
        m_timeRemaining = formatDuration(
            properties.value(QStringLiteral("TimeToFull")).toLongLong());
    } else if (state == 2 || state == 6) {
        m_timeRemaining = formatDuration(
            properties.value(QStringLiteral("TimeToEmpty")).toLongLong());
    } else {
        m_timeRemaining.clear();
    }

    m_batteryIcon = properties.value(QStringLiteral("IconName")).toString();
    if (m_batteryIcon.isEmpty()) {
        m_batteryIcon = m_charging ? QStringLiteral("battery-good-charging-symbolic")
                                   : QStringLiteral("battery-good-symbolic");
    }

    Q_EMIT batteryChanged();
}

void PowerController::readProfile()
{
    QDBusInterface iface(kPowerDevilService, kPowerProfilePath, kPowerProfileInterface,
                         QDBusConnection::sessionBus());
    if (!iface.isValid()) {
        return;
    }

    const QDBusReply<QString> current = iface.call(QStringLiteral("currentProfile"));
    if (current.isValid() && current.value() != m_profile) {
        m_profile = current.value();
        Q_EMIT profileChanged();
    }

    const QDBusReply<QStringList> choices = iface.call(QStringLiteral("profileChoices"));
    if (choices.isValid() && choices.value() != m_profiles) {
        m_profiles = choices.value();
        Q_EMIT profileChanged();
    }
}

void PowerController::readInhibitions()
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        kPowerDevilService, kPolicyAgentPath, kPolicyAgentInterface,
        QStringLiteral("ListInhibitions"));
    const QDBusMessage reply = QDBusConnection::sessionBus().call(message, QDBus::Block, 800);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return;
    }

    const QVariant argument = unwrapVariant(reply.arguments().at(0));
    if (argument.userType() != qMetaTypeId<QDBusArgument>()) {
        return;
    }

    const QDBusArgument dbusArgument = argument.value<QDBusArgument>();
    QVariantList inhibitors;
    dbusArgument.beginArray();
    while (!dbusArgument.atEnd()) {
        const QStringList pair = qdbus_cast<QStringList>(dbusArgument);
        if (pair.size() < 2) {
            continue;
        }
        QVariantMap entry;
        entry.insert(QStringLiteral("who"), pair.at(0));
        entry.insert(QStringLiteral("reason"), pair.at(1));
        inhibitors.append(entry);
    }
    dbusArgument.endArray();

    if (inhibitors != m_inhibitors) {
        m_inhibitors = inhibitors;
        Q_EMIT inhibitorsChanged();
    }
}

void PowerController::onUPowerPropertiesChanged(const QString &interface,
                                                const QVariantMap &changed,
                                                const QStringList &)
{
    Q_UNUSED(changed);
    if (interface == kDeviceInterface) {
        readBattery();
    }
}

void PowerController::onProfileChanged(const QString &profile)
{
    if (m_profile == profile) {
        return;
    }
    m_profile = profile;
    Q_EMIT profileChanged();
}

void PowerController::onProfilesChanged(const QStringList &profiles)
{
    if (m_profiles == profiles) {
        return;
    }
    m_profiles = profiles;
    Q_EMIT profileChanged();
}

void PowerController::onPolicyAgentChanged(const QString &interface,
                                           const QVariantMap &changed,
                                           const QStringList &)
{
    Q_UNUSED(changed);
    if (interface == kPolicyAgentInterface) {
        readInhibitions();
    }
}

void PowerController::setProfile(const QString &profile)
{
    if (profile.isEmpty() || m_profile == profile || !m_profiles.contains(profile)) {
        return;
    }

    QDBusMessage message = QDBusMessage::createMethodCall(
        kPowerDevilService, kPowerProfilePath, kPowerProfileInterface,
        QStringLiteral("setProfile"));
    message << profile;
    QDBusConnection::sessionBus().asyncCall(message);

    m_profile = profile;
    Q_EMIT profileChanged();
}

void PowerController::setManualBlock(bool enabled)
{
    if ((m_manualCookie != 0) == enabled) {
        return;
    }

    QDBusInterface iface(kPowerDevilService, kPolicyAgentPath, kPolicyAgentInterface,
                         QDBusConnection::sessionBus());
    if (!iface.isValid()) {
        return;
    }

    if (enabled) {
        const QDBusReply<uint> reply = iface.call(
            QStringLiteral("AddInhibition"), uint(3), QStringLiteral("dynamic-island"),
            QStringLiteral("Manually block sleep and screen locking"));
        if (reply.isValid()) {
            m_manualCookie = reply.value();
        }
    } else if (m_manualCookie != 0) {
        iface.call(QStringLiteral("ReleaseInhibition"), m_manualCookie);
        m_manualCookie = 0;
    }

    Q_EMIT manualBlockChanged();
    QTimer::singleShot(250, this, &PowerController::readInhibitions);
}

void PowerController::unblockInhibitor(const QString &who, const QString &why)
{
    QDBusInterface iface(kPowerDevilService, kPolicyAgentPath, kPolicyAgentInterface,
                         QDBusConnection::sessionBus());
    if (!iface.isValid()) {
        return;
    }
    iface.call(QStringLiteral("SetInhibitionAllowed"), who, why, false);
    QTimer::singleShot(250, this, &PowerController::readInhibitions);
}

void PowerController::refresh()
{
    readBattery();
    readProfile();
    readInhibitions();
}

void PowerController::openSettings()
{
    QProcess::startDetached(QStringLiteral("kcmshell6"),
                            {QStringLiteral("kcm_powerdevilprofilesconfig")});
}
