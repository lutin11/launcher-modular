#include "xmltvhelper.h"
#include "xmltvcore.h"

#include <QtTest>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QHostAddress>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>
#include <QXmlStreamReader>

// Tests of the XmltvHelper singleton surface used by TvGuide.qml: reading
// the channel list from the cache, and the slim() time-window flow (fresh
// run through QtConcurrent, cached reuse answered synchronously, error
// paths). Fixtures are the real-guide extracts described in
// fixtures/README.md; the cache is redirected by QStandardPaths test mode.

namespace {

struct Program
{
    qint64 start;
    qint64 stop;
};

// Count of <programme> elements and channel count. The filter logic is not
// reused; the timestamp parser is (unit-tested in tst_xmltvcore), so that
// timezone offsets cannot shift the expected counts at the window bounds.
// Returns an empty string on success, the reader error otherwise.
QString scan(const QString &path, int *channels, QList<Program> *programs)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return QStringLiteral("cannot open");
    QXmlStreamReader reader(&file);
    while (!reader.atEnd()) {
        if (reader.readNext() != QXmlStreamReader::StartElement)
            continue;
        if (reader.name() == QLatin1String("channel")) {
            *channels += 1;
            reader.skipCurrentElement();
        } else if (reader.name() == QLatin1String("programme")) {
            Program program;
            program.start = XmltvCore::parseXmltvTimeMs(
                        reader.attributes().value(QLatin1String("start")).toString());
            program.stop = XmltvCore::parseXmltvTimeMs(
                        reader.attributes().value(QLatin1String("stop")).toString());
            programs->append(program);
            reader.skipCurrentElement();
        }
    }
    return reader.hasError() ? reader.errorString() : QString();
}

const qint64 HOUR = 3600000LL;

// Minimal loopback HTTP server for the icon tests: serves PNG bytes (no real
// image decoding happens in the helper, only signature detection), consumes
// the optional status sequence, and records concurrent requests to check
// that icons are fetched one at a time.
class IconTestServer : public QObject
{
public:
    IconTestServer()
    {
        connect(&m_server, &QTcpServer::newConnection, this, [this]() {
            while (m_server.hasPendingConnections()) {
                QTcpSocket *socket = m_server.nextPendingConnection();
                connect(socket, &QTcpSocket::readyRead, socket, [this, socket]() {
                    QByteArray &buffer = m_buffers[socket];
                    buffer += socket->readAll();
                    if (!buffer.contains("\r\n\r\n"))
                        return;
                    handleRequest(socket, buffer);
                    buffer.clear();
                });
                connect(socket, &QTcpSocket::disconnected, socket, [this, socket]() {
                    m_buffers.remove(socket);
                    socket->deleteLater();
                });
            }
        });
    }

    bool listen() { return m_server.listen(QHostAddress::LocalHost, 0); }

    QString url(const QString &path) const
    {
        return QStringLiteral("http://127.0.0.1:%1%2")
                .arg(m_server.serverPort()).arg(path);
    }

    QList<int> statuses;
    int delayMs = 0;
    int requests = 0;
    int active = 0;
    int maxActive = 0;

private:
    static QByteArray pngBody()
    {
        QByteArray body("\x89PNG\r\n\x1a\n", 8);
        body += "icon-test-data";
        return body;
    }

    void handleRequest(QTcpSocket *socket, const QByteArray &buffer)
    {
        const QByteArray path = buffer.left(buffer.indexOf('\r')).split(' ').value(1);
        Q_UNUSED(path);
        requests++;
        active++;
        maxActive = qMax(maxActive, active);
        const int status = statuses.isEmpty() ? 200 : statuses.takeFirst();

        QTimer::singleShot(delayMs, socket, [this, socket, status]() {
            const QByteArray body = status == 200 ? pngBody() : QByteArray();
            QByteArray response = "HTTP/1.1 " + QByteArray::number(status) + " X\r\n";
            response += "Content-Type: image/png\r\n";
            response += "Content-Length: " + QByteArray::number(body.size()) + "\r\n";
            response += "Connection: close\r\n\r\n";
            response += body;
            socket->write(response);
            socket->disconnectFromHost();
            active--;
        });
    }

    QTcpServer m_server;
    QHash<QTcpSocket *, QByteArray> m_buffers;
};

} // namespace

class TstXmltvHelper : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();

    void channelsFromCache();
    void slimProducesFilteredFile();
    void slimReusesCachedFileSynchronously();
    void slimRejectsBadRequests();
    void iconRequestSerializesAndCaches();
    void iconRequestRetriesRateLimit();
    void iconRequestRejectsNonHttp();

private:
    // Copies the fixture into the cache slot of sourceUrl, as download()
    // would after decompression.
    void stageFixture(XmltvHelper &helper, const QString &sourceUrl,
                      const QString &fixtureName);
    QString cacheFileOf(XmltvHelper &helper, const QString &sourceUrl) const;

    // Window in the middle of the extract [first+6h, first+12h[ plus the
    // number of programmes overlapping it, shared by the slim() tests.
    void computeWindow(const QList<Program> &programs, qint64 *start,
                       qint64 *end, int *expected);

    QTemporaryDir m_tempDir;
    QString m_fixtureDir;
};

void TstXmltvHelper::initTestCase()
{
    QVERIFY(m_tempDir.isValid());
    // Redirects QStandardPaths::CacheLocation under the temporary directory.
    QStandardPaths::setTestModeEnabled(true);
    QCoreApplication::setApplicationName(QFileInfo(m_tempDir.path()).fileName());
    m_fixtureDir = QStringLiteral(TESTS_FIXTURE_DIR);
    QVERIFY(QFileInfo::exists(m_fixtureDir + QStringLiteral("/fr-tnt.xml")));
}

QString TstXmltvHelper::cacheFileOf(XmltvHelper &helper, const QString &sourceUrl) const
{
    return QUrl(helper.cachedUrl(sourceUrl)).toLocalFile();
}

void TstXmltvHelper::stageFixture(XmltvHelper &helper, const QString &sourceUrl,
                                  const QString &fixtureName)
{
    const QString cacheFile = cacheFileOf(helper, sourceUrl);
    QDir().mkpath(QFileInfo(cacheFile).absolutePath());
    QFile::remove(cacheFile);
    QVERIFY(QFile::copy(m_fixtureDir + QLatin1Char('/') + fixtureName, cacheFile));
}

void TstXmltvHelper::computeWindow(const QList<Program> &programs, qint64 *start,
                                   qint64 *end, int *expected)
{
    qint64 firstStart = 0;
    for (const Program &program : programs) {
        if (program.start > 0 && (firstStart == 0 || program.start < firstStart))
            firstStart = program.start;
    }
    QVERIFY(firstStart > 0);
    *start = firstStart + 6 * HOUR;
    *end = firstStart + 12 * HOUR;
    *expected = 0;
    for (const Program &program : programs) {
        if (program.stop > *start && program.start < *end)
            *expected += 1;
    }
}

void TstXmltvHelper::channelsFromCache()
{
    XmltvHelper helper;
    const QString url = QStringLiteral("https://tests.invalid/fr.xml");
    stageFixture(helper, url, QStringLiteral("fr-tnt.xml"));

    const QVariantList channels = helper.channels(url);
    QCOMPARE(channels.size(), 3);
    bool withIcon = false;
    for (const QVariant &variant : channels) {
        const QVariantMap channel = variant.toMap();
        QVERIFY(!channel.value(QStringLiteral("id")).toString().isEmpty());
        QVERIFY(!channel.value(QStringLiteral("name")).toString().isEmpty());
        if (!channel.value(QStringLiteral("icon")).toString().isEmpty())
            withIcon = true;
    }
    // The xmltvfr channels carry icons; channels() must extract them.
    QVERIFY(withIcon);

    // Unknown source: empty list, no crash.
    QVERIFY(helper.channels(QStringLiteral("https://tests.invalid/absent.xml")).isEmpty());
}

void TstXmltvHelper::slimProducesFilteredFile()
{
    XmltvHelper helper;
    const QString url = QStringLiteral("https://tests.invalid/slim.xml");
    stageFixture(helper, url, QStringLiteral("fr-tnt.xml"));

    int channelsIn = 0;
    QList<Program> programsIn;
    const QString scanError = scan(cacheFileOf(helper, url), &channelsIn, &programsIn);
    QVERIFY2(scanError.isEmpty(), qPrintable(scanError));
    QVERIFY(!programsIn.isEmpty());

    qint64 windowStart = 0;
    qint64 windowEnd = 0;
    int expected = 0;
    computeWindow(programsIn, &windowStart, &windowEnd, &expected);
    QVERIFY(expected > 0);
    QVERIFY(expected < programsIn.size()); // the window must really filter

    QSignalSpy spy(&helper, &XmltvHelper::slimFinished);
    helper.slim(QStringLiteral("tag-1"), url, windowStart, windowEnd);
    QVERIFY(spy.wait(30000));

    const QList<QVariant> arguments = spy.takeFirst();
    QCOMPARE(arguments.at(0).toString(), QStringLiteral("tag-1"));
    QCOMPARE(arguments.at(1).toInt(), 200);
    const QString message = arguments.at(3).toString();
    QVERIFY2(message.isEmpty(), qPrintable(message));

    const QString slimPath = QUrl(arguments.at(2).toString()).toLocalFile();
    int channelsOut = 0;
    QList<Program> programsOut;
    const QString outScanError = scan(slimPath, &channelsOut, &programsOut);
    QVERIFY2(outScanError.isEmpty(), qPrintable(outScanError));
    QCOMPARE(channelsOut, channelsIn);
    QCOMPARE(programsOut.size(), expected);
    for (const Program &program : programsOut)
        QVERIFY(program.stop > windowStart && program.start < windowEnd);
}

void TstXmltvHelper::slimReusesCachedFileSynchronously()
{
    XmltvHelper helper;
    const QString url = QStringLiteral("https://tests.invalid/reuse.xml");
    stageFixture(helper, url, QStringLiteral("fr-tnt.xml"));

    const qint64 windowStart = 1LL << 40;
    const qint64 windowEnd = windowStart + HOUR;

    QSignalSpy spy(&helper, &XmltvHelper::slimFinished);
    helper.slim(QStringLiteral("first"), url, windowStart, windowEnd);
    QVERIFY(spy.wait(30000));
    const QString firstUrl = spy.takeFirst().at(2).toString();

    // Same window: the file exists and is newer than the cache, so slim()
    // answers synchronously before returning (this is what TvGuide.qml
    // relies on by setting its tag before the call).
    helper.slim(QStringLiteral("second"), url, windowStart, windowEnd);
    QCOMPARE(spy.count(), 1);
    const QList<QVariant> arguments = spy.takeFirst();
    QCOMPARE(arguments.at(0).toString(), QStringLiteral("second"));
    QCOMPARE(arguments.at(1).toInt(), 200);
    QCOMPARE(arguments.at(2).toString(), firstUrl);
}

void TstXmltvHelper::slimRejectsBadRequests()
{
    XmltvHelper helper;
    QSignalSpy spy(&helper, &XmltvHelper::slimFinished);

    // No cache at all.
    helper.slim(QStringLiteral("absent"), QStringLiteral("https://tests.invalid/absent.xml"),
                1LL << 40, (1LL << 40) + HOUR);
    QCOMPARE(spy.count(), 1);
    QCOMPARE(spy.takeFirst().at(1).toInt(), 0);

    // Empty URL.
    helper.slim(QStringLiteral("empty"), QString(), 0, HOUR);
    QCOMPARE(spy.count(), 1);
    QCOMPARE(spy.takeFirst().at(1).toInt(), 0);

    // Window start not before its end.
    const QString url = QStringLiteral("https://tests.invalid/badwindow.xml");
    stageFixture(helper, url, QStringLiteral("fr-tnt.xml"));
    helper.slim(QStringLiteral("window"), url, 5000, 5000);
    QCOMPARE(spy.count(), 1);
    QCOMPARE(spy.takeFirst().at(1).toInt(), 0);
}

void TstXmltvHelper::iconRequestSerializesAndCaches()
{
    IconTestServer server;
    QVERIFY(server.listen());
    server.delayMs = 100;

    XmltvHelper helper;
    QSignalSpy spy(&helper, &XmltvHelper::iconReady);
    const QString urlA = server.url(QStringLiteral("/a.png"));
    const QString urlB = server.url(QStringLiteral("/b.png"));

    QCOMPARE(helper.requestIcon(urlA), QString());
    QCOMPARE(helper.requestIcon(urlB), QString());
    QCOMPARE(helper.requestIcon(urlA), QString()); // already queued
    QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 2, 15000);

    // Two distinct icons, requested sequentially (the delay keeps the first
    // response in flight; a concurrent request would raise maxActive to 2).
    QCOMPARE(server.requests, 2);
    QCOMPARE(server.maxActive, 1);

    QHash<QString, QString> localUrls;
    for (const QList<QVariant> &arguments : spy) {
        QCOMPARE(arguments.size(), 2);
        localUrls.insert(arguments.at(0).toString(), arguments.at(1).toString());
    }
    QVERIFY(localUrls.contains(urlA));
    QVERIFY(localUrls.contains(urlB));
    for (const QString &url : {urlA, urlB}) {
        const QString local = localUrls.value(url);
        QVERIFY(local.startsWith(QStringLiteral("file://")));
        QFile file(QUrl(local).toLocalFile());
        QVERIFY(file.open(QIODevice::ReadOnly));
        QVERIFY(file.readAll().startsWith("\x89PNG\r\n\x1a\n"));
        // Cached for the next rebuild: returned synchronously, no new request.
        QCOMPARE(helper.requestIcon(url), local);
    }
    QCOMPARE(server.requests, 2);
}

void TstXmltvHelper::iconRequestRetriesRateLimit()
{
    IconTestServer server;
    QVERIFY(server.listen());
    server.statuses << 429 << 200;

    XmltvHelper helper;
    QSignalSpy spy(&helper, &XmltvHelper::iconReady);
    const QString url = server.url(QStringLiteral("/retry.png"));
    QCOMPARE(helper.requestIcon(url), QString());
    QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, 15000);

    QCOMPARE(server.requests, 2);
    const QList<QVariant> arguments = spy.takeFirst();
    QCOMPARE(arguments.at(0).toString(), url);
    const QString local = arguments.at(1).toString();
    QVERIFY(local.startsWith(QStringLiteral("file://")));
    QVERIFY(QFileInfo(QUrl(local).toLocalFile()).size() > 8);
}

void TstXmltvHelper::iconRequestRejectsNonHttp()
{
    XmltvHelper helper;
    QSignalSpy spy(&helper, &XmltvHelper::iconReady);
    QCOMPARE(helper.requestIcon(QStringLiteral("file:///etc/passwd")), QString());
    QCOMPARE(helper.requestIcon(QStringLiteral("ftp://example.invalid/icon.png")), QString());
    QCOMPARE(helper.requestIcon(QString()), QString());
    QTest::qWait(100);
    QCOMPARE(spy.count(), 0);
}

QTEST_GUILESS_MAIN(TstXmltvHelper)
#include "tst_xmltvhelper.moc"
