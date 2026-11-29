#include "xmltvhelper.h"

#include <QByteArray>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QXmlStreamReader>
#include <QDebug>

#include <cstring>
#include <zlib.h>

namespace {

constexpr qint64 kMaxDownloadBytes = 128 * 1024 * 1024;
constexpr qint64 kMaxXmlBytes = 128 * 1024 * 1024;

quint16 readLe16(const QByteArray &data, int offset)
{
    return static_cast<quint16>(static_cast<unsigned char>(data.at(offset)))
            | static_cast<quint16>(static_cast<unsigned char>(data.at(offset + 1)) << 8);
}

quint32 readLe32(const QByteArray &data, int offset)
{
    return static_cast<quint32>(static_cast<unsigned char>(data.at(offset)))
            | (static_cast<quint32>(static_cast<unsigned char>(data.at(offset + 1))) << 8)
            | (static_cast<quint32>(static_cast<unsigned char>(data.at(offset + 2))) << 16)
            | (static_cast<quint32>(static_cast<unsigned char>(data.at(offset + 3))) << 24);
}

QByteArray inflateData(const QByteArray &input, int windowBits,
                       qint64 expectedSize, QString *error)
{
    z_stream stream;
    std::memset(&stream, 0, sizeof(stream));
    stream.next_in = reinterpret_cast<Bytef *>(const_cast<char *>(input.constData()));
    stream.avail_in = static_cast<uInt>(input.size());

    if (inflateInit2(&stream, windowBits) != Z_OK) {
        *error = QStringLiteral("Cannot initialise the decompressor");
        return QByteArray();
    }

    QByteArray output;
    if (expectedSize > 0 && expectedSize < kMaxXmlBytes)
        output.reserve(static_cast<int>(expectedSize));

    char buffer[32768];
    int result = Z_OK;
    while (result != Z_STREAM_END) {
        stream.next_out = reinterpret_cast<Bytef *>(buffer);
        stream.avail_out = sizeof(buffer);
        result = inflate(&stream, Z_NO_FLUSH);
        if (result != Z_OK && result != Z_STREAM_END) {
            *error = QStringLiteral("Invalid compressed XML");
            break;
        }

        const int produced = static_cast<int>(sizeof(buffer) - stream.avail_out);
        if (produced > 0) {
            if (output.size() + produced > kMaxXmlBytes) {
                *error = QStringLiteral("The XML file is too large");
                break;
            }
            output.append(buffer, produced);
        }

        // No more input and output space left: the stream may still have the
        // final gzip/zip marker buffered, so call inflate once more. If it
        // keeps returning Z_OK with no input, the file is truncated.
        if (result == Z_OK && stream.avail_in == 0 && stream.avail_out != 0) {
            *error = QStringLiteral("Truncated compressed XML");
            break;
        }
    }

    inflateEnd(&stream);
    if (!error->isEmpty())
        return QByteArray();
    if (output.isEmpty()) {
        *error = QStringLiteral("The compressed XML is empty");
        return QByteArray();
    }
    return output;
}

QByteArray unzipXml(const QByteArray &data, QString *error)
{
    const int eocd = data.lastIndexOf(QByteArrayLiteral("PK\x05\x06"));
    if (eocd < 0 || eocd + 22 > data.size()) {
        *error = QStringLiteral("Invalid zip file");
        return QByteArray();
    }

    const quint16 entries = readLe16(data, eocd + 10);
    const quint32 centralOffset = readLe32(data, eocd + 16);
    if (entries == 0 || centralOffset >= static_cast<quint32>(data.size())) {
        *error = QStringLiteral("Empty zip file");
        return QByteArray();
    }

    int entryOffset = static_cast<int>(centralOffset);
    int xmlDataOffset = -1;
    quint16 method = 0;
    quint32 compressedSize = 0;
    quint32 uncompressedSize = 0;
    quint16 flags = 0;

    for (quint16 index = 0; index < entries; index++) {
        if (entryOffset + 46 > data.size()
                || readLe32(data, entryOffset) != 0x02014b50) {
            *error = QStringLiteral("Invalid zip directory");
            return QByteArray();
        }

        flags = readLe16(data, entryOffset + 8);
        method = readLe16(data, entryOffset + 10);
        compressedSize = readLe32(data, entryOffset + 20);
        uncompressedSize = readLe32(data, entryOffset + 24);
        const int nameLength = readLe16(data, entryOffset + 28);
        const int extraLength = readLe16(data, entryOffset + 30);
        const int commentLength = readLe16(data, entryOffset + 32);
        const quint32 localOffset = readLe32(data, entryOffset + 42);

        if (entryOffset + 46 + nameLength > data.size()) {
            *error = QStringLiteral("Invalid zip entry");
            return QByteArray();
        }
        const QString name = QString::fromUtf8(
                    data.constData() + entryOffset + 46, nameLength);

        if (!name.endsWith(QLatin1Char('/'))
                && name.endsWith(QStringLiteral(".xml"), Qt::CaseInsensitive)) {
            if (flags & 0x0001) {
                *error = QStringLiteral("The zip file is encrypted");
                return QByteArray();
            }
            if (localOffset + 30 > static_cast<quint32>(data.size())) {
                *error = QStringLiteral("Invalid zip entry offset");
                return QByteArray();
            }
            const int local = static_cast<int>(localOffset);
            if (readLe32(data, local) != 0x04034b50) {
                *error = QStringLiteral("Invalid zip local header");
                return QByteArray();
            }
            const int localNameLength = readLe16(data, local + 26);
            const int localExtraLength = readLe16(data, local + 28);
            xmlDataOffset = local + 30 + localNameLength + localExtraLength;
            if (xmlDataOffset < 0
                    || static_cast<qint64>(xmlDataOffset) + compressedSize > data.size()) {
                *error = QStringLiteral("Invalid zip data");
                return QByteArray();
            }
            break;
        }

        entryOffset += 46 + nameLength + extraLength + commentLength;
    }

    if (xmlDataOffset < 0) {
        *error = QStringLiteral("No XML file found in the zip archive");
        return QByteArray();
    }
    if (uncompressedSize > kMaxXmlBytes) {
        *error = QStringLiteral("The XML file is too large");
        return QByteArray();
    }

    const QByteArray compressed = data.mid(xmlDataOffset, static_cast<int>(compressedSize));
    if (method == 0)
        return compressed;
    if (method == 8)
        return inflateData(compressed, -MAX_WBITS, uncompressedSize, error);

    *error = QStringLiteral("Unsupported zip compression method");
    return QByteArray();
}

QByteArray decompressXml(const QByteArray &data, QString *error)
{
    const QByteArray trimmed = data.trimmed();
    int start = 0;
    if (trimmed.startsWith("\xEF\xBB\xBF"))
        start = 3;
    if (start < trimmed.size() && trimmed.at(start) == '<')
        return data;

    if (data.startsWith("\x1F\x8B"))
        return inflateData(data, 15 + 32, 0, error);
    if (data.startsWith("PK\x03\x04"))
        return unzipXml(data, error);

    *error = QStringLiteral("Unsupported file format (XML, XML.GZ or ZIP expected)");
    return QByteArray();
}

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
        const QByteArray xml = decompressXml(data, &error);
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
