#pragma once

#include <QObject>
#include <QString>

/**
 * Triggers KDE Plasma session actions (shutdown, restart, logout) via
 * org.kde.LogoutPrompt, falling back to org.kde.Shutdown if unavailable.
 */
class SessionController : public QObject
{
    Q_OBJECT

public:
    explicit SessionController(QObject *parent = nullptr);

    Q_INVOKABLE void shutdown();
    Q_INVOKABLE void restart();
    Q_INVOKABLE void logout();
    Q_INVOKABLE void openDateTimeSettings();
    Q_INVOKABLE void playTimerChime();

private:
    void invokeSessionAction(const QString &promptMethod, const QString &fallbackMethod);
};
