#ifndef XMLTVHELPER_H
#define XMLTVHELPER_H

#include <QObject>
#include <QQueue>
#include <QSet>
#include <QString>
#include <QVariantList>

class QNetworkAccessManager;
class QNetworkReply;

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
    // Channel icons are fetched one at a time into the cache, with a
    // descriptive User-Agent: Wikimedia answers 429 to concurrent requests.
    // Returns the cached file:// URL immediately when available, otherwise
    // queues the download and returns an empty string; iconReady() is emitted
    // once the file is written. Failures stay silent (the channel keeps its
    // name without icon, as before).
    Q_INVOKABLE QString requestIcon(const QString &remoteUrl);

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
    void iconReady(const QString &remoteUrl, const QString &localUrl);

private:
    QString cachePath(const QString &key) const;
    QString cacheDir() const;
    QString iconCacheBase(const QString &remoteUrl) const;
    QString cachedIconUrl(const QString &remoteUrl) const;
    void startNextIcon();
    void sendIconRequest(const QString &remoteUrl, int attempt);
    void finishIconRequest(QNetworkReply *reply, const QString &remoteUrl, int attempt);
    void failIconRequest(const QString &remoteUrl);

    QNetworkAccessManager *m_manager;
    QQueue<QString> m_iconQueue;
    QSet<QString> m_iconPending;
    QSet<QString> m_iconFailed;
    bool m_iconFetching = false;
};

#endif // XMLTVHELPER_H
