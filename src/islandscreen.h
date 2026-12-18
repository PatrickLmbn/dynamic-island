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
    Q_PROPERTY(QStringList availableScreens READ availableScreens NOTIFY availableScreensChanged)
    Q_PROPERTY(QString preferredScreen READ preferredScreen WRITE setPreferredScreen
               NOTIFY preferredScreenChanged)

public:
    explicit IslandScreen(QObject *parent = nullptr);

    QScreen *primaryScreen() const { return m_primary; }
    bool windowsSuspended() const { return m_windowsSuspended; }
    QRect geometry() const;
    QRect availableGeometry() const;
    QStringList availableScreens() const { return m_availableScreens; }
    QString preferredScreen() const { return m_preferredScreen; }
    void setPreferredScreen(const QString &screenName);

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
    void availableScreensChanged();
    void preferredScreenChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void setPrimary(QScreen *screen);
    void applyToWindows();
    void scheduleScreenChange();
    QString kscreenPrimaryName() const;

    QScreen *m_primary = nullptr;
    bool m_windowsSuspended = false;
    QStringList m_availableScreens;
    QString m_preferredScreen;
    QList<QQuickWindow *> m_windows;
    QHash<QQuickWindow *, QRect> m_masks;
};

/**
 * Exposes global D-Bus control endpoints (/Control on org.kde.DynamicIsland)
 * and registers a native KDE Plasma global shortcut (Meta+I) via KGlobalAccel
 * when available, so users can toggle Dynamic Island or its popovers from the
 * keyboard.
 */
class GlobalShortcutController : public QObject
{
    Q_OBJECT

public:
    explicit GlobalShortcutController(QObject *parent = nullptr);
    ~GlobalShortcutController() override;

Q_SIGNALS:
    void toggleIslandRequested();
    void toggleCalendarRequested();
    void toggleClipboardRequested();
    void toggleShelfRequested();

private:
    QObject *m_dbusHook = nullptr;
};
