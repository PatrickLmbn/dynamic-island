#pragma once

#include <QDate>
#include <QObject>
#include <QString>
#include <QVariantList>

class QProcess;
class QTimer;

/**
 * Provides lightweight weather text (via wttr.in, degrading cleanly offline)
 * and parses local .ics calendar events (KOrganizer / standard XDG calendars)
 * for display inside CalendarPanel.
 */
class CalendarController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString weatherText READ weatherText NOTIFY weatherChanged)

public:
    explicit CalendarController(QObject *parent = nullptr);

    QString weatherText() const { return m_weatherText; }

    Q_INVOKABLE void refreshWeather();
    Q_INVOKABLE void refreshEvents();
    Q_INVOKABLE QVariantList eventsForDate(int year, int month, int day) const;
    Q_INVOKABLE bool hasEventsOnDate(int year, int month, int day) const;

Q_SIGNALS:
    void weatherChanged();
    void eventsChanged();

private:
    struct CalendarEvent {
        QDate date;
        QString time;
        QString summary;
    };

    void parseIcsFile(const QString &path);

    QString m_weatherText;
    QList<CalendarEvent> m_events;
    QProcess *m_weatherProc = nullptr;
    QTimer *m_weatherTimer = nullptr;
};
