#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class QTimer;

/**
 * Full KDE Plasma-style StatusNotifierHost + DBusMenu controller.
 *
 * - Registers as a StatusNotifierHost with org.kde.StatusNotifierWatcher
 * - Enumerates StatusNotifierItems (KDE & Ayatana) with live D-Bus signal updates
 * - Resolves IconName, IconThemePath, IconPixmap, AttentionIcon, ToolTip, Status
 * - Implements Activate, SecondaryActivate (middle-click), Scroll, ContextMenu,
 *   and com.canonical.dbusmenu parsing/execution
 * - Persists Plasma-style per-entry visibility ("auto" | "shown" | "hidden" | "disabled")
 *   and "Always show all entries" in ~/.config/dynamicislandrc
 */
class StatusNotifierController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(QVariantList visibleItems READ visibleItems NOTIFY itemsChanged)
    Q_PROPERTY(QVariantList hiddenItems READ hiddenItems NOTIFY itemsChanged)
    Q_PROPERTY(QVariantList allEntries READ allEntries NOTIFY itemsChanged)
    Q_PROPERTY(bool hasHiddenAttention READ hasHiddenAttention NOTIFY itemsChanged)
    Q_PROPERTY(bool showAllEntries READ showAllEntries WRITE setShowAllEntries NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap builtinVisibilities READ builtinVisibilities NOTIFY settingsChanged)

    // Active com.canonical.dbusmenu popup state
    Q_PROPERTY(bool contextMenuOpen READ contextMenuOpen NOTIFY contextMenuChanged)
    Q_PROPERTY(QString contextMenuTitle READ contextMenuTitle NOTIFY contextMenuChanged)
    Q_PROPERTY(QVariantList contextMenuItems READ contextMenuItems NOTIFY contextMenuChanged)
    Q_PROPERTY(QString contextMenuService READ contextMenuService NOTIFY contextMenuChanged)

public:
    explicit StatusNotifierController(QObject *parent = nullptr);

    QVariantList items() const { return m_items; }
    QVariantList visibleItems() const { return m_visibleItems; }
    QVariantList hiddenItems() const { return m_hiddenItems; }
    QVariantList allEntries() const { return m_allEntries; }
    bool hasHiddenAttention() const { return m_hasHiddenAttention; }
    bool showAllEntries() const { return m_showAllEntries; }
    QVariantMap builtinVisibilities() const { return m_builtinVisibilities; }

    bool contextMenuOpen() const { return m_contextMenuOpen; }
    QString contextMenuTitle() const { return m_contextMenuTitle; }
    QVariantList contextMenuItems() const { return m_contextMenuItems; }
    QString contextMenuService() const { return m_contextMenuService; }

    void setShowAllEntries(bool showAll);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void activate(int index);
    Q_INVOKABLE void activateItem(const QString &service, const QString &path,
                                  int x = 0, int y = 0);
    Q_INVOKABLE void secondaryActivateItem(const QString &service, const QString &path,
                                           int x = 0, int y = 0);
    Q_INVOKABLE void scrollItem(const QString &service, const QString &path,
                                int delta, const QString &orientation = QStringLiteral("vertical"));
    Q_INVOKABLE void openContextMenu(const QString &service, const QString &path,
                                     int x = 0, int y = 0);
    Q_INVOKABLE void triggerMenuItem(int menuId);
    Q_INVOKABLE void closeContextMenu();

    Q_INVOKABLE QString entryVisibility(const QString &id) const;
    Q_INVOKABLE void setEntryVisibility(const QString &id, const QString &visibility);
    Q_INVOKABLE bool isBuiltinVisibleInBar(const QString &key) const;
    Q_INVOKABLE bool isBuiltinVisibleInDrawer(const QString &key) const;
    Q_INVOKABLE void openNotificationSettings();

Q_SIGNALS:
    void itemsChanged();
    void settingsChanged();
    void contextMenuChanged();

private slots:
    void scheduleRefresh();

private:
    void registerHost();
    void loadSettings();
    void saveSettings();
    void loadItems();
    void rebuildFilteredLists();
    QVariantMap findItem(const QString &service, const QString &path) const;
    bool fetchDBusMenu(const QString &service, const QString &menuPath, const QString &title);

    QTimer *m_timer = nullptr;
    QTimer *m_refreshTimer = nullptr;

    QVariantList m_allEntries;
    QVariantList m_items;
    QVariantList m_visibleItems;
    QVariantList m_hiddenItems;
    bool m_hasHiddenAttention = false;

    bool m_showAllEntries = false;
    QHash<QString, QString> m_entryVisibility;
    QVariantMap m_builtinVisibilities;

    // Context menu state
    bool m_contextMenuOpen = false;
    QString m_contextMenuTitle;
    QString m_contextMenuService;
    QString m_contextMenuPath;
    QVariantList m_contextMenuItems;
};
