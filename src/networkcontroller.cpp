#include "networkcontroller.h"

#include <QDBusConnection>
#include <QDBusPendingCall>
#include <QDBusMessage>
#include <QDateTime>
#include <QFile>
#include <QHash>
#include <QProcess>
#include <QProcessEnvironment>
#include <QTimer>
#include <QVariantMap>

#include <algorithm>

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

// nmcli's terse mode escapes ':' as '\:' and '\' as '\\'.
QStringList splitEscaped(const QString &line)
{
    QStringList fields;
    QString current;
    bool escaped = false;
    for (const QChar ch : line) {
        if (escaped) {
            current.append(ch);
            escaped = false;
        } else if (ch == QLatin1Char('\\')) {
            escaped = true;
        } else if (ch == QLatin1Char(':')) {
            fields.append(current);
            current.clear();
        } else {
            current.append(ch);
        }
    }
    fields.append(current);
    return fields;
}

} // namespace

NetworkController::NetworkController(QObject *parent)
    : QObject(parent)
{
    m_timer = new QTimer(this);
    m_timer->setInterval(4000);
    connect(m_timer, &QTimer::timeout, this, &NetworkController::poll);
    m_timer->start();

    poll();
    QTimer::singleShot(1200, this, &NetworkController::rescan);
}

QString NetworkController::iconName() const
{
    if (!m_available || !m_enabled || !m_connected) {
        return QStringLiteral("network-wireless-disconnected-symbolic");
    }
    const int level = m_signal >= 75 ? 100 : (m_signal >= 50 ? 75 : (m_signal >= 25 ? 50 : 25));
    return QStringLiteral("network-wireless-connected-%1-symbolic").arg(level);
}

void NetworkController::poll()
{
    if (m_busy) {
        return;
    }
    m_busy = true;

    runProcess(this, QStringLiteral("nmcli"),
               {QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("WIFI,WIFI-HW"),
                QStringLiteral("general")},
               [this](int exitCode, const QString &output) {
                   bool available = false;
                   bool enabled = false;
                   if (exitCode == 0) {
                       const QStringList fields = output.trimmed().split(QLatin1Char(':'));
                       if (fields.size() >= 2) {
                           enabled = fields.at(0) == QLatin1String("enabled");
                           available = fields.at(1) != QLatin1String("missing");
                       } else if (fields.size() == 1 && !fields.at(0).isEmpty()) {
                           enabled = fields.at(0) == QLatin1String("enabled");
                           available = true;
                       }
                   }

                   if (!available || !enabled) {
                       finishPoll(available, enabled, {}, {}, {});
                       return;
                   }

                   runProcess(this, QStringLiteral("nmcli"),
                              {QStringLiteral("-t"), QStringLiteral("-f"),
                               QStringLiteral("IN-USE,SSID,SIGNAL,SECURITY"),
                               QStringLiteral("device"), QStringLiteral("wifi"),
                               QStringLiteral("list")},
                              [this](int listExit, const QString &listOutput) {
                                  QVariantList networks;
                                  if (listExit == 0) {
                                      QHash<QString, QVariantMap> bySsid;
                                      const QStringList lines = listOutput.split(QLatin1Char('\n'));
                                      for (const QString &line : lines) {
                                          if (line.trimmed().isEmpty()) {
                                              continue;
                                          }
                                          const QStringList fields = splitEscaped(line);
                                          if (fields.size() < 4) {
                                              continue;
                                          }
                                          const QString ssid = fields.at(1);
                                          if (ssid.isEmpty()) {
                                              continue;
                                          }
                                          const int strength = qBound(0, fields.at(2).toInt(), 100);
                                          const bool active = fields.at(0).trimmed() == QLatin1String("*");

                                          QVariantMap entry;
                                          entry.insert(QStringLiteral("ssid"), ssid);
                                          entry.insert(QStringLiteral("signal"), strength);
                                          entry.insert(QStringLiteral("security"), fields.at(3).trimmed());
                                          entry.insert(QStringLiteral("active"), active);

                                          auto existing = bySsid.find(ssid);
                                          if (existing == bySsid.end()) {
                                              bySsid.insert(ssid, entry);
                                          } else {
                                              const int oldStrength = existing->value(QStringLiteral("signal")).toInt();
                                              if (strength > oldStrength) {
                                                  entry.insert(QStringLiteral("active"),
                                                               active
                                                                   || existing->value(QStringLiteral("active")).toBool());
                                                  *existing = entry;
                                              } else if (active) {
                                                  existing->insert(QStringLiteral("active"), true);
                                              }
                                          }
                                      }

                                      networks.reserve(bySsid.size());
                                      for (auto it = bySsid.cbegin(); it != bySsid.cend(); ++it) {
                                          networks.append(it.value());
                                      }
                                      std::stable_sort(networks.begin(), networks.end(),
                                                       [](const QVariant &a, const QVariant &b) {
                                                           const QVariantMap ma = a.toMap();
                                                           const QVariantMap mb = b.toMap();
                                                           const bool aa = ma.value(QStringLiteral("active")).toBool();
                                                           const bool ab = mb.value(QStringLiteral("active")).toBool();
                                                           if (aa != ab) {
                                                               return aa;
                                                           }
                                                           return ma.value(QStringLiteral("signal")).toInt()
                                                               > mb.value(QStringLiteral("signal")).toInt();
                                                       });
                                  }
                                  runProcess(this, QStringLiteral("nmcli"),
                                             {QStringLiteral("-t"), QStringLiteral("-f"),
                                              QStringLiteral("NAME,TYPE,DEVICE"),
                                              QStringLiteral("connection"), QStringLiteral("show"),
                                              QStringLiteral("--active")},
                                             [this, networks](int activeExit,
                                                              const QString &activeOutput) {
                                                 QString iface;
                                                 QString connectionName;
                                                 if (activeExit == 0) {
                                                     const QStringList activeLines =
                                                         activeOutput.split(QLatin1Char('\n'));
                                                     for (const QString &activeLine : activeLines) {
                                                         const QStringList parts = splitEscaped(activeLine);
                                                         if (parts.size() >= 3
                                                             && parts.at(1) == QLatin1String("802-11-wireless")) {
                                                             connectionName = parts.at(0);
                                                             iface = parts.at(2);
                                                             break;
                                                         }
                                                     }
                                                 }
                                                 finishPoll(true, true, networks, iface, connectionName);
                                             });
                              });
               });
}

void NetworkController::finishPoll(bool available, bool enabled, const QVariantList &networks,
                                   const QString &iface, const QString &connectionName)
{
    m_busy = false;

    QString ssid;
    int signal = 0;
    bool connected = false;
    for (const QVariant &entry : networks) {
        const QVariantMap map = entry.toMap();
        if (map.value(QStringLiteral("active")).toBool()) {
            ssid = map.value(QStringLiteral("ssid")).toString();
            signal = map.value(QStringLiteral("signal")).toInt();
            connected = true;
            break;
        }
    }
    if (enabled && !connectionName.isEmpty()) {
        connected = true;
        if (ssid.isEmpty()) {
            ssid = connectionName;
        }
    }

    qreal rxRate = 0;
    qreal txRate = 0;
    if (connected && !iface.isEmpty()) {
        const auto readCounter = [](const QString &path) -> qint64 {
            QFile file(path);
            if (!file.open(QIODevice::ReadOnly)) {
                return -1;
            }
            bool ok = false;
            const qint64 value = QString::fromUtf8(file.readAll()).trimmed().toLongLong(&ok);
            return ok ? value : -1;
        };
        const QString base = QStringLiteral("/sys/class/net/%1/statistics/").arg(iface);
        const qint64 rx = readCounter(base + QStringLiteral("rx_bytes"));
        const qint64 tx = readCounter(base + QStringLiteral("tx_bytes"));
        const qint64 now = QDateTime::currentMSecsSinceEpoch();

        if (m_iface == iface && m_lastSampleAt > 0 && now > m_lastSampleAt
            && m_lastRx >= 0 && m_lastTx >= 0 && rx >= m_lastRx && tx >= m_lastTx) {
            const qreal seconds = (now - m_lastSampleAt) / 1000.0;
            rxRate = (rx - m_lastRx) / seconds;
            txRate = (tx - m_lastTx) / seconds;
        }
        m_lastRx = rx;
        m_lastTx = tx;
        m_lastSampleAt = now;
    } else {
        m_lastRx = -1;
        m_lastTx = -1;
        m_lastSampleAt = 0;
    }

    const bool statusDirty = (available != m_available || enabled != m_enabled
                              || connected != m_connected || ssid != m_ssid || signal != m_signal
                              || iface != m_iface || connectionName != m_connectionName
                              || !qFuzzyCompare(1.0 + rxRate, 1.0 + m_rxRate)
                              || !qFuzzyCompare(1.0 + txRate, 1.0 + m_txRate));
    m_available = available;
    m_enabled = enabled;
    m_connected = connected;
    m_ssid = ssid;
    m_signal = signal;
    m_iface = iface;
    m_connectionName = connectionName;
    m_rxRate = rxRate;
    m_txRate = txRate;

    if (statusDirty) {
        Q_EMIT statusChanged();
    }
    if (networks != m_networks) {
        m_networks = networks;
        Q_EMIT networksChanged();
    }
}

void NetworkController::setWifiEnabled(bool enabled)
{
    if (!m_available || m_enabled == enabled) {
        return;
    }
    QProcess::startDetached(QStringLiteral("nmcli"),
                            {QStringLiteral("radio"), QStringLiteral("wifi"),
                             enabled ? QStringLiteral("on") : QStringLiteral("off")});
    m_enabled = enabled;
    m_connected = false;
    m_ssid.clear();
    m_signal = 0;
    Q_EMIT statusChanged();
    QTimer::singleShot(1200, this, &NetworkController::refresh);
    QTimer::singleShot(3500, this, &NetworkController::refresh);
}

void NetworkController::connectTo(const QString &ssid)
{
    if (ssid.isEmpty() || m_connectingSsid == ssid) {
        return;
    }

    m_connectingSsid = ssid;
    Q_EMIT busyChanged();

    auto *process = new QProcess(this);
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    process->setProcessEnvironment(environment);
    connect(process, &QProcess::finished, this,
            [this, process, ssid](int exitCode, QProcess::ExitStatus status) {
                const QString error = QString::fromUtf8(process->readAllStandardError()).trimmed();
                process->deleteLater();
                if (m_connectingSsid == ssid) {
                    m_connectingSsid.clear();
                    Q_EMIT busyChanged();
                }
                if (status == QProcess::NormalExit && exitCode == 0) {
                    refresh();
                    return;
                }

                QString body = QStringLiteral("Could not connect to \"%1\"").arg(ssid);
                if (!error.isEmpty()) {
                    body += QStringLiteral(": ") + error.simplified();
                }
                QDBusMessage message = QDBusMessage::createMethodCall(
                    QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("/org/freedesktop/Notifications"),
                    QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("Notify"));
                message << QStringLiteral("Dynamic Island") << uint(0)
                        << QStringLiteral("network-wireless") << QStringLiteral("Wi-Fi")
                        << body << QStringList() << QVariantMap() << int(4000);
                QDBusConnection::sessionBus().asyncCall(message);
            });
    process->start(QStringLiteral("nmcli"),
                   {QStringLiteral("device"), QStringLiteral("wifi"),
                    QStringLiteral("connect"), ssid});

    QTimer::singleShot(2500, this, &NetworkController::refresh);
    QTimer::singleShot(6000, this, &NetworkController::refresh);
}

void NetworkController::disconnectNetwork()
{
    if (m_iface.isEmpty() || m_disconnecting) {
        return;
    }
    m_disconnecting = true;
    Q_EMIT busyChanged();

    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this,
            [this, process](int, QProcess::ExitStatus) {
                process->deleteLater();
                m_disconnecting = false;
                Q_EMIT busyChanged();
                refresh();
            });
    process->start(QStringLiteral("nmcli"),
                   {QStringLiteral("device"), QStringLiteral("disconnect"), m_iface});
}

void NetworkController::refresh()
{
    poll();
    QTimer::singleShot(1200, this, &NetworkController::rescan);
}

void NetworkController::runScan(const QString &program, const QStringList &arguments)
{
    if (m_scanning) {
        return;
    }
    m_scanning = true;
    Q_EMIT scanningChanged();

    auto *process = new QProcess(this);
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    process->setProcessEnvironment(environment);
    connect(process, &QProcess::finished, this,
            [this, process](int exitCode, QProcess::ExitStatus status) {
                const QString error = QString::fromUtf8(process->readAllStandardError()).trimmed();
                process->deleteLater();

                Q_UNUSED(error);
                m_scanning = false;
                if (status == QProcess::NormalExit && exitCode == 0) {
                    QTimer::singleShot(1200, this, &NetworkController::refresh);
                    QTimer::singleShot(4000, this, &NetworkController::refresh);
                }
                Q_EMIT scanningChanged();
            });
    process->start(program, arguments);
}

void NetworkController::rescan()
{
    runScan(QStringLiteral("nmcli"),
            {QStringLiteral("device"), QStringLiteral("wifi"), QStringLiteral("rescan")});
}


void NetworkController::openSettings()
{
    QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_networkmanagement")});
}
