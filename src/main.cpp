#include <QDebug>
#include <QGuiApplication>
#include <QImage>
#include <QQuickWindow>
#include <QWindow>
#include <QTimer>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlError>
#include <QtQml/qqml.h>

#include "audiocontroller.h"
#include "audiomonitor.h"
#include "bluetoothcontroller.h"
#include "brightnessmonitor.h"
#include "calendarcontroller.h"
#include "clipboardcontroller.h"
#include "fullscreencontroller.h"
#include "islandconfig.h"
#include "islandscreen.h"
#include "jobprogresscontroller.h"
#include "kdeconnectcontroller.h"
#include "mpriscontroller.h"
#include "networkcontroller.h"
#include "notificationcontroller.h"
#include "powercontroller.h"
#include "privacymonitor.h"
#include "sessioncontroller.h"
#include "shelfcontroller.h"
#include "statusnotifiercontroller.h"
#include "systemmonitor.h"
#include "volumemonitor.h"
#include "wallpapercolor.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("dynamic-island"));
    app.setApplicationDisplayName(QStringLiteral("Dynamic Island"));
    app.setDesktopFileName(QStringLiteral("dynamic-island"));
    app.setOrganizationName(QStringLiteral("opencode"));
    app.setQuitOnLastWindowClosed(true);

    qmlRegisterType<AudioController>("org.kde.dynamicisland", 1, 0, "AudioController");
    qmlRegisterType<AudioMonitor>("org.kde.dynamicisland", 1, 0, "AudioMonitor");
    qmlRegisterType<BluetoothController>("org.kde.dynamicisland", 1, 0, "BluetoothController");
    qmlRegisterType<BrightnessMonitor>("org.kde.dynamicisland", 1, 0, "BrightnessMonitor");
    qmlRegisterType<CalendarController>("org.kde.dynamicisland", 1, 0, "CalendarController");
    qmlRegisterType<ClipboardController>("org.kde.dynamicisland", 1, 0, "ClipboardController");
    qmlRegisterType<FullscreenController>("org.kde.dynamicisland", 1, 0, "FullscreenController");
    qmlRegisterType<GlobalShortcutController>("org.kde.dynamicisland", 1, 0, "GlobalShortcutController");
    qmlRegisterType<JobProgressController>("org.kde.dynamicisland", 1, 0, "JobProgressController");
    qmlRegisterType<KdeConnectController>("org.kde.dynamicisland", 1, 0, "KdeConnectController");
    qmlRegisterType<MprisController>("org.kde.dynamicisland", 1, 0, "MprisController");
    qmlRegisterType<NetworkController>("org.kde.dynamicisland", 1, 0, "NetworkController");
    qmlRegisterType<NotificationController>("org.kde.dynamicisland", 1, 0, "NotificationController");
    qmlRegisterType<PowerController>("org.kde.dynamicisland", 1, 0, "PowerController");
    qmlRegisterType<PrivacyMonitor>("org.kde.dynamicisland", 1, 0, "PrivacyMonitor");
    qmlRegisterType<SessionController>("org.kde.dynamicisland", 1, 0, "SessionController");
    qmlRegisterType<ShelfController>("org.kde.dynamicisland", 1, 0, "ShelfController");
    qmlRegisterType<StatusNotifierController>("org.kde.dynamicisland", 1, 0, "StatusNotifierController");
    qmlRegisterType<SystemMonitor>("org.kde.dynamicisland", 1, 0, "SystemMonitor");
    qmlRegisterType<VolumeMonitor>("org.kde.dynamicisland", 1, 0, "VolumeMonitor");
    qmlRegisterType<IslandScreen>("org.kde.dynamicisland", 1, 0, "IslandScreen");
    qmlRegisterType<IslandConfig>("org.kde.dynamicisland", 1, 0, "IslandConfig");
    qmlRegisterType<WallpaperColor>("org.kde.dynamicisland", 1, 0, "WallpaperColor");

    BusyCursor busyCursor(&app);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("busyCursor"), &busyCursor);
    engine.rootContext()->setContextProperty(QStringLiteral("hoverToOpen"),
        !qEnvironmentVariableIsSet("DYNAMIC_ISLAND_NO_HOVER"));

    QObject::connect(&engine, &QQmlApplicationEngine::warnings,
                     [](const QList<QQmlError> &warnings) {
        for (const QQmlError &warning : warnings) {
            qWarning() << "QML warning:" << warning.toString();
        }
    });

    QQmlComponent component(&engine, QUrl(QStringLiteral("qrc:/qml/Island.qml")));
    for (const QQmlError &error : component.errors()) {
        qWarning() << "QML error:" << error.toString();
    }

    QObject *root = component.create();
    if (!root) {
        return 1;
    }

    // Testing aid: DYNAMIC_ISLAND_EXPANDED=1 starts with the island open.
    if (qEnvironmentVariableIsSet("DYNAMIC_ISLAND_EXPANDED")) {
        root->setProperty("expanded", true);
    }

    // Testing aid: DYNAMIC_ISLAND_SCREENSHOT=/path/out.png grabs the island
    // surface itself (it is excluded from desktop screenshots). PAGE selects
    // 0 media / 1 timer / 2 settings / 3 tray, TRAY_TAB picks the tray section.
    const QString screenshotPath = qEnvironmentVariable("DYNAMIC_ISLAND_SCREENSHOT");
    if (!screenshotPath.isEmpty()) {
        const int page = qEnvironmentVariableIntValue("DYNAMIC_ISLAND_PAGE");
        const int settingsTab = qEnvironmentVariableIntValue("DYNAMIC_ISLAND_SETTINGS_TAB");
        const int traySection = qEnvironmentVariableIntValue("DYNAMIC_ISLAND_TRAY_SECTION") - 1;
        const QString screenshotTarget = qEnvironmentVariable("DYNAMIC_ISLAND_SCREENSHOT_TARGET");
        const bool hasTrayDirection =
            qEnvironmentVariableIsSet("DYNAMIC_ISLAND_TRAY_DIRECTION");
        const int trayDirection = qEnvironmentVariableIntValue("DYNAMIC_ISLAND_TRAY_DIRECTION");
        root->setProperty("expanded", true);
        QTimer::singleShot(1400, &app, [root, page, settingsTab, traySection]() {
            root->setProperty("traySection", traySection);
            if (auto *window = qobject_cast<QQuickWindow *>(root)) {
                if (QObject *view = window->findChild<QObject *>(QStringLiteral("expandedView"))) {
                    view->setProperty("settingsTab", settingsTab);
                    view->setProperty("activePage", page);
                }
            }
        });
        QTimer::singleShot(1900, &app, [root, screenshotPath, screenshotTarget,
                                        hasTrayDirection, trayDirection, &app]() {
            if (auto *window = qobject_cast<QQuickWindow *>(root)) {
                QObject *config = window->findChild<QObject *>(QStringLiteral("islandConfig"));
                if (hasTrayDirection && config) {
                    QMetaObject::invokeMethod(config, "previewTrayDirection",
                                              Q_ARG(int, trayDirection));
                }
                QQuickWindow *target = window;
                if (screenshotTarget == QLatin1String("tray")) {
                    const auto windows = QGuiApplication::topLevelWindows();
                    for (QWindow *candidate : windows) {
                        if (candidate->objectName() == QLatin1String("trayWindow")) {
                            if (auto *quickWindow = qobject_cast<QQuickWindow *>(candidate)) {
                                target = quickWindow;
                            }
                            break;
                        }
                    }
                }
                QTimer::singleShot(300, &app, [target, screenshotPath]() {
                    const QImage image = target->grabWindow();
                    if (!image.isNull()) {
                        image.save(screenshotPath);
                    }
                    QCoreApplication::quit();
                });
            } else {
                QCoreApplication::quit();
            }
        });
    }

    return app.exec();
}
