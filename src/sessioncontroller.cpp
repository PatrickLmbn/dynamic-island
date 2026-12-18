#include "sessioncontroller.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QProcess>

SessionController::SessionController(QObject *parent)
    : QObject(parent)
{
}

void SessionController::shutdown()
{
    invokeSessionAction(QStringLiteral("promptShutDown"), QStringLiteral("logoutAndShutdown"));
}

void SessionController::restart()
{
    invokeSessionAction(QStringLiteral("promptReboot"), QStringLiteral("logoutAndReboot"));
}

void SessionController::logout()
{
    invokeSessionAction(QStringLiteral("promptLogout"), QStringLiteral("logout"));
}

void SessionController::openDateTimeSettings()
{
    QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_clock")});
}

void SessionController::playTimerChime()
{
    if (!QProcess::startDetached(QStringLiteral("paplay"),
                                 {QStringLiteral("/usr/share/sounds/freedesktop/stereo/complete.oga")})) {
        QProcess::startDetached(QStringLiteral("canberra-gtk-play"),
                                {QStringLiteral("-i"), QStringLiteral("complete")});
    }
}

void SessionController::invokeSessionAction(const QString &promptMethod, const QString &fallbackMethod)
{
    auto bus = QDBusConnection::sessionBus();

    // ksmserver-logout-greeter refuses to open if a stale idle plasma-shutdown
    // process is already holding org.kde.Shutdown while no shutdown is active.
    if (bus.interface()->isServiceRegistered(QStringLiteral("org.kde.Shutdown"))) {
        QDBusInterface ksm(QStringLiteral("org.kde.ksmserver"),
                           QStringLiteral("/KSMServer"),
                           QStringLiteral("org.kde.KSMServerInterface"),
                           bus);
        const QDBusReply<bool> shuttingDown = ksm.call(QStringLiteral("isShuttingDown"));
        if (shuttingDown.isValid() && !shuttingDown.value()) {
            QProcess::execute(QStringLiteral("pkill"), {QStringLiteral("-x"), QStringLiteral("plasma-shutdown")});
        }
    }

    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.kde.LogoutPrompt"),
        QStringLiteral("/LogoutPrompt"),
        QStringLiteral("org.kde.LogoutPrompt"),
        promptMethod);

    QDBusPendingCall call = bus.asyncCall(msg);
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, fallbackMethod](QDBusPendingCallWatcher *) {
        if (watcher->isError()) {
            QDBusMessage fallback = QDBusMessage::createMethodCall(
                QStringLiteral("org.kde.Shutdown"),
                QStringLiteral("/Shutdown"),
                QStringLiteral("org.kde.Shutdown"),
                fallbackMethod);
            QDBusPendingCall fbCall = QDBusConnection::sessionBus().asyncCall(fallback);
            auto *fbWatcher = new QDBusPendingCallWatcher(fbCall, this);
            connect(fbWatcher, &QDBusPendingCallWatcher::finished, this, [fbWatcher, fallbackMethod](QDBusPendingCallWatcher *) {
                if (fbWatcher->isError()) {
                    if (fallbackMethod == QLatin1String("logoutAndShutdown")) {
                        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("poweroff")});
                    } else if (fallbackMethod == QLatin1String("logoutAndReboot")) {
                        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")});
                    } else {
                        const QString sid = qEnvironmentVariable("XDG_SESSION_ID");
                        if (!sid.isEmpty()) {
                            QProcess::startDetached(QStringLiteral("loginctl"), {QStringLiteral("terminate-session"), sid});
                        }
                    }
                }
                fbWatcher->deleteLater();
            });
        }
        watcher->deleteLater();
    });
}
