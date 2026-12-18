#include "calendarcontroller.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QVariantMap>

CalendarController::CalendarController(QObject *parent)
    : QObject(parent)
{
    m_weatherTimer = new QTimer(this);
    m_weatherTimer->setInterval(30 * 60 * 1000); // 30 minutes
    connect(m_weatherTimer, &QTimer::timeout, this, &CalendarController::refreshWeather);
    m_weatherTimer->start();

    QTimer::singleShot(1500, this, &CalendarController::refreshWeather);
    QTimer::singleShot(1600, this, &CalendarController::refreshEvents);
}

void CalendarController::refreshWeather()
{
    if (m_weatherProc) {
        return;
    }
    m_weatherProc = new QProcess(this);
    connect(m_weatherProc, qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
            this, [this](int exitCode, QProcess::ExitStatus) {
                if (!m_weatherProc) {
                    return;
                }
                const QString out = QString::fromUtf8(m_weatherProc->readAllStandardOutput()).simplified();
                m_weatherProc->deleteLater();
                m_weatherProc = nullptr;
                if (exitCode == 0 && !out.isEmpty() && out.size() < 40
                    && !out.contains(QLatin1String("Unknown"), Qt::CaseInsensitive)
                    && !out.contains(QLatin1String("<html>"), Qt::CaseInsensitive)) {
                    if (m_weatherText != out) {
                        m_weatherText = out;
                        Q_EMIT weatherChanged();
                    }
                }
            });
    connect(m_weatherProc, &QProcess::errorOccurred, this, [this]() {
        if (m_weatherProc) {
            m_weatherProc->deleteLater();
            m_weatherProc = nullptr;
        }
    });
    m_weatherProc->start(QStringLiteral("curl"),
                         {QStringLiteral("-s"), QStringLiteral("--max-time"), QStringLiteral("4"),
                          QStringLiteral("https://wttr.in/?format=%c+%t")});
}

void CalendarController::refreshEvents()
{
    m_events.clear();
    const QString dataHome = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QStringList searchDirs = {
        dataHome + QStringLiteral("/korganizer"),
        dataHome + QStringLiteral("/apps/korganizer"),
        dataHome + QStringLiteral("/calendars"),
    };

    for (const QString &dirPath : searchDirs) {
        if (!QDir(dirPath).exists()) {
            continue;
        }
        QDirIterator it(dirPath, {QStringLiteral("*.ics")}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            parseIcsFile(it.next());
        }
    }
    Q_EMIT eventsChanged();
}

void CalendarController::parseIcsFile(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return;
    }

    bool inEvent = false;
    QDate evDate;
    QString evTime;
    QString evSummary;

    static const QRegularExpression dtRe(QStringLiteral("(\\d{4})(\\d{2})(\\d{2})(?:T(\\d{2})(\\d{2}))?"));

    while (!file.atEnd()) {
        const QString line = QString::fromUtf8(file.readLine()).trimmed();
        if (line == QLatin1String("BEGIN:VEVENT")) {
            inEvent = true;
            evDate = QDate();
            evTime.clear();
            evSummary.clear();
        } else if (line == QLatin1String("END:VEVENT")) {
            if (inEvent && evDate.isValid() && !evSummary.isEmpty()) {
                m_events.append({evDate, evTime, evSummary});
            }
            inEvent = false;
        } else if (inEvent) {
            if (line.startsWith(QLatin1String("SUMMARY:"))) {
                evSummary = line.mid(8).trimmed();
                evSummary.replace(QStringLiteral("\\,"), QStringLiteral(","));
                evSummary.replace(QStringLiteral("\\n"), QStringLiteral(" "));
            } else if (line.startsWith(QLatin1String("DTSTART"))) {
                const int colon = line.indexOf(QLatin1Char(':'));
                if (colon > 0) {
                    const QRegularExpressionMatch m = dtRe.match(line.mid(colon + 1));
                    if (m.hasMatch()) {
                        evDate = QDate(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3).toInt());
                        if (!m.captured(4).isEmpty()) {
                            evTime = m.captured(4) + QLatin1Char(':') + m.captured(5);
                        }
                    }
                }
            }
        }
    }
}

QVariantList CalendarController::eventsForDate(int year, int month, int day) const
{
    const QDate target(year, month, day);
    QVariantList out;
    for (const CalendarEvent &ev : m_events) {
        if (ev.date == target) {
            QVariantMap m;
            m.insert(QStringLiteral("time"), ev.time);
            m.insert(QStringLiteral("summary"), ev.summary);
            out.append(m);
            if (out.size() >= 5) {
                break;
            }
        }
    }
    return out;
}

bool CalendarController::hasEventsOnDate(int year, int month, int day) const
{
    const QDate target(year, month, day);
    for (const CalendarEvent &ev : m_events) {
        if (ev.date == target) {
            return true;
        }
    }
    return false;
}
