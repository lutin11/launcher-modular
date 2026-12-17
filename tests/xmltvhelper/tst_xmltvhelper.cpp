#include "xmltvhelper.h"
#include "xmltvcore.h"

#include <QtTest>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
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

QTEST_GUILESS_MAIN(TstXmltvHelper)
#include "tst_xmltvhelper.moc"
