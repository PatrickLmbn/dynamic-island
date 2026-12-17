#pragma once

#include <QObject>
#include <QString>

class QDBusVirtualObject;

/**
 * Tracks whether a fullscreen window is currently occupying the display that
 * hosts Dynamic Island, using a lightweight KWin 6 script. Fullscreen windows
 * on other monitors do not hide the island.
 */
class FullscreenController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(QString screenName READ screenName WRITE setScreenName NOTIFY screenNameChanged)

public:
    explicit FullscreenController(QObject *parent = nullptr);
    ~FullscreenController() override;

    bool active() const { return m_active; }
    QString screenName() const { return m_screenName; }

    void setActive(bool active);
    void setScreenName(const QString &name);

Q_SIGNALS:
    void activeChanged();
    void screenNameChanged();

private:
    void installWatcher();
    void unloadWatcher();

    bool m_active = false;
    QString m_screenName;
    QDBusVirtualObject *m_hook = nullptr;
};
