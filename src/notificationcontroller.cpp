#include "notificationcontroller.h"

#include <QBuffer>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCall>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTime>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

namespace {
const QString kService = QStringLiteral("org.freedesktop.Notifications");
const QString kPath = QStringLiteral("/org/freedesktop/Notifications");
const QString kInterface = QStringLiteral("org.freedesktop.Notifications");
const QString kMonitorConnName = QStringLiteral("dynamic-island-notif-monitor");
constexpr int kMaxHistory = 30;

struct NotificationImageData {
    int width = 0;
    int height = 0;
    int rowstride = 0;
    bool hasAlpha = false;
    int bitsPerSample = 8;
    int channels = 4;
    QByteArray data;
};
} // namespace

Q_DECLARE_METATYPE(NotificationImageData)

const QDBusArgument &operator>>(const QDBusArgument &arg, NotificationImageData &img)
{
    arg.beginStructure();
    arg >> img.width >> img.height >> img.rowstride >> img.hasAlpha
        >> img.bitsPerSample >> img.channels >> img.data;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator<<(QDBusArgument &arg, const NotificationImageData &img)
{
    arg.beginStructure();
    arg << img.width << img.height << img.rowstride << img.hasAlpha
        << img.bitsPerSample << img.channels << img.data;
    arg.endStructure();
    return arg;
}

namespace {

QVariant unwrapVariant(const QVariant &value)
{
    if (value.userType() == qMetaTypeId<QDBusVariant>()) {
        return value.value<QDBusVariant>().variant();
    }
    return value;
}

QString imageDataToUrl(const QVariant &rawHint)
{
    const QVariant unwrapped = unwrapVariant(rawHint);
    if (unwrapped.userType() != qMetaTypeId<QDBusArgument>()) {
        return {};
    }
    const QDBusArgument arg = unwrapped.value<QDBusArgument>();
    const NotificationImageData img = qdbus_cast<NotificationImageData>(arg);
    if (img.width <= 0 || img.height <= 0 || img.bitsPerSample != 8
        || (img.channels != 3 && img.channels != 4) || img.rowstride <= 0) {
        return {};
    }
    const qsizetype minSize = qsizetype(img.height - 1) * img.rowstride
                            + qsizetype(img.width) * img.channels;
    if (img.data.size() < minSize) {
        return {};
    }

    const QImage::Format fmt = (img.channels == 4)
        ? (img.hasAlpha ? QImage::Format_RGBA8888 : QImage::Format_RGBX8888)
        : QImage::Format_RGB888;
    QImage qimg(reinterpret_cast<const uchar *>(img.data.constData()),
                img.width, img.height, img.rowstride, fmt);
    QImage scaled = qimg.scaled(48, 48, Qt::KeepAspectRatio, Qt::SmoothTransformation);

    QByteArray png;
    QBuffer buffer(&png);
    buffer.open(QIODevice::WriteOnly);
    scaled.save(&buffer, "PNG");
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64());
}

QString sanitizeBody(QString text)
{
    if (text.isEmpty()) {
        return {};
    }
    text.replace(QRegularExpression(QStringLiteral("<br\\s*/?>"),
                                    QRegularExpression::CaseInsensitiveOption),
                 QStringLiteral("\n"));
    text.replace(QRegularExpression(QStringLiteral("</p\\s*>"),
                                    QRegularExpression::CaseInsensitiveOption),
                 QStringLiteral("\n"));
    text.remove(QRegularExpression(QStringLiteral("<[^>]+>")));
    text.replace(QLatin1String("&amp;"), QLatin1String("&"));
    text.replace(QLatin1String("&lt;"), QLatin1String("<"));
    text.replace(QLatin1String("&gt;"), QLatin1String(">"));
    text.replace(QLatin1String("&quot;"), QLatin1String("\""));
    text.replace(QLatin1String("&#39;"), QLatin1String("'"));
    text.replace(QLatin1String("&nbsp;"), QLatin1String(" "));
    return text.trimmed();
}

QString readIconFromDesktopFile(const QString &filePath)
{
    QFile f(filePath);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return {};
    }
    bool inMain = false;
    while (!f.atEnd()) {
        const QString line = QString::fromUtf8(f.readLine()).trimmed();
        if (line.startsWith(QLatin1Char('['))) {
            inMain = (line == QLatin1String("[Desktop Entry]"));
            continue;
        }
        if (inMain && line.startsWith(QLatin1String("Icon="))) {
            return line.mid(5).trimmed();
        }
    }
    return {};
}

QString resolvePixmapFile(const QString &name)
{
    if (name.isEmpty()) {
        return {};
    }
    if (name.startsWith(QLatin1Char('/')) && QFileInfo::exists(name)) {
        return QUrl::fromLocalFile(name).toString();
    }
    const QStringList dirs = {
        QStringLiteral("/usr/share/pixmaps"),
        QStringLiteral("/usr/share/icons/hicolor/scalable/apps"),
        QStringLiteral("/usr/share/icons/hicolor/128x128/apps"),
        QStringLiteral("/usr/share/icons/hicolor/64x64/apps"),
        QStringLiteral("/usr/share/icons/hicolor/48x48/apps"),
        QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
            + QStringLiteral("/icons/hicolor/scalable/apps"),
        QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
            + QStringLiteral("/icons/hicolor/48x48/apps"),
    };
    const QStringList exts = {QStringLiteral(".png"), QStringLiteral(".svg"), QStringLiteral(".xpm"), QString()};
    for (const QString &d : dirs) {
        for (const QString &ext : exts) {
            const QString candidate = d + QLatin1Char('/') + name + ext;
            if (QFileInfo::exists(candidate)) {
                return QUrl::fromLocalFile(candidate).toString();
            }
        }
    }
    return {};
}

QString resolveDesktopIcon(const QString &desktopEntry, const QString &appName)
{
    static QHash<QString, QString> iconCache;
    const QString cacheKey = desktopEntry.toLower() + QLatin1Char('|') + appName.toLower();
    if (iconCache.contains(cacheKey)) {
        return iconCache.value(cacheKey);
    }

    const QStringList appDirs = {
        QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation),
        QStringLiteral("/usr/share/applications"),
        QStringLiteral("/usr/local/share/applications"),
        QStringLiteral("/var/lib/flatpak/exports/share/applications"),
        QDir::homePath() + QStringLiteral("/.local/share/flatpak/exports/share/applications"),
    };

    QStringList candidates;
    if (!desktopEntry.isEmpty()) {
        QString de = desktopEntry;
        if (!de.endsWith(QLatin1String(".desktop"))) {
            de += QStringLiteral(".desktop");
        }
        candidates.append(de);
        candidates.append(de.toLower());
    }
    if (!appName.isEmpty()) {
        QString slug = appName.toLower();
        slug.replace(QLatin1Char(' '), QLatin1Char('-'));
        candidates.append(slug + QStringLiteral(".desktop"));
        QString compact = appName.toLower();
        compact.remove(QLatin1Char(' '));
        candidates.append(compact + QStringLiteral(".desktop"));
    }

    for (const QString &dirPath : appDirs) {
        for (const QString &fileName : candidates) {
            const QString full = dirPath + QLatin1Char('/') + fileName;
            if (QFileInfo::exists(full)) {
                const QString icon = readIconFromDesktopFile(full);
                if (!icon.isEmpty()) {
                    iconCache.insert(cacheKey, icon);
                    return icon;
                }
            }
        }
    }
    iconCache.insert(cacheKey, QString());
    return {};
}

} // namespace

class NotificationBusHook : public QDBusVirtualObject
{
public:
    NotificationBusHook(NotificationController *owner, bool isMonitor)
        : QDBusVirtualObject(owner)
        , m_owner(owner)
        , m_isMonitor(isMonitor)
    {
    }

    QString introspect(const QString &) const override
    {
        if (m_isMonitor) {
            return {};
        }
        return QStringLiteral(
            "<interface name=\"org.freedesktop.Notifications\">\n"
            "  <method name=\"GetCapabilities\">\n"
            "    <arg direction=\"out\" type=\"as\" name=\"capabilities\"/>\n"
            "  </method>\n"
            "  <method name=\"Notify\">\n"
            "    <arg direction=\"in\" type=\"s\" name=\"app_name\"/>\n"
            "    <arg direction=\"in\" type=\"u\" name=\"replaces_id\"/>\n"
            "    <arg direction=\"in\" type=\"s\" name=\"app_icon\"/>\n"
            "    <arg direction=\"in\" type=\"s\" name=\"summary\"/>\n"
            "    <arg direction=\"in\" type=\"s\" name=\"body\"/>\n"
            "    <arg direction=\"in\" type=\"as\" name=\"actions\"/>\n"
            "    <arg direction=\"in\" type=\"a{sv}\" name=\"hints\"/>\n"
            "    <arg direction=\"in\" type=\"i\" name=\"expire_timeout\"/>\n"
            "    <arg direction=\"out\" type=\"u\" name=\"id\"/>\n"
            "  </method>\n"
            "  <method name=\"CloseNotification\">\n"
            "    <arg direction=\"in\" type=\"u\" name=\"id\"/>\n"
            "  </method>\n"
            "  <method name=\"GetServerInformation\">\n"
            "    <arg direction=\"out\" type=\"s\" name=\"name\"/>\n"
            "    <arg direction=\"out\" type=\"s\" name=\"vendor\"/>\n"
            "    <arg direction=\"out\" type=\"s\" name=\"version\"/>\n"
            "    <arg direction=\"out\" type=\"s\" name=\"spec_version\"/>\n"
            "  </method>\n"
            "  <signal name=\"NotificationClosed\">\n"
            "    <arg type=\"u\" name=\"id\"/>\n"
            "    <arg type=\"u\" name=\"reason\"/>\n"
            "  </signal>\n"
            "  <signal name=\"ActionInvoked\">\n"
            "    <arg type=\"u\" name=\"id\"/>\n"
            "    <arg type=\"s\" name=\"action_key\"/>\n"
            "  </signal>\n"
            "</interface>\n");
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.type() != QDBusMessage::MethodCallMessage
            || message.interface() != kInterface) {
            return m_isMonitor;
        }

        const QString member = message.member();
        if (member == QLatin1String("Notify") && message.arguments().size() >= 8) {
            const QList<QVariant> &args = message.arguments();
            const QString appName = args.at(0).toString();
            const uint replacesId = args.at(1).toUInt();
            const QString appIcon = args.at(2).toString();
            const QString summary = args.at(3).toString();
            const QString body = args.at(4).toString();
            const QStringList actions = args.at(5).toStringList();
            QVariantMap hints;
            const QVariant rawHints = unwrapVariant(args.at(6));
            if (rawHints.userType() == qMetaTypeId<QDBusArgument>()) {
                hints = qdbus_cast<QVariantMap>(rawHints.value<QDBusArgument>());
            } else {
                hints = rawHints.toMap();
            }
            const int expireTimeout = args.at(7).toInt();

            const uint assignedId = m_owner->handleIncomingNotify(
                appName, replacesId, appIcon, summary, body,
                actions, hints, expireTimeout, m_isMonitor);

            if (!m_isMonitor) {
                QDBusMessage reply = message.createReply(assignedId);
                connection.send(reply);
            }
            return true;
        }

        if (member == QLatin1String("CloseNotification") && !message.arguments().isEmpty()) {
            const uint id = message.arguments().at(0).toUInt();
            m_owner->handleCloseNotification(id);
            if (!m_isMonitor) {
                connection.send(message.createReply());
            }
            return true;
        }

        if (!m_isMonitor) {
            if (member == QLatin1String("GetCapabilities")) {
                const QStringList caps = {
                    QStringLiteral("body"),
                    QStringLiteral("body-markup"),
                    QStringLiteral("actions"),
                    QStringLiteral("icon-static"),
                    QStringLiteral("persistence")
                };
                connection.send(message.createReply(QVariant::fromValue(caps)));
                return true;
            }
            if (member == QLatin1String("GetServerInformation")) {
                QDBusMessage reply = message.createReply();
                reply << QStringLiteral("Dynamic Island")
                      << QStringLiteral("opencode")
                      << QStringLiteral("1.0")
                      << QStringLiteral("1.2");
                connection.send(reply);
                return true;
            }
        }

        return m_isMonitor;
    }

private:
    NotificationController *m_owner = nullptr;
    bool m_isMonitor = false;
};

NotificationController::NotificationController(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<NotificationImageData>();

    updateAvailable();
    setupMonitor();

    auto *watcher = new QDBusServiceWatcher(
        kService, QDBusConnection::sessionBus(),
        QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &, const QString &) {
                updateAvailable();
            });

    QDBusConnection::sessionBus().connect(
        QString(), kPath, kInterface,
        QStringLiteral("NotificationClosed"),
        this, SLOT(onExternalClosed(uint,uint)));

    // Plasma's notification daemon may claim the name slightly after login.
    // Only become the fallback server once it has had time to start.
    QTimer::singleShot(5000, this, [this]() {
        m_fallbackAllowed = true;
        updateAvailable();
    });
}

NotificationController::~NotificationController()
{
    if (m_cookie != 0) {
        QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kInterface,
                                                              QStringLiteral("UnInhibit"));
        message << m_cookie;
        QDBusConnection::sessionBus().call(message, QDBus::NoBlock);
    }
    if (m_popupCookie != 0) {
        QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kInterface,
                                                              QStringLiteral("UnInhibit"));
        message << m_popupCookie;
        QDBusConnection::sessionBus().call(message, QDBus::NoBlock);
    }
    if (m_servingDirect) {
        QDBusConnection::sessionBus().unregisterObject(kPath);
        QDBusConnection::sessionBus().unregisterService(kService);
    }
    QDBusConnection::disconnectFromBus(kMonitorConnName);
}

void NotificationController::setupMonitor()
{
    QDBusConnection mon = QDBusConnection::connectToBus(QDBusConnection::SessionBus, kMonitorConnName);
    if (!mon.isConnected()) {
        return;
    }
    m_monitorHook = std::make_unique<NotificationBusHook>(this, true);
    mon.registerVirtualObject(kPath, m_monitorHook.get(), QDBusConnection::SingleNode);

    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"),
        QStringLiteral("org.freedesktop.DBus.Monitoring"),
        QStringLiteral("BecomeMonitor"));
    const QStringList rules = {
        QStringLiteral("type='method_call',interface='org.freedesktop.Notifications',member='Notify'"),
        QStringLiteral("type='method_call',interface='org.freedesktop.Notifications',member='CloseNotification'")
    };
    call << rules << uint(0);
    mon.asyncCall(call);
}

void NotificationController::tryRegisterFallbackServer()
{
    if (m_servingDirect) {
        return;
    }
    auto bus = QDBusConnection::sessionBus();
    if (!bus.registerService(kService)) {
        return;
    }
    if (!m_serverHook) {
        m_serverHook = std::make_unique<NotificationBusHook>(this, false);
    }
    if (!bus.registerVirtualObject(kPath, m_serverHook.get(), QDBusConnection::SingleNode)) {
        bus.unregisterService(kService);
        return;
    }
    m_servingDirect = true;
}

void NotificationController::updateAvailable()
{
    auto *iface = QDBusConnection::sessionBus().interface();
    bool registered = iface && iface->isServiceRegistered(kService);

    if (!registered && !m_servingDirect && m_fallbackAllowed) {
        tryRegisterFallbackServer();
        registered = m_servingDirect;
    } else if (m_servingDirect && iface) {
        const QString owner = iface->serviceOwner(kService).value();
        if (!owner.isEmpty() && owner != QDBusConnection::sessionBus().baseService()) {
            QDBusConnection::sessionBus().unregisterObject(kPath);
            QDBusConnection::sessionBus().unregisterService(kService);
            m_servingDirect = false;
            m_cookie = 0;
            m_popupCookie = 0;
        }
    }

    if (registered != m_available) {
        m_available = registered;
        if (!m_available) {
            m_popupCookie = 0;
        }
        Q_EMIT availableChanged();
    }
    applyPopupInhibition();
}

void NotificationController::setDnd(bool enabled)
{
    if (m_dnd == enabled) {
        return;
    }

    if (m_servingDirect) {
        m_dnd = enabled;
        Q_EMIT dndChanged();
        return;
    }

    if (!m_available) {
        return;
    }

    if (enabled) {
        QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kInterface,
                                                              QStringLiteral("Inhibit"));
        message << QStringLiteral("Dynamic Island")
                << QStringLiteral("Do Not Disturb")
                << QVariantMap();
        const QDBusMessage reply = QDBusConnection::sessionBus().call(message);
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
            return;
        }
        m_cookie = reply.arguments().at(0).toUInt();
        if (m_cookie == 0) {
            return;
        }
        m_dnd = true;
        Q_EMIT dndChanged();
    } else {
        if (m_cookie != 0) {
            QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kInterface,
                                                                  QStringLiteral("UnInhibit"));
            message << m_cookie;
            QDBusConnection::sessionBus().asyncCall(message);
            m_cookie = 0;
        }
        m_dnd = false;
        Q_EMIT dndChanged();
    }
}

void NotificationController::setPopupsDisabled(bool disabled)
{
    if (m_popupsDisabled == disabled) {
        return;
    }
    m_popupsDisabled = disabled;
    applyPopupInhibition();
    Q_EMIT popupsDisabledChanged();
}

// Hold a second inhibition next to DND so Plasma stops drawing its own popup
// banners while the island keeps showing every notification.
void NotificationController::applyPopupInhibition()
{
    if (!m_available || m_servingDirect) {
        return;
    }

    if (m_popupsDisabled) {
        if (m_popupCookie != 0) {
            return;
        }
        QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kInterface,
                                                              QStringLiteral("Inhibit"));
        message << QStringLiteral("Dynamic Island")
                << QStringLiteral("Notification popups disabled")
                << QVariantMap();
        const QDBusMessage reply = QDBusConnection::sessionBus().call(message);
        if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
            m_popupCookie = reply.arguments().at(0).toUInt();
        }
    } else if (m_popupCookie != 0) {
        QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kInterface,
                                                              QStringLiteral("UnInhibit"));
        message << m_popupCookie;
        QDBusConnection::sessionBus().asyncCall(message);
        m_popupCookie = 0;
    }
}

uint NotificationController::handleIncomingNotify(const QString &appName,
                                                  uint replacesId,
                                                  const QString &appIcon,
                                                  const QString &summary,
                                                  const QString &body,
                                                  const QStringList &actions,
                                                  const QVariantMap &hints,
                                                  int expireTimeout,
                                                  bool fromMonitor)
{
    Q_UNUSED(expireTimeout);
    if (fromMonitor && m_servingDirect) {
        return 0;
    }

    const uint extId = m_servingDirect
        ? (replacesId > 0 ? replacesId : m_nextExternalId++)
        : replacesId;

    const QString desktopEntry = unwrapVariant(hints.value(QStringLiteral("desktop-entry"))).toString().trimmed();
    QString cleanApp = appName.trimmed();
    if (cleanApp.isEmpty()) {
        cleanApp = desktopEntry.isEmpty() ? QStringLiteral("Notification") : desktopEntry;
    }
    QString cleanSummary = summary.trimmed();
    const QString cleanBody = sanitizeBody(body);
    if (cleanSummary.isEmpty()) {
        cleanSummary = cleanApp;
    }

    QString iconName = appIcon.trimmed();
    QString iconData;
    if (iconName.startsWith(QLatin1String("file://"))) {
        const QString local = QUrl(iconName).toLocalFile();
        if (QFileInfo::exists(local)) {
            iconData = iconName;
        }
        iconName.clear();
    } else if (iconName.startsWith(QLatin1Char('/')) && QFileInfo::exists(iconName)) {
        iconData = QUrl::fromLocalFile(iconName).toString();
        iconName.clear();
    }

    if (iconData.isEmpty()) {
        const QVariant rawImg = hints.contains(QStringLiteral("image-data"))
            ? hints.value(QStringLiteral("image-data"))
            : (hints.contains(QStringLiteral("image_data"))
                   ? hints.value(QStringLiteral("image_data"))
                   : hints.value(QStringLiteral("icon_data")));
        if (rawImg.isValid()) {
            iconData = imageDataToUrl(rawImg);
        }
    }
    if (iconData.isEmpty()) {
        const QString imgPath = unwrapVariant(
            hints.contains(QStringLiteral("image-path"))
                ? hints.value(QStringLiteral("image-path"))
                : hints.value(QStringLiteral("image_path"))).toString().trimmed();
        if (imgPath.startsWith(QLatin1String("file://"))) {
            const QString local = QUrl(imgPath).toLocalFile();
            if (QFileInfo::exists(local)) {
                iconData = imgPath;
            }
        } else if (imgPath.startsWith(QLatin1Char('/')) && QFileInfo::exists(imgPath)) {
            iconData = QUrl::fromLocalFile(imgPath).toString();
        } else if (!imgPath.isEmpty() && iconName.isEmpty()) {
            iconName = imgPath;
        }
    }
    if (iconData.isEmpty() && iconName.isEmpty()) {
        const QString resolved = resolveDesktopIcon(desktopEntry, cleanApp);
        if (!resolved.isEmpty()) {
            if (resolved.startsWith(QLatin1Char('/')) && QFileInfo::exists(resolved)) {
                iconData = QUrl::fromLocalFile(resolved).toString();
            } else {
                iconName = resolved;
            }
        }
    }
    if (iconData.isEmpty() && !iconName.isEmpty()) {
        const QString pix = resolvePixmapFile(iconName);
        if (!pix.isEmpty()) {
            iconData = pix;
        }
    }
    if (iconName.isEmpty()) {
        iconName = desktopEntry.isEmpty()
            ? QStringLiteral("notification-active-symbolic")
            : desktopEntry;
    }

    const int urgency = qBound(0, unwrapVariant(hints.value(QStringLiteral("urgency"))).toInt(), 2);

    QVariantList parsedActions;
    for (int i = 0; i + 1 < actions.size(); i += 2) {
        const QString key = actions.at(i);
        const QString label = actions.at(i + 1).trimmed();
        if (key.isEmpty() || label.isEmpty()) {
            continue;
        }
        QVariantMap act;
        act.insert(QStringLiteral("key"), key);
        act.insert(QStringLiteral("label"), label);
        parsedActions.append(act);
    }

    NotificationEntry entry;
    entry.id = m_nextId++;
    entry.externalId = extId;
    entry.appName = cleanApp;
    entry.appIcon = iconName;
    entry.iconData = iconData;
    entry.desktopEntry = desktopEntry;
    entry.summary = cleanSummary;
    entry.body = cleanBody;
    entry.urgency = urgency;
    entry.timestamp = QTime::currentTime().toString(QStringLiteral("h:mm AP"));
    entry.unread = !m_dnd;
    entry.actions = parsedActions;

    if (replacesId > 0) {
        for (int i = 0; i < m_entries.size(); ++i) {
            if (m_entries.at(i).externalId == replacesId) {
                entry.id = m_entries.at(i).id;
                m_entries.removeAt(i);
                break;
            }
        }
    }

    m_entries.prepend(entry);
    while (m_entries.size() > kMaxHistory) {
        m_entries.removeLast();
    }

    recomputeUnread();
    Q_EMIT itemsChanged();
    if (!m_dnd) {
        ++m_pulseToken;
        Q_EMIT notificationArrived();
    }
    return extId;
}

void NotificationController::handleCloseNotification(uint externalId)
{
    if (externalId == 0) {
        return;
    }
    bool removed = false;
    for (int i = 0; i < m_entries.size(); ++i) {
        if (m_entries.at(i).externalId == externalId) {
            m_entries.removeAt(i);
            removed = true;
            break;
        }
    }
    if (removed) {
        recomputeUnread();
        Q_EMIT itemsChanged();
    }
    if (m_servingDirect) {
        emitServerSignal(QStringLiteral("NotificationClosed"), {externalId, uint(3)});
    }
}

void NotificationController::onExternalClosed(uint externalId, uint)
{
    if (m_servingDirect || externalId == 0) {
        return;
    }
    for (int i = 0; i < m_entries.size(); ++i) {
        if (m_entries.at(i).externalId == externalId) {
            m_entries.removeAt(i);
            recomputeUnread();
            Q_EMIT itemsChanged();
            break;
        }
    }
}

void NotificationController::emitServerSignal(const QString &member, const QList<QVariant> &args)
{
    if (!m_servingDirect) {
        return;
    }
    QDBusMessage sig = QDBusMessage::createSignal(kPath, kInterface, member);
    sig.setArguments(args);
    QDBusConnection::sessionBus().send(sig);
}

void NotificationController::recomputeUnread()
{
    int count = 0;
    for (const NotificationEntry &e : std::as_const(m_entries)) {
        if (e.unread) {
            ++count;
        }
    }
    m_unreadCount = count;
}

QVariantList NotificationController::items() const
{
    QVariantList out;
    out.reserve(m_entries.size());
    for (const NotificationEntry &e : m_entries) {
        QVariantMap map;
        map.insert(QStringLiteral("id"), e.id);
        map.insert(QStringLiteral("externalId"), e.externalId);
        map.insert(QStringLiteral("appName"), e.appName);
        map.insert(QStringLiteral("appIcon"), e.appIcon);
        map.insert(QStringLiteral("iconData"), e.iconData);
        map.insert(QStringLiteral("desktopEntry"), e.desktopEntry);
        map.insert(QStringLiteral("summary"), e.summary);
        map.insert(QStringLiteral("body"), e.body);
        map.insert(QStringLiteral("urgency"), e.urgency);
        map.insert(QStringLiteral("timestamp"), e.timestamp);
        map.insert(QStringLiteral("unread"), e.unread);
        map.insert(QStringLiteral("actions"), e.actions);
        out.append(map);
    }
    return out;
}

void NotificationController::markAllRead()
{
    bool changed = false;
    for (NotificationEntry &e : m_entries) {
        if (e.unread) {
            e.unread = false;
            changed = true;
        }
    }
    if (changed) {
        recomputeUnread();
        Q_EMIT itemsChanged();
    }
}

void NotificationController::dismiss(uint id)
{
    for (int i = 0; i < m_entries.size(); ++i) {
        if (m_entries.at(i).id == id) {
            const uint extId = m_entries.at(i).externalId;
            m_entries.removeAt(i);
            recomputeUnread();
            Q_EMIT itemsChanged();
            if (m_servingDirect && extId > 0) {
                emitServerSignal(QStringLiteral("NotificationClosed"), {extId, uint(2)});
            }
            return;
        }
    }
}

void NotificationController::clearAll()
{
    if (m_entries.isEmpty()) {
        return;
    }
    if (m_servingDirect) {
        for (const NotificationEntry &e : std::as_const(m_entries)) {
            if (e.externalId > 0) {
                emitServerSignal(QStringLiteral("NotificationClosed"), {e.externalId, uint(2)});
            }
        }
    }
    m_entries.clear();
    m_unreadCount = 0;
    Q_EMIT itemsChanged();
}

void NotificationController::invokeAction(uint id, const QString &actionKey)
{
    for (int i = 0; i < m_entries.size(); ++i) {
        if (m_entries.at(i).id == id) {
            const uint extId = m_entries.at(i).externalId;
            if (m_servingDirect && extId > 0) {
                emitServerSignal(QStringLiteral("ActionInvoked"), {extId, actionKey});
            }
            focusApp(id);
            return;
        }
    }
}

void NotificationController::focusApp(uint id)
{
    QString key;
    for (int i = 0; i < m_entries.size(); ++i) {
        if (m_entries.at(i).id == id) {
            if (m_entries[i].unread) {
                m_entries[i].unread = false;
                recomputeUnread();
                Q_EMIT itemsChanged();
            }
            key = m_entries.at(i).desktopEntry.trimmed().toLower();
            if (key.isEmpty()) {
                key = m_entries.at(i).appName.trimmed().toLower();
            }
            break;
        }
    }
    if (key.isEmpty()) {
        return;
    }
    key.remove(QLatin1Char('"')).remove(QLatin1Char('\\'));

    const QString path = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
        + QStringLiteral("/dynamic-island-notif-focus.js");
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }
    const QString js = QStringLiteral(
        "var key = \"%1\";"
        "var list = workspace.windowList();"
        "for (var i = 0; i < list.length; i++) {"
        "  var w = list[i];"
        "  var df = (w.desktopFileName || '').toLowerCase();"
        "  var rc = (w.resourceClass || '').toLowerCase();"
        "  var cap = (w.caption || '').toLowerCase();"
        "  if (df.indexOf(key) !== -1 || rc.indexOf(key) !== -1 || cap.indexOf(key) !== -1) {"
        "    if (w.minimized) w.minimized = false;"
        "    workspace.activeWindow = w;"
        "    break;"
        "  }"
        "}")
        .arg(key);
    file.write(js.toUtf8());
    file.close();

    QDBusInterface scripting(QStringLiteral("org.kde.KWin"),
                             QStringLiteral("/Scripting"),
                             QStringLiteral("org.kde.kwin.Scripting"));
    const QDBusReply<int> scriptId = scripting.call(QStringLiteral("loadScript"), path,
        QStringLiteral("dynamic-island-notif-focus-%1").arg(QDateTime::currentMSecsSinceEpoch()));
    if (!scriptId.isValid()) {
        return;
    }
    QDBusInterface script(QStringLiteral("org.kde.KWin"),
                          QStringLiteral("/Scripting/Script%1").arg(scriptId.value()),
                          QStringLiteral("org.kde.kwin.Script"));
    script.call(QStringLiteral("run"));
}

void NotificationController::openSettings()
{
    QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_notifications")});
}
