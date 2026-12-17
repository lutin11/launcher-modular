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
#include <QUrl>
#include <QXmlStreamReader>
#include <QDebug>
#include <QtConcurrentRun>

namespace {

constexpr qint64 kMaxDownloadBytes = 128 * 1024 * 1024;

} // namespace

XmltvHelper::XmltvHelper(QObject *parent)
    : QObject(parent),
      m_manager(new QNetworkAccessManager(this))
{
}

QString XmltvHelper::cachePath(const QString &sourceUrl) const
{
    QString base = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.cache/launchermodular.lut11");
    const QByteArray hash = QCryptographicHash::hash(sourceUrl.toUtf8(),
                                                     QCryptographicHash::Sha1);
    return base + QStringLiteral("/xmltv/")
            + QString::fromLatin1(hash.toHex()) + QStringLiteral(".xml");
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
    const QUrl url(sourceUrl);
    if (!url.isValid() || (url.scheme() != QStringLiteral("http")
                           && url.scheme() != QStringLiteral("https"))) {
        emit downloadFinished(tag, 0, QString(),
                              QStringLiteral("Invalid XMLTV URL"));
        return;
    }

    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("launchermodular"));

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
