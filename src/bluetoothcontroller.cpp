#include "bluetoothcontroller.h"

#include <QHash>
#include <QProcess>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QTimer>
#include <QVariantMap>

#include <algorithm>
#include <functional>

namespace {

void runProcess(QObject *owner, const QString &program, const QStringList &arguments,
                std::function<void(int, const QString &)> callback)
{
    auto *process = new QProcess(owner);
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    process->setProcessEnvironment(environment);
    QObject::connect(process, &QProcess::finished, owner,
                     [process, callback](int exitCode, QProcess::ExitStatus status) {
                         const QString output = QString::fromUtf8(process->readAllStandardOutput());
                         process->deleteLater();
                         callback(status == QProcess::NormalExit ? exitCode : -1, output);
                     });
    process->start(program, arguments);
}

QHash<QString, QString> parseDeviceList(const QString &output)
{
    QHash<QString, QString> devices;
    static const QRegularExpression linePattern(
        QStringLiteral("^Device\\s+([0-9A-Fa-f:]{17})\\s+(.*)$"));
    const QStringList lines = output.split(QLatin1Char('\n'));
    for (const QString &line : lines) {
        const QRegularExpressionMatch match = linePattern.match(line.trimmed());
        if (match.hasMatch()) {
            devices.insert(match.captured(1).toUpper(), match.captured(2).trimmed());
        }
    }
    return devices;
}


QString inferType(const QString &name, const QString &icon)
{
    const QString lower = name.toLower();
    const QString iconLower = icon.toLower();
    if (iconLower.contains(QStringLiteral("headset"))
        || iconLower.contains(QStringLiteral("headphone"))
        || lower.contains(QStringLiteral("headset"))
        || lower.contains(QStringLiteral("headphone"))
        || lower.contains(QStringLiteral("studio"))
        || lower.contains(QStringLiteral("eb700"))
        || lower.contains(QStringLiteral("ep210"))
        || lower.contains(QStringLiteral("buds"))
        || lower.contains(QStringLiteral("airpods"))) {
        return QStringLiteral("Headset");
    }
    if (iconLower.contains(QStringLiteral("mouse")) || lower.contains(QStringLiteral("mouse"))) {
        return QStringLiteral("Mouse");
    }
    if (iconLower.contains(QStringLiteral("keyboard")) || lower.contains(QStringLiteral("keyboard"))) {
        return QStringLiteral("Keyboard");
    }
    if (iconLower.contains(QStringLiteral("gaming")) || iconLower.contains(QStringLiteral("joystick"))
        || lower.contains(QStringLiteral("controller")) || lower.contains(QStringLiteral("xbox"))
        || lower.contains(QStringLiteral("dualsense")) || lower.contains(QStringLiteral("gamepad"))) {
        return QStringLiteral("Joystick");
    }
    if (iconLower.contains(QStringLiteral("phone")) || lower.contains(QStringLiteral("phone"))) {
        return QStringLiteral("Phone");
    }
    return QStringLiteral("Device");
}

} // namespace

BluetoothController::BluetoothController(QObject *parent)
    : QObject(parent)
{
    m_timer = new QTimer(this);
    m_timer->setInterval(4000);
    connect(m_timer, &QTimer::timeout, this, &BluetoothController::poll);
    m_timer->start();

    poll();
}

QString BluetoothController::statusText() const
{
    if (!m_available) {
        return QStringLiteral("No adapter");
    }
    if (!m_powered) {
        return QStringLiteral("Off");
    }
    if (!m_connectedName.isEmpty()) {
        return m_connectedName + QStringLiteral(" connected");
    }
    return QStringLiteral("On · no devices");
}

QString BluetoothController::iconName() const
{
    return m_powered ? QStringLiteral("network-bluetooth-activated-symbolic")
                     : QStringLiteral("network-bluetooth-symbolic");
}

void BluetoothController::poll()
{
    if (m_busy) {
        return;
    }
    m_busy = true;

    runProcess(this, QStringLiteral("bluetoothctl"), {QStringLiteral("show")},
               [this](int exitCode, const QString &output) {
                   bool available = false;
                   bool powered = false;
                   if (exitCode == 0) {
                       available = output.contains(QStringLiteral("Controller "));
                       powered = output.contains(QStringLiteral("Powered: yes"));
                   }

                   if (!available || !powered) {
                       finishPoll(available, powered, {});
                       return;
                   }

                   runProcess(this, QStringLiteral("bluetoothctl"),
                              {QStringLiteral("devices"), QStringLiteral("Paired")},
                              [this](int pairedExit, const QString &pairedOutput) {
                                  QHash<QString, QString> paired =
                                      pairedExit == 0 ? parseDeviceList(pairedOutput)
                                                      : QHash<QString, QString>();
                                  runProcess(this, QStringLiteral("bluetoothctl"),
                                             {QStringLiteral("devices"),
                                              QStringLiteral("Connected")},
                                             [this, paired](int connectedExit,
                                                            const QString &connectedOutput) {
                                                 const QHash<QString, QString> connected =
                                                     connectedExit == 0 ? parseDeviceList(connectedOutput)
                                                                        : QHash<QString, QString>();

                                                 QVariantList devices;
                                                 devices.reserve(paired.size() + connected.size());
                                                 QHash<QString, QString> all = paired;
                                                 for (auto it = connected.cbegin(); it != connected.cend(); ++it) {
                                                     if (!all.contains(it.key())) {
                                                         all.insert(it.key(), it.value());
                                                     }
                                                 }

                                                 for (auto it = all.cbegin(); it != all.cend(); ++it) {
                                                     QVariantMap entry;
                                                     entry.insert(QStringLiteral("address"), it.key());
                                                     QString name = it.value();
                                                     if (name.isEmpty()) {
                                                         name = it.key();
                                                     }
                                                     entry.insert(QStringLiteral("name"), name);
                                                     entry.insert(QStringLiteral("connected"),
                                                                  connected.contains(it.key()));
                                                     entry.insert(QStringLiteral("battery"), -1);
                                                     entry.insert(QStringLiteral("icon"),
                                                                  QStringLiteral("preferences-system-bluetooth-symbolic"));
                                                     entry.insert(QStringLiteral("type"),
                                                                  inferType(name, QString()));
                                                     devices.append(entry);
                                                 }

                                                 std::stable_sort(
                                                     devices.begin(), devices.end(),
                                                     [](const QVariant &a, const QVariant &b) {
                                                         const QVariantMap ma = a.toMap();
                                                         const QVariantMap mb = b.toMap();
                                                         const bool ca = ma.value(QStringLiteral("connected")).toBool();
                                                         const bool cb = mb.value(QStringLiteral("connected")).toBool();
                                                         if (ca != cb) {
                                                             return ca;
                                                         }
                                                         return ma.value(QStringLiteral("name")).toString()
                                                                 .localeAwareCompare(
                                                                     mb.value(QStringLiteral("name")).toString()) < 0;
                                                     });

                                                 QString connectedAddress;
                                                 for (const QVariant &value : devices) {
                                                     const QVariantMap map = value.toMap();
                                                     if (map.value(QStringLiteral("connected")).toBool()) {
                                                         connectedAddress =
                                                             map.value(QStringLiteral("address")).toString();
                                                         break;
                                                     }
                                                 }
                                                 if (connectedAddress.isEmpty()) {
                                                     finishPoll(true, true, devices);
                                                     return;
                                                 }

                                                 runProcess(this, QStringLiteral("bluetoothctl"),
                                                            {QStringLiteral("info"), connectedAddress},
                                                            [this, devices, connectedAddress](
                                                                int infoExit, const QString &infoOutput) {
                                                                if (infoExit == 0) {
                                                                    static const QRegularExpression iconRegex(
                                                                        QStringLiteral("^\\s*Icon: (.+)$"),
                                                                        QRegularExpression::MultilineOption);
                                                                    static const QRegularExpression batteryRegex(
                                                                        QStringLiteral("Battery Percentage:.*\\((\\d+)\\)"));
                                                                    const QRegularExpressionMatch iconMatch =
                                                                        iconRegex.match(infoOutput);
                                                                    const QRegularExpressionMatch batteryMatch =
                                                                        batteryRegex.match(infoOutput);

                                                                    QVariantList updated = devices;
                                                                    for (QVariant &value : updated) {
                                                                        QVariantMap map = value.toMap();
                                                                        if (map.value(QStringLiteral("address")).toString()
                                                                            != connectedAddress) {
                                                                            continue;
                                                                        }
                                                                        QString icon;
                                                                        if (iconMatch.hasMatch()) {
                                                                            icon = iconMatch.captured(1).trimmed();
                                                                            map.insert(QStringLiteral("icon"), icon);
                                                                            map.insert(QStringLiteral("type"),
                                                                                       inferType(map.value(QStringLiteral("name")).toString(), icon));
                                                                        }
                                                                        if (batteryMatch.hasMatch()) {
                                                                            map.insert(QStringLiteral("battery"),
                                                                                       batteryMatch.captured(1).toInt());
                                                                        }
                                                                        value = map;
                                                                        break;
                                                                    }
                                                                    finishPoll(true, true, updated);
                                                                    return;
                                                                }
                                                                finishPoll(true, true, devices);
                                                            });
                                             });
                              });
               });
}

void BluetoothController::finishPoll(bool available, bool powered, const QVariantList &devices)
{
    m_busy = false;

    QString connectedName;
    for (const QVariant &entry : devices) {
        const QVariantMap map = entry.toMap();
        if (map.value(QStringLiteral("connected")).toBool()) {
            connectedName = map.value(QStringLiteral("name")).toString();
            break;
        }
    }

    const bool statusDirty = (available != m_available || powered != m_powered
                              || connectedName != m_connectedName);
    m_available = available;
    m_powered = powered;
    m_connectedName = connectedName;

    if (statusDirty) {
        Q_EMIT statusChanged();
    }
    if (devices != m_devices) {
        m_devices = devices;
        Q_EMIT devicesChanged();
    }
}

void BluetoothController::setPowered(bool enabled)
{
    if (!m_available || m_powered == enabled) {
        return;
    }
    QProcess::startDetached(QStringLiteral("bluetoothctl"),
                            {QStringLiteral("power"), enabled ? QStringLiteral("on")
                                                              : QStringLiteral("off")});
    m_powered = enabled;
    if (!enabled) {
        m_connectedName.clear();
        m_devices.clear();
        Q_EMIT devicesChanged();
    }
    Q_EMIT statusChanged();
    QTimer::singleShot(1200, this, &BluetoothController::refresh);
    QTimer::singleShot(3500, this, &BluetoothController::refresh);
}

void BluetoothController::connectDevice(const QString &address)
{
    if (address.isEmpty() || m_busyAddress == address) {
        return;
    }
    m_busyAddress = address;
    m_busyAction = QStringLiteral("connecting");
    Q_EMIT busyChanged();

    runProcess(this, QStringLiteral("bluetoothctl"),
               {QStringLiteral("connect"), address},
               [this, address](int, const QString &) {
                   if (m_busyAddress == address) {
                       m_busyAddress.clear();
                       m_busyAction.clear();
                       Q_EMIT busyChanged();
                   }
                   refresh();
                   QTimer::singleShot(1500, this, &BluetoothController::refresh);
               });
}

void BluetoothController::disconnectDevice(const QString &address)
{
    if (address.isEmpty() || m_busyAddress == address) {
        return;
    }
    m_busyAddress = address;
    m_busyAction = QStringLiteral("disconnecting");
    Q_EMIT busyChanged();

    runProcess(this, QStringLiteral("bluetoothctl"),
               {QStringLiteral("disconnect"), address},
               [this, address](int, const QString &) {
                   if (m_busyAddress == address) {
                       m_busyAddress.clear();
                       m_busyAction.clear();
                       Q_EMIT busyChanged();
                   }
                   refresh();
                   QTimer::singleShot(1200, this, &BluetoothController::refresh);
               });
}

void BluetoothController::refresh()
{
    poll();
}

void BluetoothController::openSettings()
{
    QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_bluetooth")});
}
