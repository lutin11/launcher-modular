#ifndef XMLTVHELPER_H
#define XMLTVHELPER_H

#include <QObject>
#include <QString>
#include <QVariantList>

class QNetworkAccessManager;

// Downloads an XMLTV guide, transparently decompresses gzip and zip files and
// keeps the resulting XML in the application cache. Qt's XmlListModel cannot
// read compressed XML, so the guide page reads the cached plain XML instead.
// National feeds (e.g. xmltvfr) decompress to hundreds of megabytes, which an
// XmlListModel cannot parse in reasonable time: slim() also produces, in the
// background, a copy of the cached XML reduced to the programmes overlapping
// one time window (the channel elements are kept), small enough for the model.
class XmltvHelper : public QObject
{
    Q_OBJECT
public:
    explicit XmltvHelper(QObject *parent = nullptr);

    Q_INVOKABLE QString cachedUrl(const QString &sourceUrl) const;
    Q_INVOKABLE bool hasCache(const QString &sourceUrl, int maxAgeSeconds) const;
    Q_INVOKABLE QVariantList channels(const QString &sourceUrl) const;
    Q_INVOKABLE void download(const QString &tag, const QString &sourceUrl);
    Q_INVOKABLE void slim(const QString &tag, const QString &sourceUrl,
                          qint64 startMs, qint64 endMs);

signals:
    // status is the HTTP status (0 for a network or format error). url is the
    // file:// URL of the cached XML on success; message is empty on success.
    void downloadFinished(const QString &tag, int status,
                          const QString &url, const QString &message);
    // Emitted when the time-window filtered file is ready (status 200 and the
    // file:// URL) or failed (status 0, message). An already filtered file
    // that is newer than the source cache is returned without reparsing.
    void slimFinished(const QString &tag, int status,
                      const QString &url, const QString &message);

private:
    QString cachePath(const QString &key) const;

    QNetworkAccessManager *m_manager;
};

#endif // XMLTVHELPER_H
