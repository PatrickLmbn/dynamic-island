#pragma once

#include <QHash>
#include <QObject>
#include <QRect>
#include <QScreen>
#include <QString>

class QQuickWindow;
class QTimer;

/**
 * Provides a short loading/busy cursor pulse across all Dynamic Island
 * LayerShell windows so clicks that trigger external apps or async actions
 * give immediate visual cursor feedback on Wayland.
 */
class BusyCursor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    explicit BusyCursor(QObject *parent = nullptr);
    ~BusyCursor() override;

    bool busy() const { return m_busy; }
    Q_INVOKABLE void pulse(int durationMs = 700);

Q_SIGNALS:
    void busyChanged();

private:
    void clearBusy();

    bool m_busy = false;
    QTimer *m_timer = nullptr;
};

/**
 * Resolves the *primary* display as configured in System Settings
 * (KScreen priority 1) and exposes it to QML.
 *
 * Note: QGuiApplication::primaryScreen() is not reliable for this —
 * on this machine it reports eDP-1 while KScreen's primary output
 * (priority 1) is HDMI-A-1. We therefore ask kscreen-doctor which
 * output has priority 1 and match it against the Qt screens.
 *
 * When a QQuickWindow is attached, its LayerShellQt surface is pinned
 * to the same screen, so the overlay lands on the primary display.
 */
class IslandScreen : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QScreen *primaryScreen READ primaryScreen NOTIFY primaryScreenChanged)
    Q_PROPERTY(bool windowsSuspended READ windowsSuspended NOTIFY windowsSuspendedChanged)
    Q_PROPERTY(QRect geometry READ geometry NOTIFY geometryChanged)
    Q_PROPERTY(QRect availableGeometry READ availableGeometry NOTIFY geometryChanged)

public:
    explicit IslandScreen(QObject *parent = nullptr);

    QScreen *primaryScreen() const { return m_primary; }
    bool windowsSuspended() const { return m_windowsSuspended; }
    QRect geometry() const;
    QRect availableGeometry() const;

    /** Attach a QML window whose layer-shell surface should follow this screen. */
    Q_INVOKABLE void attachWindow(QQuickWindow *window);

    /**
     * Restrict pointer/touch input on @p window to the given rectangle so
     * transparent padding around the morphing notch passes clicks through.
     */
    Q_INVOKABLE void setInputMask(QQuickWindow *window, int x, int y, int width, int height);

public slots:
    void refresh();

Q_SIGNALS:
    void primaryScreenChanged();
    void windowsSuspendedChanged();
    void geometryChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void setPrimary(QScreen *screen);
    void applyToWindows();
    void scheduleScreenChange();
    QString kscreenPrimaryName() const;

    QScreen *m_primary = nullptr;
    bool m_windowsSuspended = false;
    QList<QQuickWindow *> m_windows;
    QHash<QQuickWindow *, QRect> m_masks;
};
