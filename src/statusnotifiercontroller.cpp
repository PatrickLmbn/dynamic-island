#include "statusnotifiercontroller.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <kconfig_version.h>

#include <QBuffer>
#include <QCoreApplication>
#include <QDateTime>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusVariant>
#include <QDir>
#include <QFileInfo>
#include <QImage>
#include <QList>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>
#include <QUrl>
#include <QtEndian>

namespace {
const QString kWatcherService = QStringLiteral("org.kde.StatusNotifierWatcher");
const QString kWatcherPath = QStringLiteral("/StatusNotifierWatcher");
const QString kWatcherInterface = QStringLiteral("org.kde.StatusNotifierWatcher");
const QString kItemInterface = QStringLiteral("org.kde.StatusNotifierItem");
const QString kAyatanaItemInterface = QStringLiteral("org.ayatana.StatusNotifierItem");
const QString kDBusMenuInterface = QStringLiteral("com.canonical.dbusmenu");

const QStringList kBuiltinKeys = {
    QStringLiteral("builtin:audio"),
    QStringLiteral("builtin:bluetooth"),
    QStringLiteral("builtin:network"),
    QStringLiteral("builtin:power"),
};

struct StatusPixmap
{
    int width = 0;
    int height = 0;
    QByteArray data;
};

struct StatusToolTip
{
    QString iconName;
    QList<StatusPixmap> iconPixmap;
    QString title;
    QString description;
};

struct DBusMenuLayoutItem
{
    int id = 0;
    QVariantMap properties;
    QVariantList children;
};

} // namespace

Q_DECLARE_METATYPE(StatusPixmap)
Q_DECLARE_METATYPE(QList<StatusPixmap>)
Q_DECLARE_METATYPE(StatusToolTip)
Q_DECLARE_METATYPE(DBusMenuLayoutItem)

namespace {

const QDBusArgument &operator>>(const QDBusArgument &argument, StatusPixmap &pixmap)
{
    argument.beginStructure();
    argument >> pixmap.width >> pixmap.height >> pixmap.data;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator<<(QDBusArgument &argument, const StatusPixmap &pixmap)
{
    argument.beginStructure();
    argument << pixmap.width << pixmap.height << pixmap.data;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator>>(const QDBusArgument &argument, StatusToolTip &tooltip)
{
    argument.beginStructure();
    argument >> tooltip.iconName >> tooltip.iconPixmap >> tooltip.title >> tooltip.description;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator<<(QDBusArgument &argument, const StatusToolTip &tooltip)
{
    argument.beginStructure();
    argument << tooltip.iconName << tooltip.iconPixmap << tooltip.title << tooltip.description;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator>>(const QDBusArgument &argument, DBusMenuLayoutItem &item)
{
    argument.beginStructure();
    argument >> item.id >> item.properties >> item.children;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator<<(QDBusArgument &argument, const DBusMenuLayoutItem &item)
{
    argument.beginStructure();
    argument << item.id << item.properties << item.children;
    argument.endStructure();
    return argument;
}

QVariant unwrapVariant(const QVariant &value)
{
    if (value.userType() == qMetaTypeId<QDBusVariant>()) {
        return value.value<QDBusVariant>().variant();
    }
    return value;
}

QString normalizeVisibility(const QString &raw)
{
    const QString v = raw.trimmed().toLower();
    if (v == QLatin1String("shown") || v == QLatin1String("hidden")
        || v == QLatin1String("disabled") || v == QLatin1String("auto")) {
        return v;
    }
    return QStringLiteral("auto");
}

QString stripHtml(QString text)
{
    if (text.contains(QLatin1Char('<'))) {
        static const QRegularExpression tagRe(QStringLiteral("<[^>]*>"));
        text.remove(tagRe);
    }
    return text.simplified();
}

QString cleanMenuLabel(const QString &raw)
{
    QString out;
    out.reserve(raw.size());
    for (int i = 0; i < raw.size(); ++i) {
        if (raw.at(i) == QLatin1Char('_')) {
            if (i + 1 < raw.size() && raw.at(i + 1) == QLatin1Char('_')) {
                out.append(QLatin1Char('_'));
                ++i;
            }
            continue;
        }
        out.append(raw.at(i));
    }
    return out;
}

QString prettifyTrayId(QString raw)
{
    // Strip Chromium/Electron internal tray suffixes like "_status_icon_1"
    static const QRegularExpression suffixRe(
        QStringLiteral("([_-]status[_-]?icon(?:[_-]?\\d+)?|[_-]tray[_-]?icon(?:[_-]?\\d+)?)$"),
        QRegularExpression::CaseInsensitiveOption);
    raw.remove(suffixRe);
    raw.replace(QLatin1Char('_'), QLatin1Char(' '));
    return raw.simplified();
}

QString pixmapListToDataUrl(const QList<StatusPixmap> &pixmaps)
{
    const StatusPixmap *best = nullptr;
    for (const StatusPixmap &pixmap : pixmaps) {
        if (pixmap.width <= 0 || pixmap.height <= 0
            || pixmap.data.size() < pixmap.width * pixmap.height * 4) {
            continue;
        }
        if (!best || pixmap.width * pixmap.height > best->width * best->height) {
            best = &pixmap;
        }
    }
    if (!best) {
        return {};
    }

    // SNI IconPixmap is ARGB32 in network byte order (big-endian).
    QImage image(best->width, best->height, QImage::Format_ARGB32);
    const auto *src = reinterpret_cast<const quint32 *>(best->data.constData());
    const int pixelCount = best->width * best->height;
    auto *dst = reinterpret_cast<quint32 *>(image.bits());
    for (int i = 0; i < pixelCount; ++i) {
        dst[i] = qFromBigEndian(src[i]);
    }

    QByteArray png;
    QBuffer buffer(&png);
    buffer.open(QIODevice::WriteOnly);
    image.save(&buffer, "PNG");
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64());
}

QString pixmapPropertyDataUrl(const QString &service, const QString &path,
                              const QString &interface, const QString &propertyName)
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        service, path, QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("Get"));
    message << interface << propertyName;
    const QDBusMessage reply = QDBusConnection::sessionBus().call(message, QDBus::Block, 600);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    const QVariant argument = unwrapVariant(reply.arguments().at(0));
    if (argument.userType() != qMetaTypeId<QDBusArgument>()) {
        return {};
    }
    QDBusArgument dbusArgument = argument.value<QDBusArgument>();
    const QList<StatusPixmap> pixmaps = qdbus_cast<QList<StatusPixmap>>(dbusArgument);
    return pixmapListToDataUrl(pixmaps);
}

QString resolveIconFromThemePath(const QString &themePath, const QString &iconName)
{
    if (themePath.isEmpty() || iconName.isEmpty()) {
        return {};
    }
    if (QFileInfo::exists(iconName)) {
        return QUrl::fromLocalFile(iconName).toString();
    }
    const QStringList exts = {QStringLiteral(".svg"), QStringLiteral(".png"), QStringLiteral(".xpm"), QString()};
    const QDir dir(themePath);
    if (!dir.exists()) {
        return {};
    }
    for (const QString &ext : exts) {
        const QString direct = dir.filePath(iconName + ext);
        if (QFileInfo::exists(direct)) {
            return QUrl::fromLocalFile(direct).toString();
        }
    }
    // Check common hicolor subdirectories inside custom theme paths.
    const QStringList sizes = {
        QStringLiteral("scalable/apps"), QStringLiteral("64x64/apps"),
        QStringLiteral("48x48/apps"), QStringLiteral("32x32/apps"),
        QStringLiteral("24x24/apps"), QStringLiteral("22x22/apps"),
        QStringLiteral("hicolor/scalable/apps"), QStringLiteral("hicolor/48x48/apps"),
        QStringLiteral("hicolor/32x32/apps"), QStringLiteral("hicolor/24x24/apps"),
    };
    for (const QString &sub : sizes) {
        for (const QString &ext : exts) {
            const QString candidate = dir.filePath(sub + QLatin1Char('/') + iconName + ext);
            if (QFileInfo::exists(candidate)) {
                return QUrl::fromLocalFile(candidate).toString();
            }
        }
    }
    return {};
}

QVariantMap itemProperties(const QString &service, const QString &path,
                           const QString &interface)
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        service, path, QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("GetAll"));
    message << interface;
    const QDBusMessage reply = QDBusConnection::sessionBus().call(message, QDBus::Block, 600);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    const QVariant argument = unwrapVariant(reply.arguments().at(0));
    if (argument.userType() != qMetaTypeId<QDBusArgument>()) {
        return {};
    }
    QDBusArgument dbusArgument = argument.value<QDBusArgument>();
    return qdbus_cast<QVariantMap>(dbusArgument);
}

QVariantList parseMenuChildren(const QVariantList &rawChildren, int depth = 0)
{
    QVariantList result;
    if (depth > 4) {
        return result;
    }

    for (const QVariant &childVar : rawChildren) {
        const QVariant unwrapped = unwrapVariant(childVar);
        DBusMenuLayoutItem layoutItem;
        if (unwrapped.userType() == qMetaTypeId<QDBusArgument>()) {
            const QDBusArgument arg = unwrapped.value<QDBusArgument>();
            arg >> layoutItem;
        } else if (unwrapped.canConvert<DBusMenuLayoutItem>()) {
            layoutItem = unwrapped.value<DBusMenuLayoutItem>();
        } else {
            continue;
        }

        const QVariantMap &props = layoutItem.properties;
        const bool visible = props.contains(QStringLiteral("visible"))
                                 ? props.value(QStringLiteral("visible")).toBool()
                                 : true;
        if (!visible) {
            continue;
        }

        const QString type = props.value(QStringLiteral("type")).toString();
        const bool isSeparator = (type == QLatin1String("separator"));
        const QString label = cleanMenuLabel(props.value(QStringLiteral("label")).toString());

        if (!isSeparator && label.isEmpty() && layoutItem.children.isEmpty()) {
            continue;
        }

        const bool enabled = props.contains(QStringLiteral("enabled"))
                                 ? props.value(QStringLiteral("enabled")).toBool()
                                 : true;
        const QString iconName = props.value(QStringLiteral("icon-name")).toString();
        QString iconData;
        if (props.contains(QStringLiteral("icon-data"))) {
            const QByteArray rawBytes = props.value(QStringLiteral("icon-data")).toByteArray();
            if (!rawBytes.isEmpty()) {
                iconData = QStringLiteral("data:image/png;base64,")
                           + QString::fromLatin1(rawBytes.toBase64());
            }
        }

        const QString toggleType = props.value(QStringLiteral("toggle-type")).toString();
        const int toggleState = props.value(QStringLiteral("toggle-state"), -1).toInt();

        QVariantList subItems;
        if (!layoutItem.children.isEmpty()) {
            subItems = parseMenuChildren(layoutItem.children, depth + 1);
        }

        QVariantMap entry;
        entry.insert(QStringLiteral("id"), layoutItem.id);
        entry.insert(QStringLiteral("label"), label);
        entry.insert(QStringLiteral("isSeparator"), isSeparator);
        entry.insert(QStringLiteral("enabled"), enabled);
        entry.insert(QStringLiteral("icon"), iconName);
        entry.insert(QStringLiteral("iconData"), iconData);
        entry.insert(QStringLiteral("toggleType"), toggleType);
        entry.insert(QStringLiteral("toggleState"), toggleState);
        entry.insert(QStringLiteral("hasChildren"), !subItems.isEmpty());
        entry.insert(QStringLiteral("children"), subItems);
        result.append(entry);
    }

    // Trim leading/trailing/consecutive separators for clean visual presentation.
    QVariantList cleaned;
    bool lastWasSeparator = true;
    for (const QVariant &v : result) {
        const QVariantMap map = v.toMap();
        const bool sep = map.value(QStringLiteral("isSeparator")).toBool();
        if (sep && lastWasSeparator) {
            continue;
        }
        cleaned.append(map);
        lastWasSeparator = sep;
    }
    while (!cleaned.isEmpty() && cleaned.last().toMap().value(QStringLiteral("isSeparator")).toBool()) {
        cleaned.removeLast();
    }

    return cleaned;
}

} // namespace

StatusNotifierController::StatusNotifierController(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<StatusPixmap>();
    qDBusRegisterMetaType<QList<StatusPixmap>>();
    qDBusRegisterMetaType<StatusToolTip>();
    qDBusRegisterMetaType<DBusMenuLayoutItem>();

    loadSettings();

    m_refreshTimer = new QTimer(this);
    m_refreshTimer->setSingleShot(true);
    m_refreshTimer->setInterval(250);
    connect(m_refreshTimer, &QTimer::timeout, this, &StatusNotifierController::loadItems);

    m_timer = new QTimer(this);
    m_timer->setInterval(12000);
    connect(m_timer, &QTimer::timeout, this, &StatusNotifierController::loadItems);
    m_timer->start();

    auto bus = QDBusConnection::sessionBus();
    bus.connect(kWatcherService, kWatcherPath, kWatcherInterface,
                QStringLiteral("StatusNotifierItemRegistered"), this, SLOT(scheduleRefresh()));
    bus.connect(kWatcherService, kWatcherPath, kWatcherInterface,
                QStringLiteral("StatusNotifierItemUnregistered"), this, SLOT(scheduleRefresh()));

    // Watch live updates from all StatusNotifierItems (KDE & Ayatana)
    const QStringList itemSignals = {
        QStringLiteral("NewTitle"),
        QStringLiteral("NewIcon"),
        QStringLiteral("NewAttentionIcon"),
        QStringLiteral("NewStatus"),
        QStringLiteral("NewToolTip"),
    };
    for (const QString &sig : itemSignals) {
        bus.connect(QString(), QString(), kItemInterface, sig, this, SLOT(scheduleRefresh()));
        bus.connect(QString(), QString(), kAyatanaItemInterface, sig, this, SLOT(scheduleRefresh()));
    }

    registerHost();
    loadItems();
}

void StatusNotifierController::registerHost()
{
    auto bus = QDBusConnection::sessionBus();
    const QString hostService = QStringLiteral("org.kde.StatusNotifierHost-%1")
                                    .arg(QCoreApplication::applicationPid());
    bus.registerService(hostService);

    QDBusMessage msg = QDBusMessage::createMethodCall(
        kWatcherService, kWatcherPath, kWatcherInterface,
        QStringLiteral("RegisterStatusNotifierHost"));
    msg << hostService;
    bus.asyncCall(msg);
}

void StatusNotifierController::loadSettings()
{
    auto config = KSharedConfig::openConfig(QStringLiteral("dynamicislandrc"));
    config->reparseConfiguration();

    const KConfigGroup trayGroup = config->group(QStringLiteral("SystemTray"));
    m_showAllEntries = trayGroup.readEntry("showAllEntries", false);

    m_entryVisibility.clear();
    const KConfigGroup entriesGroup = config->group(QStringLiteral("SystemTrayEntries"));
    for (const QString &key : entriesGroup.keyList()) {
        m_entryVisibility.insert(key, normalizeVisibility(entriesGroup.readEntry(key, QStringLiteral("auto"))));
    }

    m_builtinVisibilities.clear();
    for (const QString &key : kBuiltinKeys) {
        const QString vis = m_entryVisibility.contains(key)
                                ? m_entryVisibility.value(key)
                                : QStringLiteral("shown");
        m_builtinVisibilities.insert(key, vis);
    }
}

void StatusNotifierController::saveSettings()
{
    auto config = KSharedConfig::openConfig(QStringLiteral("dynamicislandrc"));
    KConfigGroup trayGroup = config->group(QStringLiteral("SystemTray"));
    trayGroup.writeEntry("showAllEntries", m_showAllEntries);

    KConfigGroup entriesGroup = config->group(QStringLiteral("SystemTrayEntries"));
    for (auto it = m_entryVisibility.cbegin(); it != m_entryVisibility.cend(); ++it) {
        entriesGroup.writeEntry(it.key(), it.value());
    }
#if KCONFIG_VERSION >= QT_VERSION_CHECK(6, 33, 0)
    entriesGroup.syncNow();
#else
    entriesGroup.sync();
#endif
}

void StatusNotifierController::setShowAllEntries(bool showAll)
{
    if (m_showAllEntries == showAll) {
        return;
    }
    m_showAllEntries = showAll;
    saveSettings();
    rebuildFilteredLists();
    Q_EMIT settingsChanged();
}

QString StatusNotifierController::entryVisibility(const QString &id) const
{
    if (m_entryVisibility.contains(id)) {
        return m_entryVisibility.value(id);
    }
    if (kBuiltinKeys.contains(id)) {
        return QStringLiteral("shown");
    }
    return QStringLiteral("auto");
}

void StatusNotifierController::setEntryVisibility(const QString &id, const QString &visibility)
{
    if (id.isEmpty()) {
        return;
    }
    const QString norm = normalizeVisibility(visibility);
    if (entryVisibility(id) == norm) {
        return;
    }
    m_entryVisibility.insert(id, norm);
    if (kBuiltinKeys.contains(id)) {
        m_builtinVisibilities.insert(id, norm);
    }
    saveSettings();
    rebuildFilteredLists();
    Q_EMIT settingsChanged();
}

bool StatusNotifierController::isBuiltinVisibleInBar(const QString &key) const
{
    const QString vis = entryVisibility(key);
    if (vis == QLatin1String("disabled")) {
        return false;
    }
    if (m_showAllEntries) {
        return true;
    }
    return vis == QLatin1String("shown") || vis == QLatin1String("auto");
}

bool StatusNotifierController::isBuiltinVisibleInDrawer(const QString &key) const
{
    const QString vis = entryVisibility(key);
    return vis == QLatin1String("hidden");
}

void StatusNotifierController::scheduleRefresh()
{
    if (!m_refreshTimer->isActive()) {
        m_refreshTimer->start();
    }
}

void StatusNotifierController::loadItems()
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        kWatcherService, kWatcherPath,
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    message << kWatcherInterface << QStringLiteral("RegisteredStatusNotifierItems");
    const QDBusMessage reply = QDBusConnection::sessionBus().call(message, QDBus::Block, 600);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return;
    }

    const QVariant argument = unwrapVariant(reply.arguments().at(0));
    if (argument.userType() != qMetaTypeId<QStringList>()) {
        return;
    }
    const QStringList registered = argument.toStringList();

    QVariantList entries;
    for (const QString &entry : registered) {
        const int slash = entry.indexOf(QLatin1Char('/'));
        if (slash <= 0) {
            continue;
        }
        const QString service = entry.left(slash);
        const QString path = entry.mid(slash);

        QString activeInterface = kItemInterface;
        QVariantMap properties = itemProperties(service, path, kItemInterface);
        if (properties.isEmpty()) {
            activeInterface = kAyatanaItemInterface;
            properties = itemProperties(service, path, kAyatanaItemInterface);
        }
        if (properties.isEmpty()) {
            continue;
        }

        const QString id = properties.value(QStringLiteral("Id")).toString().trimmed();
        QString title = properties.value(QStringLiteral("Title")).toString().trimmed();

        // Parse ToolTip (sa(iiay)ss) before falling back to Id for title
        QString tooltipTitle;
        QString tooltipBody;
        const QVariant ttVar = unwrapVariant(properties.value(QStringLiteral("ToolTip")));
        if (ttVar.userType() == qMetaTypeId<QDBusArgument>()) {
            const QDBusArgument arg = ttVar.value<QDBusArgument>();
            if (arg.currentType() == QDBusArgument::StructureType) {
                StatusToolTip tt;
                arg >> tt;
                tooltipTitle = stripHtml(tt.title);
                tooltipBody = stripHtml(tt.description);
            }
        }

        if (title.isEmpty()) {
            title = !tooltipTitle.isEmpty() ? tooltipTitle : prettifyTrayId(id);
        }
        if (title.isEmpty()) {
            continue;
        }
        if (tooltipTitle.isEmpty()) {
            tooltipTitle = title;
        }
        const QString stableId = id.isEmpty() ? title : id;

        QString status = properties.value(QStringLiteral("Status")).toString().trimmed();
        if (status.isEmpty()) {
            status = QStringLiteral("Active");
        }
        const QString category = properties.value(QStringLiteral("Category")).toString().trimmed();
        const bool itemIsMenu = properties.value(QStringLiteral("ItemIsMenu"), false).toBool();

        QString menuPath;
        const QVariant menuVar = properties.value(QStringLiteral("Menu"));
        if (menuVar.userType() == qMetaTypeId<QDBusObjectPath>()) {
            menuPath = menuVar.value<QDBusObjectPath>().path();
        } else {
            menuPath = menuVar.toString().trimmed();
        }
        if (menuPath == QLatin1String("/") || menuPath == QLatin1String("/NO_DBUSMENU")) {
            menuPath.clear();
        }

        const QString iconThemePath = properties.value(QStringLiteral("IconThemePath")).toString().trimmed();
        const bool needsAttention = (status == QLatin1String("NeedsAttention"));

        QString icon = needsAttention
                           ? properties.value(QStringLiteral("AttentionIconName")).toString().trimmed()
                           : QString();
        if (icon.isEmpty()) {
            icon = properties.value(QStringLiteral("IconName")).toString().trimmed();
        }

        QString iconData;
        if (!icon.isEmpty() && !iconThemePath.isEmpty()) {
            iconData = resolveIconFromThemePath(iconThemePath, icon);
        } else if (!icon.isEmpty() && icon.startsWith(QLatin1Char('/')) && QFileInfo::exists(icon)) {
            iconData = QUrl::fromLocalFile(icon).toString();
        }

        if (iconData.isEmpty() && icon.isEmpty()) {
            if (needsAttention) {
                iconData = pixmapPropertyDataUrl(service, path, activeInterface,
                                                 QStringLiteral("AttentionIconPixmap"));
            }
            if (iconData.isEmpty()) {
                iconData = pixmapPropertyDataUrl(service, path, activeInterface,
                                                 QStringLiteral("IconPixmap"));
            }
        }
        if (icon.isEmpty()) {
            icon = QStringLiteral("application-x-executable");
        }

        QVariantMap item;
        item.insert(QStringLiteral("id"), stableId);
        item.insert(QStringLiteral("service"), service);
        item.insert(QStringLiteral("path"), path);
        item.insert(QStringLiteral("interface"), activeInterface);
        item.insert(QStringLiteral("title"), title);
        item.insert(QStringLiteral("status"), status);
        item.insert(QStringLiteral("category"), category);
        item.insert(QStringLiteral("icon"), icon);
        item.insert(QStringLiteral("iconData"), iconData);
        item.insert(QStringLiteral("tooltipTitle"), tooltipTitle);
        item.insert(QStringLiteral("tooltipBody"), tooltipBody);
        item.insert(QStringLiteral("itemIsMenu"), itemIsMenu);
        item.insert(QStringLiteral("menuPath"), menuPath);
        item.insert(QStringLiteral("hasMenu"), !menuPath.isEmpty());
        entries.append(item);
    }

    m_allEntries = entries;
    rebuildFilteredLists();
}

void StatusNotifierController::rebuildFilteredLists()
{
    QVariantList allWithVis;
    QVariantList enabledItems;
    QVariantList visible;
    QVariantList hidden;
    bool hiddenAttention = false;

    for (const QVariant &v : m_allEntries) {
        QVariantMap item = v.toMap();
        const QString id = item.value(QStringLiteral("id")).toString();
        const QString status = item.value(QStringLiteral("status")).toString();
        const QString vis = entryVisibility(id);
        item.insert(QStringLiteral("visibility"), vis);
        allWithVis.append(item);

        if (vis == QLatin1String("disabled")) {
            continue;
        }

        enabledItems.append(item);

        bool inBar = false;
        if (m_showAllEntries || vis == QLatin1String("shown")) {
            inBar = true;
        } else if (vis == QLatin1String("hidden")) {
            inBar = false;
        } else {
            // "auto": show in bar when Active or NeedsAttention, hide when Passive
            inBar = (status != QLatin1String("Passive"));
        }

        if (inBar) {
            visible.append(item);
        } else {
            hidden.append(item);
            if (status == QLatin1String("NeedsAttention")) {
                hiddenAttention = true;
            }
        }
    }

    const bool changed = (allWithVis != m_allEntries
                          || enabledItems != m_items
                          || visible != m_visibleItems
                          || hidden != m_hiddenItems
                          || hiddenAttention != m_hasHiddenAttention);

    m_allEntries = allWithVis;
    m_items = enabledItems;
    m_visibleItems = visible;
    m_hiddenItems = hidden;
    m_hasHiddenAttention = hiddenAttention;

    if (changed) {
        Q_EMIT itemsChanged();
    }
}

QVariantMap StatusNotifierController::findItem(const QString &service, const QString &path) const
{
    for (const QVariant &v : m_allEntries) {
        const QVariantMap item = v.toMap();
        if (item.value(QStringLiteral("service")).toString() == service
            && item.value(QStringLiteral("path")).toString() == path) {
            return item;
        }
    }
    return {};
}

void StatusNotifierController::activate(int index)
{
    if (index < 0 || index >= m_items.size()) {
        return;
    }
    const QVariantMap item = m_items.at(index).toMap();
    activateItem(item.value(QStringLiteral("service")).toString(),
                 item.value(QStringLiteral("path")).toString(), 0, 0);
}

void StatusNotifierController::activateItem(const QString &service, const QString &path,
                                            int x, int y)
{
    if (service.isEmpty() || path.isEmpty()) {
        return;
    }
    const QVariantMap item = findItem(service, path);
    if (item.value(QStringLiteral("itemIsMenu")).toBool()
        && !item.value(QStringLiteral("menuPath")).toString().isEmpty()) {
        openContextMenu(service, path, x, y);
        return;
    }

    const QString iface = item.value(QStringLiteral("interface"), kItemInterface).toString();
    QDBusMessage message = QDBusMessage::createMethodCall(
        service, path, iface, QStringLiteral("Activate"));
    message << x << y;
    QDBusConnection::sessionBus().asyncCall(message);
}

void StatusNotifierController::secondaryActivateItem(const QString &service, const QString &path,
                                                     int x, int y)
{
    if (service.isEmpty() || path.isEmpty()) {
        return;
    }
    const QVariantMap item = findItem(service, path);
    const QString iface = item.value(QStringLiteral("interface"), kItemInterface).toString();
    QDBusMessage message = QDBusMessage::createMethodCall(
        service, path, iface, QStringLiteral("SecondaryActivate"));
    message << x << y;
    QDBusConnection::sessionBus().asyncCall(message);
}

void StatusNotifierController::scrollItem(const QString &service, const QString &path,
                                          int delta, const QString &orientation)
{
    if (service.isEmpty() || path.isEmpty() || delta == 0) {
        return;
    }
    const QVariantMap item = findItem(service, path);
    const QString iface = item.value(QStringLiteral("interface"), kItemInterface).toString();
    QDBusMessage message = QDBusMessage::createMethodCall(
        service, path, iface, QStringLiteral("Scroll"));
    message << delta << orientation;
    QDBusConnection::sessionBus().asyncCall(message);
}

bool StatusNotifierController::fetchDBusMenu(const QString &service, const QString &menuPath,
                                             const QString &title)
{
    if (service.isEmpty() || menuPath.isEmpty()) {
        return false;
    }

    auto bus = QDBusConnection::sessionBus();

    // Notify app that menu is about to be shown so it populates dynamic entries.
    QDBusMessage aboutMsg = QDBusMessage::createMethodCall(
        service, menuPath, kDBusMenuInterface, QStringLiteral("AboutToShow"));
    aboutMsg << int(0);
    bus.call(aboutMsg, QDBus::Block, 500);

    // Fetch menu layout recursively.
    QDBusMessage layoutMsg = QDBusMessage::createMethodCall(
        service, menuPath, kDBusMenuInterface, QStringLiteral("GetLayout"));
    layoutMsg << int(0) << int(-1) << QStringList();
    const QDBusMessage reply = bus.call(layoutMsg, QDBus::Block, 800);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().size() < 2) {
        return false;
    }

    const QVariant layoutVar = unwrapVariant(reply.arguments().at(1));
    DBusMenuLayoutItem rootItem;
    if (layoutVar.userType() == qMetaTypeId<QDBusArgument>()) {
        const QDBusArgument arg = layoutVar.value<QDBusArgument>();
        if (arg.currentType() == QDBusArgument::StructureType) {
            arg >> rootItem;
        } else {
            return false;
        }
    } else {
        return false;
    }

    const QVariantList parsed = parseMenuChildren(rootItem.children);
    if (parsed.isEmpty()) {
        return false;
    }

    m_contextMenuService = service;
    m_contextMenuPath = menuPath;
    m_contextMenuTitle = title;
    m_contextMenuItems = parsed;
    m_contextMenuOpen = true;
    Q_EMIT contextMenuChanged();
    return true;
}

void StatusNotifierController::openContextMenu(const QString &service, const QString &path,
                                               int x, int y)
{
    if (service.isEmpty() || path.isEmpty()) {
        return;
    }
    const QVariantMap item = findItem(service, path);
    const QString menuPath = item.value(QStringLiteral("menuPath")).toString();
    const QString title = item.value(QStringLiteral("title")).toString();

    if (!menuPath.isEmpty() && fetchDBusMenu(service, menuPath, title)) {
        return;
    }

    // Fallback: ask the SNI item to draw its own context menu
    closeContextMenu();
    const QString iface = item.value(QStringLiteral("interface"), kItemInterface).toString();
    QDBusMessage message = QDBusMessage::createMethodCall(
        service, path, iface, QStringLiteral("ContextMenu"));
    message << x << y;
    QDBusConnection::sessionBus().asyncCall(message);
}

void StatusNotifierController::triggerMenuItem(int menuId)
{
    if (m_contextMenuService.isEmpty() || m_contextMenuPath.isEmpty()) {
        closeContextMenu();
        return;
    }

    QDBusMessage msg = QDBusMessage::createMethodCall(
        m_contextMenuService, m_contextMenuPath, kDBusMenuInterface, QStringLiteral("Event"));
    msg << menuId << QStringLiteral("clicked")
        << QVariant::fromValue(QDBusVariant(QString()))
        << static_cast<uint>(QDateTime::currentSecsSinceEpoch());
    QDBusConnection::sessionBus().asyncCall(msg);

    closeContextMenu();
    scheduleRefresh();
}

void StatusNotifierController::closeContextMenu()
{
    if (!m_contextMenuOpen && m_contextMenuItems.isEmpty()) {
        return;
    }
    m_contextMenuOpen = false;
    m_contextMenuTitle.clear();
    m_contextMenuService.clear();
    m_contextMenuPath.clear();
    m_contextMenuItems.clear();
    Q_EMIT contextMenuChanged();
}

void StatusNotifierController::refresh()
{
    loadItems();
}

void StatusNotifierController::openNotificationSettings()
{
    QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_notifications")});
}
