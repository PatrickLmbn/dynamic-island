#include "shelfcontroller.h"

#include <QDesktopServices>
#include <QDrag>
#include <QFileInfo>
#include <QMimeData>
#include <QMimeDatabase>
#include <QVariantMap>

ShelfController::ShelfController(QObject *parent)
    : QObject(parent)
{
}

void ShelfController::addUrls(const QList<QUrl> &urls)
{
    QMimeDatabase mimeDb;
    bool changed = false;

    for (const QUrl &url : urls) {
        if (!url.isValid()) {
            continue;
        }
        const QString urlStr = url.toString();
        bool exists = false;
        for (const QVariant &v : m_items) {
            if (v.toMap().value(QStringLiteral("url")).toString() == urlStr) {
                exists = true;
                break;
            }
        }
        if (exists) {
            continue;
        }

        const QString localPath = url.isLocalFile() ? url.toLocalFile() : QString();
        const QFileInfo fi(localPath);
        const QString name = !localPath.isEmpty() ? fi.fileName() : url.fileName();
        const QMimeType mime = !localPath.isEmpty()
            ? mimeDb.mimeTypeForFile(localPath)
            : mimeDb.mimeTypeForUrl(url);
        const QString icon = mime.iconName().isEmpty()
            ? QStringLiteral("text-x-generic")
            : mime.iconName();
        const bool isImage = !localPath.isEmpty() && mime.name().startsWith(QLatin1String("image/"));

        QVariantMap entry;
        entry.insert(QStringLiteral("url"), urlStr);
        entry.insert(QStringLiteral("localPath"), localPath);
        entry.insert(QStringLiteral("name"), name.isEmpty() ? urlStr : name);
        entry.insert(QStringLiteral("icon"), icon);
        entry.insert(QStringLiteral("isImage"), isImage);
        m_items.append(entry);
        changed = true;
    }

    if (changed) {
        Q_EMIT itemsChanged();
    }
}

void ShelfController::removeAt(int index)
{
    if (index < 0 || index >= m_items.size()) {
        return;
    }
    m_items.removeAt(index);
    Q_EMIT itemsChanged();
}

void ShelfController::clear()
{
    if (m_items.isEmpty()) {
        return;
    }
    m_items.clear();
    Q_EMIT itemsChanged();
}

void ShelfController::openItem(int index)
{
    if (index < 0 || index >= m_items.size()) {
        return;
    }
    const QUrl url(m_items.at(index).toMap().value(QStringLiteral("url")).toString());
    if (url.isValid()) {
        QDesktopServices::openUrl(url);
    }
}

void ShelfController::startDrag(int index)
{
    if (index < 0 || index >= m_items.size()) {
        return;
    }
    const QUrl url(m_items.at(index).toMap().value(QStringLiteral("url")).toString());
    if (!url.isValid()) {
        return;
    }
    auto *drag = new QDrag(this);
    auto *mime = new QMimeData();
    mime->setUrls({url});
    mime->setText(url.isLocalFile() ? url.toLocalFile() : url.toString());
    drag->setMimeData(mime);
    drag->exec(Qt::CopyAction | Qt::MoveAction, Qt::CopyAction);
}
