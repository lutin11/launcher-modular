#include "xmltvhelper.h"

#include <QByteArray>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPair>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>
#include <QDebug>
#include <QtConcurrentRun>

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

// Some feeds (e.g. XML TV Fr) start with <!DOCTYPE tv SYSTEM "xmltv.dtd">:
// XmlListModel (QPatternist) then tries to fetch that DTD, fails (it is not
// served), and the whole document cannot be read. QXmlStreamReader does not
// load external DTDs, but writing one back out would poison the filtered
// file too. XMLTV bodies only use the predefined entities (&amp; &lt; &gt;),
// which need no DTD: drop the declaration. Markup being case-sensitive,
// "<!DOCTYPE" is always spelled exactly like this in valid XML.
QByteArray stripExternalDoctype(const QByteArray &xml)
{
    const int limit = qMin(xml.size(), 4096);
    const int start = xml.indexOf("<!DOCTYPE", 0);
    if (start < 0 || start >= limit)
        return xml;
    const int end = xml.indexOf('>', start);
    if (end < 0 || end >= limit)
        return xml;
    return xml.left(start) + xml.mid(end + 1);
}

// XMLTV timestamps: "YYYYMMDDHHMMSS" with an optional " +HHMM" offset.
// Returns epoch milliseconds, or 0 when the value cannot be read.
qint64 parseXmltvTimeMs(const QString &value)
{
    QString digits;
    int index = 0;
    while (index < value.size() && value.at(index).isDigit()) {
        digits.append(value.at(index));
        index++;
    }
    if (digits.size() < 12)
        return 0;
    if (digits.size() > 14)
        digits.truncate(14);
    if (digits.size() < 14)
        digits += QStringLiteral("00").left(14 - digits.size());

    bool ok = false;
    const QDate date(digits.mid(0, 4).toInt(&ok), digits.mid(4, 2).toInt(),
                     digits.mid(6, 2).toInt());
    const QTime time(digits.mid(8, 2).toInt(), digits.mid(10, 2).toInt(),
                     digits.mid(12, 2).toInt());
    if (!ok || !date.isValid() || !time.isValid())
        return 0;
    qint64 ms = QDateTime(date, time, Qt::UTC).toMSecsSinceEpoch();

    // Optional " +HHMM" or " -HHMM": local time = UTC + offset, so the
    // epoch is the wall-clock time minus the offset.
    while (index < value.size() && value.at(index) == QLatin1Char(' '))
        index++;
    if (index < value.size()
            && (value.at(index) == QLatin1Char('+') || value.at(index) == QLatin1Char('-'))) {
        const int sign = value.at(index) == QLatin1Char('+') ? 1 : -1;
        const QString offset = value.mid(index + 1);
        bool offsetOk = false;
        const int offsetHours = offset.mid(0, 2).toInt(&offsetOk);
        if (offsetOk) {
            const int offsetMinutes = offset.mid(2, 2).toInt(&offsetOk);
            const int minutes = offsetHours * 60 + (offsetOk ? offsetMinutes : 0);
            ms -= qint64(sign) * minutes * 60000;
        }
    }
    return ms;
}

// Copies the element the reader is currently on (its StartElement token) into
// the writer, including all its children, without building a DOM.
void copyElement(QXmlStreamReader &reader, QXmlStreamWriter &writer)
{
    int depth = 1;
    writer.writeCurrentToken(reader);
    while (!reader.atEnd() && depth > 0) {
        const QXmlStreamReader::TokenType token = reader.readNext();
        if (token == QXmlStreamReader::StartElement)
            depth++;
        else if (token == QXmlStreamReader::EndElement)
            depth--;
        if (token == QXmlStreamReader::Invalid)
            return;
        writer.writeCurrentToken(reader);
    }
}

// Streaming filter: keeps the root element and every <channel>, but only the
// <programme> elements overlapping [startMs, endMs]. Returns { true, url }
// or { false, message }. Runs in a worker thread (QtConcurrent).
QPair<bool, QString> filterXmlWindow(const QString &inPath, const QString &outPath,
                                     qint64 startMs, qint64 endMs)
{
    QFile input(inPath);
    if (!input.open(QIODevice::ReadOnly))
        return qMakePair(false, QStringLiteral("Cannot open the cached guide"));
    QSaveFile output(outPath);
    if (!output.open(QIODevice::WriteOnly))
        return qMakePair(false, QStringLiteral("Cannot write the filtered guide"));

    QXmlStreamReader reader(&input);
    // QXmlStreamReader does not fetch external DTDs; the DTD token (old
    // caches still carry one, see stripExternalDoctype) is simply not copied
    // to the output, which keeps the filtered file readable by XmlListModel.
    bool rootOpen = false;
    bool rootEnded = false;

    {
        // Scoped: QXmlStreamWriter only guarantees its buffer is flushed in
        // its destructor, so it must be gone before commit().
        QXmlStreamWriter writer(&output);
        while (!reader.atEnd() && !rootEnded) {
            const QXmlStreamReader::TokenType token = reader.readNext();
            if (token == QXmlStreamReader::StartDocument) {
                writer.writeStartDocument();
                continue;
            }
            if (token == QXmlStreamReader::Invalid)
                return qMakePair(false, QStringLiteral("Invalid XMLTV file: ")
                                            + reader.errorString());
            if (token != QXmlStreamReader::StartElement) {
                // Closing tags and text inside the tree (root close included).
                if (rootOpen) {
                    writer.writeCurrentToken(reader);
                    if (token == QXmlStreamReader::EndElement)
                        rootEnded = true;
                }
                continue;
            }
            if (!rootOpen) {
                writer.writeStartElement(reader.name().toString());
                const QXmlStreamAttributes attributes = reader.attributes();
                for (const QXmlStreamAttribute &attribute : attributes)
                    writer.writeAttribute(attribute.name().toString(),
                                          attribute.value().toString());
                rootOpen = true;
                continue;
            }
            if (reader.name() == QLatin1String("programme")) {
                const QXmlStreamAttributes attributes = reader.attributes();
                const qint64 start = parseXmltvTimeMs(attributes.value(QLatin1String("start")).toString());
                const qint64 stop = parseXmltvTimeMs(attributes.value(QLatin1String("stop")).toString());
                if (start > 0 && stop > start && stop > startMs && start < endMs)
                    copyElement(reader, writer);
                else
                    reader.skipCurrentElement();
            } else {
                // <channel> and anything else at the root level is kept: the
                // channel list is small and the models read it from this file.
                copyElement(reader, writer);
            }
        }
    }

    if (reader.hasError())
        return qMakePair(false, QStringLiteral("Invalid XMLTV file: ")
                                    + reader.errorString());
    if (!rootOpen || !rootEnded)
        return qMakePair(false, QStringLiteral("The cached guide XML is truncated"));
    if (!output.commit())
        return qMakePair(false, QStringLiteral("Cannot write the filtered guide"));
    return qMakePair(true, QUrl::fromLocalFile(outPath).toString());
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
        const QByteArray xml = stripExternalDoctype(decompressXml(data, &error));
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
    watcher->setFuture(QtConcurrent::run(filterXmlWindow, fullPath, slimPath,
                                         startMs, endMs));
}
