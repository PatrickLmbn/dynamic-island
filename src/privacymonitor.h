#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

class QProcess;
class QTimer;

/**
 * Monitors active PipeWire streams via `pw-dump Node` to detect:
 * - Microphone capture (orange dot + app name)
 * - Camera capture (green dot + app name)
 * - Screen recording / screencast (pulsing red dot + app name + elapsed timer)
 *
 * Excludes monitor-sink loopbacks (such as Dynamic Island's own `parec`
 * waveform visualizer) so desktop audio visualization never triggers false
 * microphone alerts.
 */
class PrivacyMonitor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool micActive READ micActive NOTIFY stateChanged)
    Q_PROPERTY(bool cameraActive READ cameraActive NOTIFY stateChanged)
    Q_PROPERTY(bool recordingActive READ recordingActive NOTIFY stateChanged)
    Q_PROPERTY(bool anyActive READ anyActive NOTIFY stateChanged)
    Q_PROPERTY(QString micApp READ micApp NOTIFY stateChanged)
    Q_PROPERTY(QString cameraApp READ cameraApp NOTIFY stateChanged)
    Q_PROPERTY(QString recordingApp READ recordingApp NOTIFY stateChanged)
    Q_PROPERTY(QString recordingDuration READ recordingDuration NOTIFY recordingDurationChanged)
    Q_PROPERTY(QString summaryText READ summaryText NOTIFY stateChanged)

public:
    explicit PrivacyMonitor(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    bool micActive() const { return m_micActive; }
    bool cameraActive() const { return m_cameraActive; }
    bool recordingActive() const { return m_recordingActive; }
    bool anyActive() const { return m_micActive || m_cameraActive || m_recordingActive; }
    QString micApp() const { return m_micApp; }
    QString cameraApp() const { return m_cameraApp; }
    QString recordingApp() const { return m_recordingApp; }
    QString recordingDuration() const { return m_recordingDuration; }
    QString summaryText() const { return m_summaryText; }

    void setEnabled(bool enabled);

Q_SIGNALS:
    void enabledChanged();
    void stateChanged();
    void recordingDurationChanged();

private slots:
    void poll();
    void onPollFinished(int exitCode);
    void tickRecordingTimer();

private:
    void clearState();
    void updateSummary();

    bool m_enabled = true;
    bool m_micActive = false;
    bool m_cameraActive = false;
    bool m_recordingActive = false;
    QString m_micApp;
    QString m_cameraApp;
    QString m_recordingApp;
    int m_recordingSeconds = 0;
    QString m_recordingDuration;
    QString m_summaryText;

    QTimer *m_pollTimer = nullptr;
    QTimer *m_recTimer = nullptr;
    QProcess *m_process = nullptr;
};
