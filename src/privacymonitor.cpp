#include "privacymonitor.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTimer>

namespace {

bool isIgnoredAudioMonitor(const QJsonObject &props)
{
    // Ignore monitor-sink streams (desktop audio capture / waveform visualizers)
    const QJsonValue monitorVal = props.value(QStringLiteral("stream.monitor"));
    if (monitorVal.isBool() && monitorVal.toBool()) {
        return true;
    }
    if (monitorVal.isString() && monitorVal.toString().compare(QLatin1String("true"), Qt::CaseInsensitive) == 0) {
        return true;
    }

    const QString app = props.value(QStringLiteral("application.name")).toString().toLower();
    const QString bin = props.value(QStringLiteral("application.process.binary")).toString().toLower();
    const QString node = props.value(QStringLiteral("node.name")).toString().toLower();
    const QString target = props.value(QStringLiteral("target.object")).toString().toLower();

    if (bin == QLatin1String("parec") || bin == QLatin1String("pacat")
        || bin == QLatin1String("dynamic-island")
        || app.contains(QLatin1String("dynamic-island"))
        || app.contains(QLatin1String("pavucontrol"))
        || app.contains(QLatin1String("plasma-pa"))
        || app.contains(QLatin1String("cava"))
        || target.endsWith(QLatin1String(".monitor"))) {
        return true;
    }
    if (node.contains(QLatin1String("peak detect"))) {
        return true;
    }
    return false;
}

bool isIgnoredVideoHelper(const QJsonObject &props)
{
    const QString app = props.value(QStringLiteral("application.name")).toString().toLower();
    const QString bin = props.value(QStringLiteral("application.process.binary")).toString().toLower();
    const QString node = props.value(QStringLiteral("node.name")).toString().toLower();

    // Ignore KDE Plasma taskbar hover thumbnails, KWin previews, portal pickers,
    // Xwayland Video Bridge, and virtual display helpers.
    static const QStringList kIgnored = {
        QStringLiteral("plasmashell"),
        QStringLiteral("kwin_wayland"),
        QStringLiteral("kwin"),
        QStringLiteral("xwaylandvideobridge"),
        QStringLiteral("xdg-desktop-portal"),
        QStringLiteral("ezdisplay"),
        QStringLiteral("dynamic-island"),
    };
    for (const QString &kw : kIgnored) {
        if (bin == kw || app == kw || bin.startsWith(kw) || app.contains(kw)) {
            return true;
        }
    }
    if (node.contains(QLatin1String("plasma")) && app.isEmpty()) {
        return true;
    }
    return false;
}

bool isScreencastNode(const QJsonObject &props)
{
    const QString app = props.value(QStringLiteral("application.name")).toString().toLower();
    const QString bin = props.value(QStringLiteral("application.process.binary")).toString().toLower();
    const QString node = props.value(QStringLiteral("node.name")).toString().toLower();
    const QString media = props.value(QStringLiteral("media.name")).toString().toLower();

    static const QStringList kScreenKeywords = {
        QStringLiteral("obs"),
        QStringLiteral("spectacle"),
        QStringLiteral("kooha"),
        QStringLiteral("wf-recorder"),
        QStringLiteral("gpu-screen-recorder"),
        QStringLiteral("simplescreenrecorder"),
        QStringLiteral("vokoscreen"),
        QStringLiteral("screencast"),
        QStringLiteral("screen-cast"),
        QStringLiteral("screen-capture"),
    };

    for (const QString &kw : kScreenKeywords) {
        if (app.contains(kw) || bin.contains(kw) || node.contains(kw) || media.contains(kw)) {
            return true;
        }
    }
    return false;
}

QString friendlyAppName(const QJsonObject &props)
{
    QString name = props.value(QStringLiteral("application.name")).toString().trimmed();
    if (name.isEmpty()) {
        name = props.value(QStringLiteral("node.description")).toString().trimmed();
    }
    if (name.isEmpty()) {
        name = props.value(QStringLiteral("node.name")).toString().trimmed();
    }
    return name.isEmpty() ? QStringLiteral("App") : name;
}

QString formatElapsed(int totalSeconds)
{
    const int mins = totalSeconds / 60;
    const int secs = totalSeconds % 60;
    return QStringLiteral("%1:%2")
        .arg(mins, 2, 10, QLatin1Char('0'))
        .arg(secs, 2, 10, QLatin1Char('0'));
}

} // namespace

PrivacyMonitor::PrivacyMonitor(QObject *parent)
    : QObject(parent)
{
    m_pollTimer = new QTimer(this);
    m_pollTimer->setInterval(2500);
    connect(m_pollTimer, &QTimer::timeout, this, &PrivacyMonitor::poll);

    m_recTimer = new QTimer(this);
    m_recTimer->setInterval(1000);
    connect(m_recTimer, &QTimer::timeout, this, &PrivacyMonitor::tickRecordingTimer);

    m_pollTimer->start();
    QTimer::singleShot(1200, this, &PrivacyMonitor::poll);
}

void PrivacyMonitor::setEnabled(bool enabled)
{
    if (m_enabled == enabled) {
        return;
    }
    m_enabled = enabled;
    Q_EMIT enabledChanged();
    if (m_enabled) {
        m_pollTimer->start();
        poll();
    } else {
        m_pollTimer->stop();
        clearState();
    }
}

void PrivacyMonitor::clearState()
{
    m_recTimer->stop();
    const bool hadAny = anyActive() || m_recordingSeconds != 0 || !m_summaryText.isEmpty();
    m_micActive = false;
    m_cameraActive = false;
    m_recordingActive = false;
    m_micApp.clear();
    m_cameraApp.clear();
    m_recordingApp.clear();
    m_recordingSeconds = 0;
    m_recordingDuration.clear();
    m_summaryText.clear();
    if (hadAny) {
        Q_EMIT stateChanged();
        Q_EMIT recordingDurationChanged();
    }
}

void PrivacyMonitor::poll()
{
    if (!m_enabled || m_process) {
        return;
    }

    m_process = new QProcess(this);
    connect(m_process, qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
            this, [this](int exitCode, QProcess::ExitStatus) {
                onPollFinished(exitCode);
            });
    connect(m_process, &QProcess::errorOccurred, this, [this]() {
        if (m_process) {
            m_process->deleteLater();
            m_process = nullptr;
        }
    });
    m_process->start(QStringLiteral("pw-dump"), {QStringLiteral("Node")});
}

void PrivacyMonitor::onPollFinished(int exitCode)
{
    if (!m_process) {
        return;
    }
    const QByteArray output = m_process->readAllStandardOutput();
    m_process->deleteLater();
    m_process = nullptr;

    if (exitCode != 0 || output.isEmpty()) {
        return;
    }

    const QJsonDocument doc = QJsonDocument::fromJson(output);
    if (!doc.isArray()) {
        return;
    }

    QStringList micApps;
    QStringList camApps;
    QStringList recApps;

    const QJsonArray arr = doc.array();
    for (const QJsonValue &val : arr) {
        const QJsonObject obj = val.toObject();
        const QJsonObject info = obj.value(QStringLiteral("info")).toObject();
        if (info.value(QStringLiteral("state")).toString() != QLatin1String("running")) {
            continue;
        }

        const QJsonObject props = info.value(QStringLiteral("props")).toObject();
        const QString mediaClass = props.value(QStringLiteral("media.class")).toString();

        if (mediaClass == QLatin1String("Stream/Input/Audio")) {
            if (!isIgnoredAudioMonitor(props)) {
                const QString app = friendlyAppName(props);
                if (!micApps.contains(app)) {
                    micApps.append(app);
                }
            }
        } else if (mediaClass == QLatin1String("Stream/Input/Video")) {
            if (isIgnoredVideoHelper(props)) {
                continue;
            }
            const QString app = friendlyAppName(props);
            if (isScreencastNode(props)) {
                if (!recApps.contains(app)) {
                    recApps.append(app);
                }
            } else {
                if (!camApps.contains(app)) {
                    camApps.append(app);
                }
            }
        }
    }

    const bool nextMic = !micApps.isEmpty();
    const bool nextCam = !camApps.isEmpty();
    const bool nextRec = !recApps.isEmpty();
    const QString nextMicApp = micApps.join(QStringLiteral(", "));
    const QString nextCamApp = camApps.join(QStringLiteral(", "));
    const QString nextRecApp = recApps.join(QStringLiteral(", "));

    if (nextRec && !m_recordingActive) {
        m_recordingSeconds = 0;
        m_recordingDuration = formatElapsed(0);
        m_recTimer->start();
        Q_EMIT recordingDurationChanged();
    } else if (!nextRec && m_recordingActive) {
        m_recTimer->stop();
        m_recordingSeconds = 0;
        m_recordingDuration.clear();
        Q_EMIT recordingDurationChanged();
    }

    const bool changed = (m_micActive != nextMic
                          || m_cameraActive != nextCam
                          || m_recordingActive != nextRec
                          || m_micApp != nextMicApp
                          || m_cameraApp != nextCamApp
                          || m_recordingApp != nextRecApp);

    m_micActive = nextMic;
    m_cameraActive = nextCam;
    m_recordingActive = nextRec;
    m_micApp = nextMicApp;
    m_cameraApp = nextCamApp;
    m_recordingApp = nextRecApp;

    if (changed) {
        updateSummary();
        Q_EMIT stateChanged();
    }
}

void PrivacyMonitor::tickRecordingTimer()
{
    if (!m_recordingActive) {
        m_recTimer->stop();
        return;
    }
    ++m_recordingSeconds;
    m_recordingDuration = formatElapsed(m_recordingSeconds);
    Q_EMIT recordingDurationChanged();
}

void PrivacyMonitor::updateSummary()
{
    QStringList parts;
    if (m_recordingActive) {
        parts.append(tr("Recording: %1").arg(m_recordingApp));
    }
    if (m_cameraActive) {
        parts.append(tr("Camera: %1").arg(m_cameraApp));
    }
    if (m_micActive) {
        parts.append(tr("Mic: %1").arg(m_micApp));
    }
    m_summaryText = parts.join(QStringLiteral(" · "));
}
