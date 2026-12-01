#ifndef XMLTVHELPER_H
#define XMLTVHELPER_H

#include <QObject>
#include <QString>
#include <QVariantList>

class QNetworkAccessManager;

// Downloads an XMLTV guide, transparently decompresses gzip and zip files and
// keeps the resulting XML in the application cache. Qt's XmlListModel cannot
// read compressed XML, so the guide page reads the cached plain XML instead.
class XmltvHelper : public QObject
{
    Q_OBJECT
public:
    explicit XmltvHelper(QObject *parent = nullptr);

    Q_INVOKABLE QString cachedUrl(const QString &sourceUrl) const;
    Q_INVOKABLE bool hasCache(const QString &sourceUrl, int maxAgeSeconds) const;
    Q_INVOKABLE QVariantList channels(const QString &sourceUrl) const;
    Q_INVOKABLE void download(const QString &tag, const QString &sourceUrl);

signals:
    // status is the HTTP status (0 for a network or format error). url is the
    // file:// URL of the cached XML on success; message is empty on success.
    void downloadFinished(const QString &tag, int status,
                          const QString &url, const QString &message);

private:
    QString cachePath(const QString &sourceUrl) const;

    QNetworkAccessManager *m_manager;
};

#endif // XMLTVHELPER_H
