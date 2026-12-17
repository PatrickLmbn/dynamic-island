#include "jobprogresscontroller.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QUrl>
#include <QtGlobal>

namespace {

const QString kKuiserverService = QStringLiteral("org.kde.kuiserver");
const QString kJobViewServerService = QStringLiteral("org.kde.JobViewServer");
const QString kJobViewServerPath = QStringLiteral("/JobViewServer");
const QString kJobViewServerIface = QStringLiteral("org.kde.JobViewServer");
const QString kJobViewServerV2Iface = QStringLiteral("org.kde.JobViewServerV2");
const QString kJobViewV2Iface = QStringLiteral("org.kde.JobViewV2");
const QString kJobViewV3Iface = QStringLiteral("org.kde.JobViewV3");

QVariantMap extractVariantMap(const QVariant &val)
{
    if (val.userType() == QMetaType::QVariantMap) {
        return val.toMap();
    }
    if (val.userType() == qMetaTypeId<QDBusArgument>()) {
        const QDBusArgument arg = val.value<QDBusArgument>();
        if (arg.currentType() == QDBusArgument::MapType) {
            return qdbus_cast<QVariantMap>(arg);
        }
    }
    return {};
}

QVariant unwrapVariant(const QVariant &val)
{
    if (val.userType() == qMetaTypeId<QDBusVariant>()) {
        return val.value<QDBusVariant>().variant();
    }
    return val;
}

QString cleanFilename(const QString &raw)
{
    if (raw.isEmpty()) {
        return {};
    }
    QString path = raw;
    if (path.startsWith(QLatin1String("file://"))) {
        path = QUrl(path).toLocalFile();
    }
    QString name = QFileInfo(path).fileName();
    if (name.endsWith(QLatin1String(".part"))) {
        name.chop(5);
    }
    return name.isEmpty() ? raw : name;
}

} // namespace

// =========================================================================
// /JobViewServer virtual D-Bus object (JobViewServer + JobViewServerV2 + kuiserver)
// =========================================================================
class JobServerObject : public QDBusVirtualObject
{
public:
    explicit JobServerObject(JobProgressController *owner)
        : QDBusVirtualObject(owner)
        , m_owner(owner)
    {
    }

    QString introspect(const QString &) const override
    {
        return QStringLiteral(
            "<interface name=\"org.kde.JobViewServer\">\n"
            "  <method name=\"requestView\">\n"
            "    <arg name=\"appName\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"appIconName\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"capabilities\" type=\"i\" direction=\"in\"/>\n"
            "    <arg name=\"trackerPath\" type=\"o\" direction=\"out\"/>\n"
            "  </method>\n"
            "</interface>\n"
            "<interface name=\"org.kde.JobViewServerV2\">\n"
            "  <method name=\"requestView\">\n"
            "    <arg name=\"desktopEntry\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"capabilities\" type=\"i\" direction=\"in\"/>\n"
            "    <arg name=\"hints\" type=\"a{sv}\" direction=\"in\"/>\n"
            "    <arg name=\"trackerPath\" type=\"o\" direction=\"out\"/>\n"
            "  </method>\n"
            "</interface>\n"
            "<interface name=\"org.kde.kuiserver\">\n"
            "  <method name=\"requiresJobTracker\">\n"
            "    <arg type=\"b\" direction=\"out\"/>\n"
            "  </method>\n"
            "  <method name=\"registerService\">\n"
            "    <arg name=\"service\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"objectPath\" type=\"s\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"emitJobUrlsChanged\"/>\n"
            "  <method name=\"registeredJobContacts\">\n"
            "    <arg type=\"as\" direction=\"out\"/>\n"
            "  </method>\n"
            "</interface>\n");
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        const QString member = message.member();
        const QString iface = message.interface();

        if (member == QLatin1String("requestView")) {
            QString desktopEntry;
            int capabilities = 0x3; // Killable | Suspendable
            QVariantMap hints;

            if (iface == kJobViewServerV2Iface && message.arguments().size() >= 3) {
                desktopEntry = message.arguments().at(0).toString();
                capabilities = message.arguments().at(1).toInt();
                hints = extractVariantMap(message.arguments().at(2));
            } else if (message.arguments().size() >= 3) {
                desktopEntry = message.arguments().at(0).toString();
                capabilities = message.arguments().at(2).toInt();
            }

            const QString path = m_owner->createJobView(
                message.service(), desktopEntry, capabilities, hints);
            QDBusMessage reply = message.createReply(QVariant::fromValue(QDBusObjectPath(path)));
            connection.send(reply);
            return true;
        }

        if (member == QLatin1String("requiresJobTracker")) {
            // false = we are tracking jobs in Dynamic Island, so Dolphin/KIO
            // should NOT open its own standalone KWidgetJobTracker dialog.
            connection.send(message.createReply(false));
            return true;
        }

        if (member == QLatin1String("registeredJobContacts")) {
            connection.send(message.createReply(QStringList()));
            return true;
        }

        if (member == QLatin1String("registerService")
            || member == QLatin1String("emitJobUrlsChanged")) {
            connection.send(message.createReply());
            return true;
        }

        return false;
    }

private:
    JobProgressController *m_owner = nullptr;
};

// =========================================================================
// /JobViewServer/JobView_<id> virtual D-Bus object (JobViewV2 + JobViewV3)
// =========================================================================
class JobViewObject : public QDBusVirtualObject
{
public:
    JobViewObject(JobProgressController *owner, uint jobId)
        : QDBusVirtualObject(owner)
        , m_owner(owner)
        , m_jobId(jobId)
    {
    }

    QString introspect(const QString &) const override
    {
        return QStringLiteral(
            "<interface name=\"org.kde.JobViewV3\">\n"
            "  <method name=\"terminate\">\n"
            "    <arg name=\"errorCode\" type=\"u\" direction=\"in\"/>\n"
            "    <arg name=\"errorMessage\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"hints\" type=\"a{sv}\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"update\">\n"
            "    <arg name=\"properties\" type=\"a{sv}\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <signal name=\"updateRequested\"/>\n"
            "  <signal name=\"suspendRequested\"/>\n"
            "  <signal name=\"resumeRequested\"/>\n"
            "  <signal name=\"cancelRequested\"/>\n"
            "</interface>\n"
            "<interface name=\"org.kde.JobViewV2\">\n"
            "  <method name=\"terminate\">\n"
            "    <arg name=\"errorMessage\" type=\"s\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setSuspended\">\n"
            "    <arg name=\"suspended\" type=\"b\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setPercent\">\n"
            "    <arg name=\"percent\" type=\"u\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setSpeed\">\n"
            "    <arg name=\"bytesPerSecond\" type=\"t\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setInfoMessage\">\n"
            "    <arg name=\"message\" type=\"s\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setDescriptionField\">\n"
            "    <arg name=\"number\" type=\"u\" direction=\"in\"/>\n"
            "    <arg name=\"name\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"value\" type=\"s\" direction=\"in\"/>\n"
            "    <arg name=\"res\" type=\"b\" direction=\"out\"/>\n"
            "  </method>\n"
            "  <method name=\"clearDescriptionField\">\n"
            "    <arg name=\"number\" type=\"u\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setTotalAmount\">\n"
            "    <arg name=\"amount\" type=\"t\" direction=\"in\"/>\n"
            "    <arg name=\"unit\" type=\"s\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setProcessedAmount\">\n"
            "    <arg name=\"amount\" type=\"t\" direction=\"in\"/>\n"
            "    <arg name=\"unit\" type=\"s\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setDestUrl\">\n"
            "    <arg name=\"destUrl\" type=\"v\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <method name=\"setError\">\n"
            "    <arg name=\"errorCode\" type=\"u\" direction=\"in\"/>\n"
            "  </method>\n"
            "  <signal name=\"suspendRequested\"/>\n"
            "  <signal name=\"resumeRequested\"/>\n"
            "  <signal name=\"cancelRequested\"/>\n"
            "</interface>\n");
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        const QString member = message.member();

        if (member == QLatin1String("update") && !message.arguments().isEmpty()) {
            const QVariantMap props = extractVariantMap(message.arguments().at(0));
            m_owner->updateJobFromV3(m_jobId, props);
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (member == QLatin1String("terminate")) {
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            m_owner->terminateJob(m_jobId);
            return true;
        }

        if (member == QLatin1String("setPercent") && !message.arguments().isEmpty()) {
            m_owner->updateJobPercent(m_jobId, message.arguments().at(0).toUInt());
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (member == QLatin1String("setSuspended") && !message.arguments().isEmpty()) {
            m_owner->updateJobSuspended(m_jobId, message.arguments().at(0).toBool());
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (member == QLatin1String("setInfoMessage") && !message.arguments().isEmpty()) {
            m_owner->updateJobInfoMessage(m_jobId, message.arguments().at(0).toString());
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (member == QLatin1String("setDescriptionField") && message.arguments().size() >= 3) {
            m_owner->updateJobDescription(m_jobId,
                                          message.arguments().at(0).toUInt(),
                                          message.arguments().at(1).toString(),
                                          message.arguments().at(2).toString());
            if (message.isReplyRequired()) {
                connection.send(message.createReply(true));
            }
            return true;
        }

        if (member == QLatin1String("setDestUrl") && !message.arguments().isEmpty()) {
            const QVariant v = unwrapVariant(message.arguments().at(0));
            m_owner->updateJobDestUrl(m_jobId, v.toString());
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (member == QLatin1String("setSpeed") && !message.arguments().isEmpty()) {
            m_owner->updateJobSpeed(m_jobId, message.arguments().at(0).toULongLong());
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (member == QLatin1String("setTotalAmount")
            || member == QLatin1String("setProcessedAmount")
            || member == QLatin1String("clearDescriptionField")
            || member == QLatin1String("setError")) {
            if (message.isReplyRequired()) {
                connection.send(message.createReply());
            }
            return true;
        }

        return false;
    }

private:
    JobProgressController *m_owner = nullptr;
    uint m_jobId = 0;
};

// =========================================================================
// JobProgressController
// =========================================================================
JobProgressController::JobProgressController(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();

    // Fallback watcher when plasmashell owns org.kde.kuiserver
    bus.connect(
        kKuiserverService,
        QStringLiteral("/org/kde/notificationmanager/jobs"),
        QStringLiteral("com.canonical.Unity.LauncherEntry"),
        QStringLiteral("Update"),
        this, SLOT(onLauncherUpdate(QString,QVariantMap)));

    // Watch for org.kde.kuiserver becoming available (e.g. user disables
    // Plasma's built-in Notifications applet) so we claim it automatically.
    m_kuiserverWatcher = new QDBusServiceWatcher(
        kKuiserverService, bus, QDBusServiceWatcher::WatchForUnregistration, this);
    connect(m_kuiserverWatcher, &QDBusServiceWatcher::serviceUnregistered,
            this, &JobProgressController::tryRegisterServer);

    m_clientWatcher = new QDBusServiceWatcher(
        QString(), bus, QDBusServiceWatcher::WatchForUnregistration, this);
    connect(m_clientWatcher, &QDBusServiceWatcher::serviceUnregistered,
            this, &JobProgressController::onClientUnregistered);

    tryRegisterServer();
}

JobProgressController::~JobProgressController()
{
    auto bus = QDBusConnection::sessionBus();
    for (const TrackedJob &job : m_jobs) {
        bus.unregisterObject(job.objectPath);
    }
    if (m_servingDirect) {
        bus.unregisterObject(kJobViewServerPath);
        bus.unregisterService(kJobViewServerService);
        bus.unregisterService(kKuiserverService);
    }
}

void JobProgressController::tryRegisterServer()
{
    if (m_servingDirect) {
        return;
    }

    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }

    auto *iface = bus.interface();
    if (!iface) {
        return;
    }

    // Only claim org.kde.kuiserver if no other daemon currently owns it.
    if (iface->isServiceRegistered(kKuiserverService)) {
        return;
    }

    if (!m_serverObject) {
        m_serverObject = std::make_unique<JobServerObject>(this);
    }

    if (!bus.registerVirtualObject(kJobViewServerPath, m_serverObject.get(),
                                   QDBusConnection::SingleNode)) {
        return;
    }

    if (!bus.registerService(kKuiserverService)) {
        bus.unregisterObject(kJobViewServerPath);
        return;
    }

    // Also register org.kde.JobViewServer alias (used by some KF6 clients).
    bus.registerService(kJobViewServerService);

    // Notify already-running KIO apps (e.g. open Dolphin windows) that a job
    // tracker is now active so they don't fall back to KWidgetJobTracker.
    QDBusMessage sig = QDBusMessage::createSignal(
        kJobViewServerPath, kKuiserverService, QStringLiteral("requiresJobTrackerChanged"));
    sig << false;
    bus.send(sig);

    m_servingDirect = true;
    recomputeAggregateState();
    Q_EMIT stateChanged();
}

QString JobProgressController::createJobView(const QString &ownerService,
                                             const QString &desktopEntry,
                                             int capabilities,
                                             const QVariantMap &hints)
{
    const uint id = m_nextJobId++;
    const QString path = QStringLiteral("/JobViewServer/JobView_%1").arg(id);

    auto *viewObj = new JobViewObject(this, id);
    QDBusConnection::sessionBus().registerVirtualObject(
        path, viewObj, QDBusConnection::SingleNode);

    TrackedJob job;
    job.id = id;
    job.objectPath = path;
    job.ownerService = ownerService;
    job.desktopEntry = desktopEntry;
    job.killable = (capabilities & 0x1) != 0 || capabilities == 0;
    job.suspendable = (capabilities & 0x2) != 0;
    job.dbusObject = viewObj;

    if (hints.contains(QStringLiteral("infoMessage"))) {
        job.infoMessage = hints.value(QStringLiteral("infoMessage")).toString();
    }

    if (!desktopEntry.isEmpty()) {
        m_applicationKey = desktopEntry;
    }
    if (!ownerService.isEmpty()) {
        m_clientWatcher->addWatchedService(ownerService);
    }

    m_jobs.append(job);
    recomputeAggregateState();
    return path;
}

void JobProgressController::updateJobFromV3(uint jobId, const QVariantMap &properties)
{
    for (TrackedJob &job : m_jobs) {
        if (job.id != jobId) {
            continue;
        }
        if (properties.contains(QStringLiteral("percent"))) {
            job.percent = qBound(0, int(properties.value(QStringLiteral("percent")).toUInt()), 100);
        } else if (properties.contains(QStringLiteral("processedAmount-bytes"))
                   && properties.contains(QStringLiteral("totalAmount-bytes"))) {
            const qulonglong done = properties.value(QStringLiteral("processedAmount-bytes")).toULongLong();
            const qulonglong total = properties.value(QStringLiteral("totalAmount-bytes")).toULongLong();
            if (total > 0) {
                job.percent = qBound(0, int(qRound(double(done) * 100.0 / double(total))), 100);
            }
        }
        if (properties.contains(QStringLiteral("speed"))) {
            job.speed = properties.value(QStringLiteral("speed")).toULongLong();
        }
        if (properties.contains(QStringLiteral("suspended"))) {
            job.suspended = properties.value(QStringLiteral("suspended")).toBool();
        }
        if (properties.contains(QStringLiteral("infoMessage"))) {
            job.infoMessage = properties.value(QStringLiteral("infoMessage")).toString();
        }
        if (properties.contains(QStringLiteral("destUrl"))) {
            const QString name = cleanFilename(
                unwrapVariant(properties.value(QStringLiteral("destUrl"))).toString());
            if (!name.isEmpty()) {
                job.destLabel = name;
            }
        }
        if (properties.contains(QStringLiteral("descriptionValue2"))) {
            const QString name = cleanFilename(
                properties.value(QStringLiteral("descriptionValue2")).toString());
            if (!name.isEmpty()) {
                job.destLabel = name;
            }
        } else if (properties.contains(QStringLiteral("descriptionValue1")) && job.destLabel.isEmpty()) {
            const QString name = cleanFilename(
                properties.value(QStringLiteral("descriptionValue1")).toString());
            if (!name.isEmpty()) {
                job.destLabel = name;
            }
        }
        recomputeAggregateState();
        return;
    }
}

void JobProgressController::updateJobPercent(uint jobId, uint percent)
{
    for (TrackedJob &job : m_jobs) {
        if (job.id == jobId) {
            job.percent = qBound(0, int(percent), 100);
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::updateJobSpeed(uint jobId, qulonglong bytesPerSecond)
{
    for (TrackedJob &job : m_jobs) {
        if (job.id == jobId) {
            job.speed = bytesPerSecond;
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::updateJobSuspended(uint jobId, bool suspended)
{
    for (TrackedJob &job : m_jobs) {
        if (job.id == jobId) {
            job.suspended = suspended;
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::updateJobInfoMessage(uint jobId, const QString &message)
{
    for (TrackedJob &job : m_jobs) {
        if (job.id == jobId) {
            job.infoMessage = message;
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::updateJobDescription(uint jobId, uint number,
                                                 const QString &name, const QString &value)
{
    Q_UNUSED(name);
    for (TrackedJob &job : m_jobs) {
        if (job.id == jobId) {
            if (number == 1 || job.destLabel.isEmpty()) {
                const QString cleaned = cleanFilename(value);
                if (!cleaned.isEmpty()) {
                    job.destLabel = cleaned;
                }
            }
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::updateJobDestUrl(uint jobId, const QString &destUrl)
{
    for (TrackedJob &job : m_jobs) {
        if (job.id == jobId) {
            const QString cleaned = cleanFilename(destUrl);
            if (!cleaned.isEmpty()) {
                job.destLabel = cleaned;
            }
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::terminateJob(uint jobId)
{
    auto bus = QDBusConnection::sessionBus();
    for (int i = 0; i < m_jobs.size(); ++i) {
        if (m_jobs.at(i).id == jobId) {
            const TrackedJob job = m_jobs.takeAt(i);
            bus.unregisterObject(job.objectPath);
            if (job.dbusObject) {
                job.dbusObject->deleteLater();
            }
            recomputeAggregateState();
            return;
        }
    }
}

void JobProgressController::onClientUnregistered(const QString &serviceName)
{
    auto bus = QDBusConnection::sessionBus();
    bool removed = false;
    for (int i = m_jobs.size() - 1; i >= 0; --i) {
        if (m_jobs.at(i).ownerService == serviceName) {
            const TrackedJob job = m_jobs.takeAt(i);
            bus.unregisterObject(job.objectPath);
            if (job.dbusObject) {
                job.dbusObject->deleteLater();
            }
            removed = true;
        }
    }
    m_clientWatcher->removeWatchedService(serviceName);
    if (removed) {
        recomputeAggregateState();
    }
}

void JobProgressController::emitJobSignal(const QString &objectPath, const QString &signalName)
{
    auto bus = QDBusConnection::sessionBus();
    QDBusMessage v3 = QDBusMessage::createSignal(objectPath, kJobViewV3Iface, signalName);
    bus.send(v3);
    QDBusMessage v2 = QDBusMessage::createSignal(objectPath, kJobViewV2Iface, signalName);
    bus.send(v2);
}

void JobProgressController::recomputeAggregateState()
{
    if (!m_servingDirect) {
        return;
    }

    const bool nextActive = !m_jobs.isEmpty();
    int nextPercent = 0;
    bool nextPaused = false;
    bool nextSuspendable = false;
    bool nextKillable = false;
    QString nextLabel;
    QString nextSpeedText;

    if (nextActive) {
        int totalPct = 0;
        qulonglong totalSpeed = 0;
        bool allPaused = true;
        for (const TrackedJob &job : m_jobs) {
            totalPct += job.percent;
            if (!job.suspended) {
                allPaused = false;
                totalSpeed += job.speed;
            }
            if (job.suspendable) {
                nextSuspendable = true;
            }
            if (job.killable) {
                nextKillable = true;
            }
        }
        nextPercent = qBound(0, totalPct / int(m_jobs.size()), 100);
        nextPaused = allPaused;

        const double mbps = double(totalSpeed) / (1024.0 * 1024.0);
        if (totalSpeed == 0) {
            nextSpeedText = QStringLiteral("0 MB/s");
        } else if (mbps >= 10.0) {
            nextSpeedText = QStringLiteral("%1 MB/s").arg(qRound(mbps));
        } else {
            nextSpeedText = QStringLiteral("%1 MB/s").arg(mbps, 0, 'f', 1);
        }

        const TrackedJob &latest = m_jobs.last();
        if (!latest.destLabel.isEmpty()) {
            nextLabel = latest.destLabel;
        } else if (!latest.infoMessage.isEmpty()) {
            nextLabel = latest.infoMessage;
        } else {
            nextLabel = tr("Copying files");
        }
    }

    if (m_active != nextActive || m_percent != nextPercent || m_paused != nextPaused
        || m_suspendable != nextSuspendable || m_killable != nextKillable
        || m_label != nextLabel || m_speedText != nextSpeedText) {
        m_active = nextActive;
        m_percent = nextPercent;
        m_paused = nextPaused;
        m_suspendable = nextSuspendable;
        m_killable = nextKillable;
        m_label = nextLabel;
        m_speedText = nextSpeedText;
        Q_EMIT stateChanged();
    }
}

void JobProgressController::onLauncherUpdate(const QString &application,
                                             const QVariantMap &properties)
{
    // When we own org.kde.kuiserver directly, ignore plasmashell's proxy updates.
    if (m_servingDirect) {
        return;
    }

    const bool visible = properties.value(QStringLiteral("progress-visible"), false).toBool();
    const QString proxy = properties.value(QStringLiteral("proxied-for")).toString();
    const bool active = visible && (proxy.isEmpty() || proxy == QLatin1String("kuiserver"));

    if (active) {
        QString key = application;
        if (key.startsWith(QLatin1String("application://"))) {
            key = key.mid(QStringLiteral("application://").size());
        }
        key = key.trimmed();
        if (!key.isEmpty()) {
            m_applicationKey = key;
        }
    }

    int percent = 0;
    if (active) {
        const double progress = properties.value(QStringLiteral("progress"), 0.0).toDouble();
        percent = qBound(0, int(qRound(progress * 100.0)), 100);
    }

    const QString nextLabel = active ? tr("Copying files") : QString();
    if (m_active != active || m_percent != percent || m_label != nextLabel) {
        m_active = active;
        m_percent = percent;
        m_paused = false;
        m_suspendable = false;
        m_killable = false;
        m_label = nextLabel;
        Q_EMIT stateChanged();
    }
}

void JobProgressController::pause()
{
    if (!m_servingDirect || m_jobs.isEmpty()) {
        focusFileManager();
        return;
    }
    for (TrackedJob &job : m_jobs) {
        if (job.suspendable && !job.suspended) {
            emitJobSignal(job.objectPath, QStringLiteral("suspendRequested"));
            job.suspended = true;
        }
    }
    recomputeAggregateState();
}

void JobProgressController::resume()
{
    if (!m_servingDirect || m_jobs.isEmpty()) {
        focusFileManager();
        return;
    }
    for (TrackedJob &job : m_jobs) {
        if (job.suspended) {
            emitJobSignal(job.objectPath, QStringLiteral("resumeRequested"));
            job.suspended = false;
        }
    }
    recomputeAggregateState();
}

void JobProgressController::togglePause()
{
    if (m_paused) {
        resume();
    } else {
        pause();
    }
}

void JobProgressController::cancel()
{
    if (!m_servingDirect || m_jobs.isEmpty()) {
        focusFileManager();
        return;
    }
    for (const TrackedJob &job : m_jobs) {
        if (job.killable) {
            emitJobSignal(job.objectPath, QStringLiteral("cancelRequested"));
        }
    }
}

void JobProgressController::focusFileManager()
{
    QString key = m_applicationKey.isEmpty()
        ? QStringLiteral("dolphin")
        : m_applicationKey;
    key.remove(QLatin1Char('"')).remove(QLatin1Char('\\'));

    const QString path = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
        + QStringLiteral("/dynamic-island-focus-files.js");
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }
    const QString js = QStringLiteral(
        "var key = \"%1\";"
        "var list = workspace.windowList();"
        "for (var i = 0; i < list.length; i++) {"
        "  var w = list[i];"
        "  var df = (w.desktopFileName || '').toLowerCase();"
        "  var rc = (w.resourceClass || '').toLowerCase();"
        "  var cap = (w.caption || '').toLowerCase();"
        "  if (df.indexOf(key) !== -1 || rc.indexOf(key) !== -1 || cap.indexOf(key) !== -1) {"
        "    if (w.minimized) w.minimized = false;"
        "    workspace.activeWindow = w;"
        "    break;"
        "  }"
        "}")
        .arg(key);
    file.write(js.toUtf8());
    file.close();

    const QString scriptName = QStringLiteral("dynamic-island-focus-files");
    QDBusInterface scripting(QStringLiteral("org.kde.KWin"),
                             QStringLiteral("/Scripting"),
                             QStringLiteral("org.kde.kwin.Scripting"));
    scripting.call(QStringLiteral("unloadScript"), scriptName);
    const QDBusReply<int> id = scripting.call(QStringLiteral("loadScript"), path, scriptName);
    if (!id.isValid() || id.value() < 0) {
        return;
    }
    QDBusInterface script(QStringLiteral("org.kde.KWin"),
                          QStringLiteral("/Scripting/Script%1").arg(id.value()),
                          QStringLiteral("org.kde.kwin.Script"));
    script.call(QStringLiteral("run"));
}
