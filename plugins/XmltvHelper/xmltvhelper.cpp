#include "xmltvhelper.h"
#include "xmltvcore.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QXmlStreamReader>
#include <QDebug>
#include <QtConcurrentRun>

namespace {

constexpr qint64 kMaxDownloadBytes = 128 * 1024 * 1024;
constexpr int kMaxIconBytes = 4 * 1024 * 1024;
constexpr int kMaxIconRetries = 2;
const char *const kUserAgent = "launchermodular";

bool isHttpUrl(const QString &url)
{
    const QUrl parsed(url);
    return parsed.isValid() && (parsed.scheme() == QStringLiteral("http")
                                || parsed.scheme() == QStringLiteral("https"));
}

// Extension from the image signature (never trust the URL or MIME alone).
QString imageSuffix(const QByteArray &data, const QString &contentType)
{
    if (data.startsWith("\x89PNG\r\n\x1a\n"))
        return QStringLiteral("png");
    if (data.startsWith("\xff\xd8\xff"))
        return QStringLiteral("jpg");
    if (data.startsWith("GIF87a") || data.startsWith("GIF89a"))
        return QStringLiteral("gif");
    if (data.size() > 12 && data.startsWith("RIFF")
            && data.mid(8, 4) == QByteArray("WEBP"))
        return QStringLiteral("webp");
    if (data.size() > 2 && data.startsWith("BM"))
        return QStringLiteral("bmp");
    if (data.size() > 4 && data.startsWith("\x00\x00\x01\x00"))
        return QStringLiteral("ico");
    if (data.left(1024).trimmed().toLower().contains("<svg"))
        return QStringLiteral("svg");

    const QString type = contentType.split(QLatin1Char(';')).first().trimmed().toLower();
    if (type == QLatin1String("image/png"))
        return QStringLiteral("png");
    if (type == QLatin1String("image/jpeg"))
        return QStringLiteral("jpg");
    if (type == QLatin1String("image/gif"))
        return QStringLiteral("gif");
    if (type == QLatin1String("image/webp"))
        return QStringLiteral("webp");
    if (type == QLatin1String("image/svg+xml"))
        return QStringLiteral("svg");
    if (type == QLatin1String("image/bmp"))
        return QStringLiteral("bmp");
    if (type == QLatin1String("image/x-icon")
            || type == QLatin1String("image/vnd.microsoft.icon"))
        return QStringLiteral("ico");
    return QString();
}

const QStringList &iconSuffixes()
{
    static const QStringList suffixes = {
        QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("gif"),
        QStringLiteral("webp"), QStringLiteral("bmp"), QStringLiteral("ico"),
        QStringLiteral("svg")
    };
    return suffixes;
}

} // namespace

XmltvHelper::XmltvHelper(QObject *parent)
    : QObject(parent),
      m_manager(new QNetworkAccessManager(this))
{
}

QString XmltvHelper::cacheDir() const
{
    QString base = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.cache/launchermodular.lut11");
    return base;
}

QString XmltvHelper::cachePath(const QString &key) const
{
    const QByteArray hash = QCryptographicHash::hash(key.toUtf8(),
                                                     QCryptographicHash::Sha1);
    return cacheDir() + QStringLiteral("/xmltv/")
            + QString::fromLatin1(hash.toHex()) + QStringLiteral(".xml");
}

QString XmltvHelper::iconCacheBase(const QString &remoteUrl) const
{
    const QByteArray hash = QCryptographicHash::hash(remoteUrl.toUtf8(),
                                                     QCryptographicHash::Sha1);
    return cacheDir() + QStringLiteral("/xmltv-icons/")
            + QString::fromLatin1(hash.toHex());
}

QString XmltvHelper::cachedUrl(const QString &sourceUrl) const
{
    if (sourceUrl.trimmed().isEmpty())
        return QString();
    return QUrl::fromLocalFile(cachePath(sourceUrl)).toString();
}

bool XmltvHelper::hasCache(const QString &sourceUrl, int maxAgeSeconds) const
{
    if (sourceUrl.trimmed().isEmpty())
        return false;
    const QFileInfo info(cachePath(sourceUrl));
    if (!info.exists() || !info.isFile() || info.size() <= 0)
        return false;
    if (maxAgeSeconds <= 0)
        return true;
    return info.lastModified().secsTo(QDateTime::currentDateTime()) <= maxAgeSeconds;
}

QVariantList XmltvHelper::channels(const QString &sourceUrl) const
{
    QVariantList result;
    QFile file(cachePath(sourceUrl));
    if (!file.open(QIODevice::ReadOnly))
        return result;

    QXmlStreamReader reader(&file);
    while (!reader.atEnd()) {
        if (!reader.readNextStartElement())
            continue;

        if (reader.name() == QLatin1String("programme"))
            break;
        if (reader.name() != QLatin1String("channel")) {
            // Keep descending into the <tv> root; skip unrelated elements.
            if (reader.name() != QLatin1String("tv"))
                reader.skipCurrentElement();
            continue;
        }

        const QString id = reader.attributes().value(QLatin1String("id")).toString();
        QString name;
        QString icon;
        while (reader.readNextStartElement()) {
            if (reader.name() == QLatin1String("display-name")) {
                const QString value = reader.readElementText().trimmed();
                if (name.isEmpty())
                    name = value;
            } else if (reader.name() == QLatin1String("icon")) {
                if (icon.isEmpty())
                    icon = reader.attributes().value(QLatin1String("src")).toString();
                reader.skipCurrentElement();
            } else {
                reader.skipCurrentElement();
            }
        }

        QVariantMap channel;
        channel.insert(QStringLiteral("id"), id);
        channel.insert(QStringLiteral("name"), name.isEmpty() ? id : name);
        channel.insert(QStringLiteral("icon"), icon);
        result.append(channel);
    }

    if (reader.hasError())
        qWarning() << "XmltvHelper: cannot parse channels:" << reader.errorString();
    return result;
}

void XmltvHelper::download(const QString &tag, const QString &sourceUrl)
{
    if (!isHttpUrl(sourceUrl)) {
        emit downloadFinished(tag, 0, QString(),
                              QStringLiteral("Invalid XMLTV URL"));
        return;
    }

    QNetworkRequest request{QUrl(sourceUrl)};
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader,
                      QString::fromLatin1(kUserAgent));

    QNetworkReply *reply = m_manager->get(request);
    connect(reply, &QNetworkReply::finished, this,
            [this, reply, tag, sourceUrl]() {
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray data = reply->readAll();

        if (reply->error() != QNetworkReply::NoError) {
            const QString message = reply->errorString();
            reply->deleteLater();
            emit downloadFinished(tag, status, QString(), message);
            return;
        }
        if (status < 200 || status >= 300) {
            reply->deleteLater();
            emit downloadFinished(tag, status, QString(),
                                  QStringLiteral("HTTP %1").arg(status));
            return;
        }
        if (data.isEmpty()) {
            reply->deleteLater();
            emit downloadFinished(tag, status, QString(),
                                  QStringLiteral("The server returned an empty file"));
            return;
        }
        if (data.size() > kMaxDownloadBytes) {
            reply->deleteLater();
            emit downloadFinished(tag, status, QString(),
                                  QStringLiteral("The downloaded file is too large"));
            return;
        }

        QString error;
        const QByteArray xml = XmltvCore::stripExternalDoctype(
                    XmltvCore::decompressXml(data, &error));
        if (!error.isEmpty() || xml.isEmpty()) {
            reply->deleteLater();
            emit downloadFinished(tag, status, QString(),
                                  error.isEmpty()
                                  ? QStringLiteral("Cannot read the XMLTV file") : error);
            return;
        }

        const QString path = cachePath(sourceUrl);
        QDir().mkpath(QFileInfo(path).absolutePath());
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly) || file.write(xml) != xml.size()
                || !file.commit()) {
            reply->deleteLater();
            emit downloadFinished(tag, status, QString(),
                                  QStringLiteral("Cannot write the XMLTV cache"));
            return;
        }

        reply->deleteLater();
        emit downloadFinished(tag, status, cachedUrl(sourceUrl), QString());
    });
}

void XmltvHelper::slim(const QString &tag, const QString &sourceUrl,
                       qint64 startMs, qint64 endMs)
{
    const QString fullPath = cachePath(sourceUrl);
    if (sourceUrl.trimmed().isEmpty() || startMs >= endMs
            || !QFileInfo(fullPath).exists()) {
        emit slimFinished(tag, 0, QString(),
                          QStringLiteral("No cached XMLTV guide"));
        return;
    }

    // The filtered file is keyed by source and window; window starts are
    // rounded to the hour, so shifting through a day reuses or replaces a
    // handful of small files.
    const QString slimPath = cachePath(sourceUrl + QLatin1Char('|')
                                       + QString::number(startMs) + QLatin1Char('|')
                                       + QString::number(endMs));
    const QFileInfo fullInfo(fullPath);
    const QFileInfo slimInfo(slimPath);
    if (slimInfo.exists() && slimInfo.size() > 0
            && slimInfo.lastModified() >= fullInfo.lastModified()) {
        emit slimFinished(tag, 200, QUrl::fromLocalFile(slimPath).toString(),
                          QString());
        return;
    }

    // Streaming over a national feed still takes a second or two on a
    // phone: run it off the GUI thread and answer through slimFinished.
    QFutureWatcher<QPair<bool, QString> > *watcher
            = new QFutureWatcher<QPair<bool, QString> >(this);
    connect(watcher, &QFutureWatcher<QPair<bool, QString> >::finished, this,
            [this, watcher, tag, slimPath]() {
        const QPair<bool, QString> result = watcher->result();
        watcher->deleteLater();
        if (result.first)
            emit slimFinished(tag, 200, QUrl::fromLocalFile(slimPath).toString(),
                              QString());
        else
            emit slimFinished(tag, 0, QString(), result.second);
    });
    watcher->setFuture(QtConcurrent::run(XmltvCore::filterXmlWindow, fullPath, slimPath,
                                         startMs, endMs));
}

QString XmltvHelper::cachedIconUrl(const QString &remoteUrl) const
{
    const QString base = iconCacheBase(remoteUrl);
    const QStringList &suffixes = iconSuffixes();
    for (const QString &suffix : suffixes) {
        const QString path = base + QLatin1Char('.') + suffix;
        const QFileInfo info(path);
        if (info.exists() && info.isFile() && info.size() > 0)
            return QUrl::fromLocalFile(path).toString();
    }
    return QString();
}

QString XmltvHelper::requestIcon(const QString &remoteUrl)
{
    if (!isHttpUrl(remoteUrl))
        return QString();
    const QString local = cachedIconUrl(remoteUrl);
    if (!local.isEmpty())
        return local;
    if (m_iconPending.contains(remoteUrl) || m_iconFailed.contains(remoteUrl))
        return QString();

    m_iconPending.insert(remoteUrl);
    m_iconQueue.enqueue(remoteUrl);
    startNextIcon();
    return QString();
}

void XmltvHelper::startNextIcon()
{
    if (m_iconFetching || m_iconQueue.isEmpty())
        return;
    m_iconFetching = true;
    sendIconRequest(m_iconQueue.dequeue(), 0);
}

void XmltvHelper::sendIconRequest(const QString &remoteUrl, int attempt)
{
    QNetworkRequest request{QUrl(remoteUrl)};
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader,
                      QString::fromLatin1(kUserAgent));
    QNetworkReply *reply = m_manager->get(request);
    connect(reply, &QNetworkReply::finished, this,
            [this, reply, remoteUrl, attempt]() {
        finishIconRequest(reply, remoteUrl, attempt);
    });
}

void XmltvHelper::failIconRequest(const QString &remoteUrl)
{
    m_iconPending.remove(remoteUrl);
    m_iconFailed.insert(remoteUrl);
    m_iconFetching = false;
    startNextIcon();
}

void XmltvHelper::finishIconRequest(QNetworkReply *reply,
                                    const QString &remoteUrl, int attempt)
{
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray data = reply->readAll();
    const QString contentType = reply->header(QNetworkRequest::ContentTypeHeader).toString();
    const bool httpOk = reply->error() == QNetworkReply::NoError
            && status >= 200 && status < 300;

    if (!httpOk || data.isEmpty() || data.size() > kMaxIconBytes) {
        reply->deleteLater();
        // Bursts from Wikimedia are answered with 429: back off and retry a
        // little later rather than losing the channel icon for the session.
        const bool retryable = status == 429 || status >= 500;
        if (retryable && attempt < kMaxIconRetries) {
            QTimer::singleShot(1000 * (attempt + 1), this,
                               [this, remoteUrl, attempt]() {
                sendIconRequest(remoteUrl, attempt + 1);
            });
            return;
        }
        failIconRequest(remoteUrl);
        return;
    }

    const QString suffix = imageSuffix(data, contentType);
    if (suffix.isEmpty()) {
        reply->deleteLater();
        failIconRequest(remoteUrl);
        return;
    }

    const QString path = iconCacheBase(remoteUrl) + QLatin1Char('.') + suffix;
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(data) != data.size()
            || !file.commit()) {
        reply->deleteLater();
        failIconRequest(remoteUrl);
        return;
    }

    reply->deleteLater();
    m_iconPending.remove(remoteUrl);
    m_iconFetching = false;
    emit iconReady(remoteUrl, QUrl::fromLocalFile(path).toString());
    startNextIcon();
}
