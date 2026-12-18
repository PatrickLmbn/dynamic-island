#include "islandscreen.h"

#include <LayerShellQt/Window>

#include <QCursor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QEvent>
#include <QGuiApplication>
#include <QKeySequence>
#ifdef HAVE_KF6_GLOBALACCEL
#include <KGlobalAccel>
#include <QAction>
#endif
#include <QProcess>
#include <QQuickWindow>
#include <QRegion>
#include <QRegularExpression>
#include <QScreen>
#include <QTimer>

BusyCursor::BusyCursor(QObject *parent)
    : QObject(parent)
    , m_timer(new QTimer(this))
{
    m_timer->setSingleShot(true);
    connect(m_timer, &QTimer::timeout, this, &BusyCursor::clearBusy);
}

BusyCursor::~BusyCursor()
{
    clearBusy();
}

void BusyCursor::pulse(int durationMs)
{
    const int clamped = qBound(250, durationMs, 3000);
    if (!m_busy) {
        m_busy = true;
        QGuiApplication::setOverrideCursor(QCursor(Qt::BusyCursor));
        Q_EMIT busyChanged();
    }
    m_timer->start(clamped);
}

void BusyCursor::clearBusy()
{
    if (!m_busy) {
        return;
    }
    m_busy = false;
    QGuiApplication::restoreOverrideCursor();
    Q_EMIT busyChanged();
}

IslandScreen::IslandScreen(QObject *parent)
    : QObject(parent)
{
    connect(qApp, &QGuiApplication::screenAdded, this, &IslandScreen::scheduleScreenChange);
    connect(qApp, &QGuiApplication::screenRemoved, this, &IslandScreen::scheduleScreenChange);
    connect(qApp, &QGuiApplication::primaryScreenChanged, this,
            &IslandScreen::scheduleScreenChange);

    refresh();

    if (m_primary) {
        connect(m_primary, &QScreen::geometryChanged, this, &IslandScreen::geometryChanged);
        connect(m_primary, &QScreen::availableGeometryChanged, this, &IslandScreen::geometryChanged);
    }
}

void IslandScreen::setPrimary(QScreen *screen)
{
    if (m_primary == screen) {
        return;
    }
    if (m_primary) {
        disconnect(m_primary, &QScreen::geometryChanged, this, nullptr);
        disconnect(m_primary, &QScreen::availableGeometryChanged, this, nullptr);
    }
    m_primary = screen;
    if (m_primary) {
        connect(m_primary, &QScreen::geometryChanged, this, &IslandScreen::geometryChanged);
        connect(m_primary, &QScreen::availableGeometryChanged, this, &IslandScreen::geometryChanged);
    }
    applyToWindows();
    Q_EMIT primaryScreenChanged();
    Q_EMIT geometryChanged();
}

void IslandScreen::attachWindow(QQuickWindow *window)
{
    if (!window || m_windows.contains(window)) {
        return;
    }
    m_windows.append(window);
    if (m_primary) {
        if (LayerShellQt::Window *layer = LayerShellQt::Window::get(window)) {
            layer->setScreen(m_primary);
        }
    }
}

void IslandScreen::setInputMask(QQuickWindow *window, int x, int y, int width, int height)
{
    if (!window) {
        return;
    }
    const QRect rect(x, y, qMax(1, width), qMax(1, height));
    if (!m_masks.contains(window)) {
        window->installEventFilter(this);
        connect(window, &QObject::destroyed, this, [this, window]() {
            m_masks.remove(window);
            m_windows.removeAll(window);
        });
    }
    m_masks.insert(window, rect);
    window->setMask(QRegion(rect));
}

bool IslandScreen::eventFilter(QObject *watched, QEvent *event)
{
    if (event->type() == QEvent::Show || event->type() == QEvent::Expose) {
        if (auto *window = qobject_cast<QQuickWindow *>(watched)) {
            if (m_masks.contains(window)) {
                window->setMask(QRegion(m_masks.value(window)));
            }
        }
    }
    return QObject::eventFilter(watched, event);
}

void IslandScreen::applyToWindows()
{
    if (!m_primary) {
        return;
    }
    for (QQuickWindow *window : std::as_const(m_windows)) {
        if (LayerShellQt::Window *layer = LayerShellQt::Window::get(window)) {
            layer->setScreen(m_primary);
        }
    }
}

QString IslandScreen::kscreenPrimaryName() const
{
    QProcess process;
    process.start(QStringLiteral("kscreen-doctor"), {QStringLiteral("-o")});
    if (!process.waitForFinished(3000) || process.exitStatus() != QProcess::NormalExit) {
        return {};
    }
    const QString output = QString::fromUtf8(process.readAllStandardOutput());
    // Strip ANSI colour codes, then track "Output: <n> <name>" blocks
    // looking for the block whose priority line reads "priority 1".
    QString clean = output;
    clean.remove(QRegularExpression(QStringLiteral("\x1b\\[[0-9;]*m")));

    QString current;
    const QRegularExpression outputRe(QStringLiteral("Output:\\s*\\d+\\s+(\\S+)"));
    const QStringList lines = clean.split(QLatin1Char('\n'));
    for (const QString &line : lines) {
        const QRegularExpressionMatch match = outputRe.match(line);
        if (match.hasMatch()) {
            current = match.captured(1);
        }
        if (line.contains(QStringLiteral("priority 1")) && !current.isEmpty()) {
            return current;
        }
    }
    return {};
}

void IslandScreen::scheduleScreenChange()
{
    // A layer-shell surface only picks its output when it is created, so hide
    // the windows, resolve the new primary once KScreen has settled, then show
    // them again to recreate the surfaces on the right screen.
    m_windowsSuspended = true;
    Q_EMIT windowsSuspendedChanged();
    refresh();
    QTimer::singleShot(300, this, [this]() {
        refresh();
        m_windowsSuspended = false;
        Q_EMIT windowsSuspendedChanged();
    });
    QTimer::singleShot(1500, this, &IslandScreen::refresh);
}

void IslandScreen::setPreferredScreen(const QString &screenName)
{
    const QString trimmed = screenName.trimmed();
    if (m_preferredScreen == trimmed) {
        return;
    }
    m_preferredScreen = trimmed;
    Q_EMIT preferredScreenChanged();
    scheduleScreenChange();
}

void IslandScreen::refresh()
{
    const QList<QScreen *> screens = QGuiApplication::screens();
    QStringList names;
    for (QScreen *screen : screens) {
        if (screen && !screen->name().isEmpty()) {
            names.append(screen->name());
        }
    }
    if (m_availableScreens != names) {
        m_availableScreens = names;
        Q_EMIT availableScreensChanged();
    }

    const QString targetName = (!m_preferredScreen.isEmpty() && m_preferredScreen != QLatin1String("active"))
        ? m_preferredScreen
        : kscreenPrimaryName();

    QScreen *candidate = nullptr;
    for (QScreen *screen : screens) {
        if (screen->name() == targetName) {
            candidate = screen;
            break;
        }
    }
    // kscreen-doctor can still report the unplugged output for a moment.
    // Never keep a screen that is no longer attached.
    if (!candidate) {
        QScreen *qtPrimary = QGuiApplication::primaryScreen();
        candidate = (qtPrimary && screens.contains(qtPrimary))
            ? qtPrimary
            : (screens.isEmpty() ? nullptr : screens.first());
    }
    setPrimary(candidate);
}

QRect IslandScreen::geometry() const
{
    QScreen *screen = m_primary ? m_primary : QGuiApplication::primaryScreen();
    return screen ? screen->geometry() : QRect();
}

QRect IslandScreen::availableGeometry() const
{
    QScreen *screen = m_primary ? m_primary : QGuiApplication::primaryScreen();
    return screen ? screen->availableGeometry() : QRect();
}

namespace {
class GlobalControlDBusHook : public QDBusVirtualObject
{
public:
    explicit GlobalControlDBusHook(GlobalShortcutController *owner)
        : QDBusVirtualObject(owner)
        , m_owner(owner)
    {
    }

    QString introspect(const QString &) const override
    {
        return QStringLiteral(
            "<interface name=\"org.kde.DynamicIsland.Control\">\n"
            "  <method name=\"toggle\"/>\n"
            "  <method name=\"toggleCalendar\"/>\n"
            "  <method name=\"toggleClipboard\"/>\n"
            "  <method name=\"toggleShelf\"/>\n"
            "</interface>\n");
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.type() != QDBusMessage::MethodCallMessage
            || message.interface() != QLatin1String("org.kde.DynamicIsland.Control")) {
            return false;
        }
        const QString m = message.member();
        if (m == QLatin1String("toggle")) {
            Q_EMIT m_owner->toggleIslandRequested();
        } else if (m == QLatin1String("toggleCalendar")) {
            Q_EMIT m_owner->toggleCalendarRequested();
        } else if (m == QLatin1String("toggleClipboard")) {
            Q_EMIT m_owner->toggleClipboardRequested();
        } else if (m == QLatin1String("toggleShelf")) {
            Q_EMIT m_owner->toggleShelfRequested();
        } else {
            return false;
        }
        connection.send(message.createReply());
        return true;
    }

private:
    GlobalShortcutController *m_owner = nullptr;
};
} // namespace

GlobalShortcutController::GlobalShortcutController(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.registerService(QStringLiteral("org.kde.DynamicIsland"));
    auto *hook = new GlobalControlDBusHook(this);
    m_dbusHook = hook;
    bus.registerVirtualObject(QStringLiteral("/Control"), hook, QDBusConnection::SingleNode);

#ifdef HAVE_KF6_GLOBALACCEL
    auto registerAction = [this](const QString &name, const QString &text,
                                 const QKeySequence &shortcut, auto signalFn) {
        auto *action = new QAction(text, this);
        action->setObjectName(name);
        action->setProperty("componentName", QStringLiteral("dynamic-island"));
        action->setProperty("componentDisplayName", QStringLiteral("Dynamic Island"));
        KGlobalAccel::setGlobalShortcut(action, shortcut);
        connect(action, &QAction::triggered, this, signalFn);
    };
    registerAction(QStringLiteral("toggle-island"), tr("Toggle Dynamic Island"),
                   QKeySequence(Qt::META | Qt::Key_I),
                   &GlobalShortcutController::toggleIslandRequested);
    registerAction(QStringLiteral("toggle-calendar"), tr("Toggle Dynamic Island Calendar"),
                   QKeySequence(),
                   &GlobalShortcutController::toggleCalendarRequested);
    registerAction(QStringLiteral("toggle-clipboard"), tr("Toggle Dynamic Island Clipboard"),
                   QKeySequence(),
                   &GlobalShortcutController::toggleClipboardRequested);
    registerAction(QStringLiteral("toggle-shelf"), tr("Toggle Dynamic Island File Shelf"),
                   QKeySequence(),
                   &GlobalShortcutController::toggleShelfRequested);
#endif
}

GlobalShortcutController::~GlobalShortcutController()
{
    QDBusConnection::sessionBus().unregisterObject(QStringLiteral("/Control"));
}
