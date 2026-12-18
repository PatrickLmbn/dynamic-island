#pragma once

#include <QObject>
#include <QStringList>

class QProcess;
class QTimer;

/**
 * Tracks Wayland clipboard history in real time using `wl-paste --watch`
 * (falling back to Qt's QClipboard / org.kde.klipper if wl-clipboard is
 * unavailable) and copies selected entries back via `wl-copy`.
 */
class ClipboardController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QStringList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(bool available READ available NOTIFY itemsChanged)

public:
    explicit ClipboardController(QObject *parent = nullptr);
    ~ClipboardController() override;

    QStringList items() const { return m_items; }
    bool available() const { return m_available; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void copyItem(const QString &text);
    Q_INVOKABLE void clearAll();

Q_SIGNALS:
    void itemsChanged();

private slots:
    void onWatchOutput();
    void fetchCurrentClipboard();
    void onQtClipboardChanged();

private:
    void startWatcher();
    void recordEntry(const QString &text);
    void tryLoadKlipper();
    void loadPersistedHistory();
    void savePersistedHistory() const;
    QString historyFilePath() const;

    QStringList m_items;
    bool m_available = true;
    QProcess *m_watchProc = nullptr;
    QProcess *m_readProc = nullptr;
    QTimer *m_debounce = nullptr;
};
