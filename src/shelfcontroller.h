#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantList>

/**
 * Temporary drag-and-drop file shelf ("Notch Drop Zone") for Dynamic Island.
 * Users can drop files onto the notch to park them while switching windows or
 * virtual desktops, then drag them back out into any app or open/remove them.
 */
class ShelfController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(int count READ count NOTIFY itemsChanged)

public:
    explicit ShelfController(QObject *parent = nullptr);

    QVariantList items() const { return m_items; }
    int count() const { return m_items.size(); }

    Q_INVOKABLE void addUrls(const QList<QUrl> &urls);
    Q_INVOKABLE void removeAt(int index);
    Q_INVOKABLE void clear();
    Q_INVOKABLE void openItem(int index);
    Q_INVOKABLE void startDrag(int index);

Q_SIGNALS:
    void itemsChanged();

private:
    QVariantList m_items;
};
