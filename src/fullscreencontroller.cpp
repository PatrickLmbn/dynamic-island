#include "fullscreencontroller.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVirtualObject>
#include <QFile>
#include <QStandardPaths>
#include <QTimer>

namespace {
const QString kService = QStringLiteral("org.kde.DynamicIsland");
const QString kPath = QStringLiteral("/Fullscreen");
const QString kInterface = QStringLiteral("org.kde.DynamicIsland.Fullscreen");
const QString kScriptName = QStringLiteral("dynamic-island-fullscreen");

class FullscreenHook : public QDBusVirtualObject
{
public:
    explicit FullscreenHook(FullscreenController *owner)
        : QDBusVirtualObject(owner)
        , m_owner(owner)
    {
    }

    QString introspect(const QString &) const override
    {
        return QStringLiteral(
            "<interface name=\"org.kde.DynamicIsland.Fullscreen\">\n"
            "  <method name=\"setActive\">\n"
            "    <arg direction=\"in\" type=\"b\" name=\"active\"/>\n"
            "  </method>\n"
            "</interface>\n");
    }

    bool handleMessage(const QDBusMessage &message,
                       const QDBusConnection &connection) override
    {
        if (message.type() != QDBusMessage::MethodCallMessage
            || message.interface() != kInterface
            || message.member() != QLatin1String("setActive")) {
            return false;
        }
        connection.send(message.createReply());
        m_owner->setActive(!message.arguments().isEmpty()
                           && message.arguments().at(0).toBool());
        return true;
    }

private:
    FullscreenController *m_owner = nullptr;
};
} // namespace

FullscreenController::FullscreenController(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.registerService(kService);
    m_hook = new FullscreenHook(this);
    bus.registerVirtualObject(kPath, m_hook, QDBusConnection::SingleNode);

    // Give the compositor a moment to come up before loading the watcher.
    QTimer::singleShot(1000, this, &FullscreenController::installWatcher);
}

FullscreenController::~FullscreenController()
{
    unloadWatcher();

    auto bus = QDBusConnection::sessionBus();
    bus.unregisterObject(kPath);
    bus.unregisterService(kService);
}

void FullscreenController::setActive(bool active)
{
    if (m_active == active) {
        return;
    }
    m_active = active;
    Q_EMIT activeChanged();
}

void FullscreenController::setScreenName(const QString &name)
{
    const QString trimmed = name.trimmed();
    if (m_screenName == trimmed) {
        return;
    }
    m_screenName = trimmed;
    Q_EMIT screenNameChanged();
    installWatcher();
}

void FullscreenController::unloadWatcher()
{
    QDBusInterface scripting(QStringLiteral("org.kde.KWin"),
                             QStringLiteral("/Scripting"),
                             QStringLiteral("org.kde.kwin.Scripting"));
    scripting.call(QStringLiteral("unloadScript"), kScriptName);
}

void FullscreenController::installWatcher()
{
    const QString path = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
        + QStringLiteral("/dynamic-island-fullscreen.js");
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }

    QString escapedScreen = m_screenName;
    escapedScreen.replace(QLatin1Char('\\'), QStringLiteral("\\\\"));
    escapedScreen.replace(QLatin1Char('"'), QStringLiteral("\\\""));

    const QString scriptBody = QStringLiteral(R"JS(
var targetOutput = "%1";

function isOnTargetOutput(w) {
    if (!w) {
        return false;
    }
    if (!targetOutput) {
        return true;
    }
    return !!(w.output && w.output.name === targetOutput);
}

function isOnCurrentDesktop(w) {
    if (!w || w.onAllDesktops) {
        return true;
    }
    var cur = workspace.currentDesktop;
    if (!cur || !w.desktops) {
        return true;
    }
    for (var i = 0; i < w.desktops.length; i++) {
        if (w.desktops[i] === cur) {
            return true;
        }
    }
    return false;
}

function isFullscreenOnTarget(w) {
    return !!(w && w.fullScreen && !w.minimized && isOnTargetOutput(w) && isOnCurrentDesktop(w));
}

function reportFullscreen() {
    var active = false;
    var activeWin = workspace.activeWindow;
    if (isFullscreenOnTarget(activeWin)) {
        active = true;
    } else {
        var list = workspace.windowList();
        for (var i = 0; i < list.length; i++) {
            if (isFullscreenOnTarget(list[i])) {
                active = true;
                break;
            }
        }
    }
    callDBus("org.kde.DynamicIsland", "/Fullscreen", "org.kde.DynamicIsland.Fullscreen",
             "setActive", active);
}

var watched = {};
function watchWindow(w) {
    if (!w) {
        return;
    }
    var id = String(w.internalId || w.windowId || w);
    if (watched[id]) {
        return;
    }
    watched[id] = true;
    if (w.fullScreenChanged) {
        w.fullScreenChanged.connect(reportFullscreen);
    }
    if (w.outputChanged) {
        w.outputChanged.connect(reportFullscreen);
    }
    if (w.minimizedChanged) {
        w.minimizedChanged.connect(reportFullscreen);
    }
    if (w.desktopsChanged) {
        w.desktopsChanged.connect(reportFullscreen);
    }
}

workspace.windowActivated.connect(function() {
    watchWindow(workspace.activeWindow);
    reportFullscreen();
});
workspace.windowAdded.connect(function(w) {
    watchWindow(w);
    reportFullscreen();
});
if (workspace.windowRemoved) {
    workspace.windowRemoved.connect(reportFullscreen);
}
if (workspace.currentDesktopChanged) {
    workspace.currentDesktopChanged.connect(reportFullscreen);
}

var windows = workspace.windowList();
for (var i = 0; i < windows.length; i++) {
    watchWindow(windows[i]);
}
reportFullscreen();
)JS").arg(escapedScreen);

    file.write(scriptBody.toUtf8());
    file.close();

    unloadWatcher();

    QDBusInterface scripting(QStringLiteral("org.kde.KWin"),
                             QStringLiteral("/Scripting"),
                             QStringLiteral("org.kde.kwin.Scripting"));
    const QDBusReply<int> id = scripting.call(QStringLiteral("loadScript"), path, kScriptName);
    if (!id.isValid() || id.value() < 0) {
        return;
    }
    QDBusInterface script(QStringLiteral("org.kde.KWin"),
                          QStringLiteral("/Scripting/Script%1").arg(id.value()),
                          QStringLiteral("org.kde.kwin.Script"));
    script.call(QStringLiteral("run"));
}
