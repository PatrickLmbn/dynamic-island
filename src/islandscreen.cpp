#include "islandscreen.h"

#include <LayerShellQt/Window>

#include <QCursor>
#include <QEvent>
#include <QGuiApplication>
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

void IslandScreen::refresh()
{
    const QList<QScreen *> screens = QGuiApplication::screens();
    const QString primaryName = kscreenPrimaryName();

    QScreen *candidate = nullptr;
    for (QScreen *screen : screens) {
        if (screen->name() == primaryName) {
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
