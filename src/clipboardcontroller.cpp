#include "clipboardcontroller.h"

#include <QClipboard>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

namespace {
const QString kKlipperService = QStringLiteral("org.kde.klipper");
const QString kKlipperPath = QStringLiteral("/klipper");
const QString kKlipperIface = QStringLiteral("org.kde.klipper.klipper");
constexpr int kMaxItems = 25;
} // namespace

ClipboardController::ClipboardController(QObject *parent)
    : QObject(parent)
{
    m_debounce = new QTimer(this);
    m_debounce->setSingleShot(true);
    m_debounce->setInterval(120);
    connect(m_debounce, &QTimer::timeout, this, &ClipboardController::fetchCurrentClipboard);

    if (QClipboard *cb = QGuiApplication::clipboard()) {
        connect(cb, &QClipboard::dataChanged, this, &ClipboardController::onQtClipboardChanged);
    }

    loadPersistedHistory();
    startWatcher();
    QTimer::singleShot(400, this, &ClipboardController::refresh);
}

ClipboardController::~ClipboardController()
{
    if (m_watchProc) {
        m_watchProc->kill();
        m_watchProc->waitForFinished(300);
    }
}

void ClipboardController::startWatcher()
{
    if (m_watchProc) {
        return;
    }
    m_watchProc = new QProcess(this);
    m_watchProc->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_watchProc, &QProcess::readyReadStandardOutput,
            this, &ClipboardController::onWatchOutput);
    connect(m_watchProc, &QProcess::errorOccurred, this, [this]() {
        if (m_watchProc) {
            m_watchProc->deleteLater();
            m_watchProc = nullptr;
        }
    });
    m_watchProc->start(QStringLiteral("wl-paste"),
                       {QStringLiteral("--type"), QStringLiteral("text/plain"),
                        QStringLiteral("--watch"), QStringLiteral("echo"), QStringLiteral("TICK")});
}

void ClipboardController::onWatchOutput()
{
    if (m_watchProc) {
        m_watchProc->readAllStandardOutput();
    }
    m_debounce->start();
}

void ClipboardController::onQtClipboardChanged()
{
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        const QString txt = cb->text(QClipboard::Clipboard);
        if (!txt.trimmed().isEmpty()) {
            recordEntry(txt);
        }
    }
}

void ClipboardController::refresh()
{
    tryLoadKlipper();
    fetchCurrentClipboard();
}

void ClipboardController::fetchCurrentClipboard()
{
    if (m_readProc) {
        return;
    }
    m_readProc = new QProcess(this);
    connect(m_readProc, qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
            this, [this](int exitCode, QProcess::ExitStatus) {
                if (!m_readProc) {
                    return;
                }
                const QString text = QString::fromUtf8(m_readProc->readAllStandardOutput());
                m_readProc->deleteLater();
                m_readProc = nullptr;
                if (exitCode == 0 && !text.trimmed().isEmpty()) {
                    recordEntry(text);
                } else {
                    onQtClipboardChanged();
                }
            });
    connect(m_readProc, &QProcess::errorOccurred, this, [this]() {
        if (m_readProc) {
            m_readProc->deleteLater();
            m_readProc = nullptr;
        }
        onQtClipboardChanged();
    });
    m_readProc->start(QStringLiteral("wl-paste"),
                      {QStringLiteral("--type"), QStringLiteral("text/plain"),
                       QStringLiteral("--no-newline")});
}

void ClipboardController::tryLoadKlipper()
{
    QDBusMessage msg = QDBusMessage::createMethodCall(
        kKlipperService, kKlipperPath, kKlipperIface,
        QStringLiteral("getClipboardHistoryMenu"));
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 250);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return;
    }
    const QStringList raw = reply.arguments().at(0).toStringList();
    bool changed = false;
    for (int i = raw.size() - 1; i >= 0; --i) {
        const QString &entry = raw.at(i);
        if (entry.trimmed().isEmpty()) {
            continue;
        }
        if (!m_items.contains(entry)) {
            m_items.prepend(entry);
            changed = true;
        }
    }
    while (m_items.size() > kMaxItems) {
        m_items.removeLast();
        changed = true;
    }
    if (changed) {
        Q_EMIT itemsChanged();
    }
}

void ClipboardController::recordEntry(const QString &text)
{
    if (text.trimmed().isEmpty()) {
        return;
    }
    if (!m_items.isEmpty() && m_items.first() == text) {
        return;
    }
    m_items.removeAll(text);
    m_items.prepend(text);
    while (m_items.size() > kMaxItems) {
        m_items.removeLast();
    }
    savePersistedHistory();
    Q_EMIT itemsChanged();
}

QString ClipboardController::historyFilePath() const
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    return dir + QStringLiteral("/clipboard.json");
}

void ClipboardController::loadPersistedHistory()
{
    QFile file(historyFilePath());
    if (!file.open(QIODevice::ReadOnly)) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    if (!doc.isArray()) {
        return;
    }
    const QJsonArray arr = doc.array();
    for (const QJsonValue &v : arr) {
        const QString s = v.toString();
        if (!s.trimmed().isEmpty() && !m_items.contains(s)) {
            m_items.append(s);
            if (m_items.size() >= kMaxItems) {
                break;
            }
        }
    }
}

void ClipboardController::savePersistedHistory() const
{
    const QString path = historyFilePath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }
    QJsonArray arr;
    for (const QString &item : m_items) {
        arr.append(item);
    }
    file.write(QJsonDocument(arr).toJson(QJsonDocument::Compact));
}

void ClipboardController::copyItem(const QString &text)
{
    if (text.isEmpty()) {
        return;
    }
    recordEntry(text);

    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text, QClipboard::Clipboard);
    }

    auto *copyProc = new QProcess(this);
    connect(copyProc, qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
            copyProc, &QObject::deleteLater);
    connect(copyProc, &QProcess::errorOccurred, copyProc, &QObject::deleteLater);
    copyProc->start(QStringLiteral("wl-copy"),
                    {QStringLiteral("--type"), QStringLiteral("text/plain")});
    if (copyProc->waitForStarted(300)) {
        copyProc->write(text.toUtf8());
        copyProc->closeWriteChannel();
    }
}

void ClipboardController::clearAll()
{
    QProcess::startDetached(QStringLiteral("wl-copy"), {QStringLiteral("--clear")});
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->clear(QClipboard::Clipboard);
    }
    if (!m_items.isEmpty()) {
        m_items.clear();
        savePersistedHistory();
        Q_EMIT itemsChanged();
    }
}
