#pragma once

#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <QVariantMap>

#include <memory>

class JobServerObject;
class JobViewObject;
class QDBusServiceWatcher;

/**
 * Native KDE JobViewServer (org.kde.kuiserver / org.kde.JobViewServerV2 /
 * org.kde.JobViewV3) for Dynamic Island, with automatic fallback to watching
 * Plasmashell's Unity LauncherEntry updates when plasmashell still owns
 * org.kde.kuiserver.
 *
 * When Dynamic Island owns org.kde.kuiserver (e.g. after disabling Plasma's
 * built-in Notifications applet), Pause / Resume / Cancel emit real native
 * suspendRequested / resumeRequested / cancelRequested signals to Dolphin/KIO.
 */
class JobProgressController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY stateChanged)
    Q_PROPERTY(int percent READ percent NOTIFY stateChanged)
    Q_PROPERTY(bool paused READ paused NOTIFY stateChanged)
    Q_PROPERTY(QString label READ label NOTIFY stateChanged)
    Q_PROPERTY(QString speedText READ speedText NOTIFY stateChanged)
    Q_PROPERTY(bool servingDirect READ servingDirect NOTIFY stateChanged)
    Q_PROPERTY(bool suspendable READ suspendable NOTIFY stateChanged)
    Q_PROPERTY(bool killable READ killable NOTIFY stateChanged)

public:
    explicit JobProgressController(QObject *parent = nullptr);
    ~JobProgressController() override;

    bool active() const { return m_active; }
    int percent() const { return m_percent; }
    bool paused() const { return m_paused; }
    QString label() const { return m_label; }
    QString speedText() const { return m_speedText; }
    bool servingDirect() const { return m_servingDirect; }
    bool suspendable() const { return m_suspendable; }
    bool killable() const { return m_killable; }

    /** Focus the app running the job so its own dialog can be used. */
    Q_INVOKABLE void focusFileManager();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void resume();
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void cancel();

private slots:
    void onLauncherUpdate(const QString &application, const QVariantMap &properties);
    void tryRegisterServer();
    void onClientUnregistered(const QString &serviceName);

Q_SIGNALS:
    void stateChanged();

private:
    friend class JobServerObject;
    friend class JobViewObject;

    struct TrackedJob {
        uint id = 0;
        QString objectPath;
        QString ownerService;
        QString desktopEntry;
        QString infoMessage;
        QString destLabel;
        int percent = 0;
        qulonglong speed = 0;
        bool suspended = false;
        bool killable = true;
        bool suspendable = true;
        JobViewObject *dbusObject = nullptr;
    };

    QString createJobView(const QString &ownerService,
                          const QString &desktopEntry,
                          int capabilities,
                          const QVariantMap &hints);
    void updateJobFromV3(uint jobId, const QVariantMap &properties);
    void updateJobPercent(uint jobId, uint percent);
    void updateJobSpeed(uint jobId, qulonglong bytesPerSecond);
    void updateJobSuspended(uint jobId, bool suspended);
    void updateJobInfoMessage(uint jobId, const QString &message);
    void updateJobDescription(uint jobId, uint number, const QString &name, const QString &value);
    void updateJobDestUrl(uint jobId, const QString &destUrl);
    void terminateJob(uint jobId);
    void emitJobSignal(const QString &objectPath, const QString &signalName);
    void recomputeAggregateState();

    bool m_servingDirect = false;
    bool m_active = false;
    int m_percent = 0;
    bool m_paused = false;
    bool m_suspendable = true;
    bool m_killable = true;
    QString m_label;
    QString m_speedText;
    QString m_applicationKey;

    uint m_nextJobId = 1;
    QList<TrackedJob> m_jobs;
    std::unique_ptr<JobServerObject> m_serverObject;
    QDBusServiceWatcher *m_kuiserverWatcher = nullptr;
    QDBusServiceWatcher *m_clientWatcher = nullptr;
};
