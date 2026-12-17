#include "xmltvcore.h"

#include <QtTest>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QXmlStreamReader>

// Tests of the pure XMLTV helpers against extracts of real guides
// (see fixtures/README.md): France (xmltvfr, external DTD on its own
// line), USA and Egypt/Arabic (Pluto, inline DTD), Japan (no DTD, single
// line per element). TESTS_FIXTURE_DIR is set by CMake.

namespace {

struct Program
{
    QString channel;
    qint64 start;
    qint64 stop;
};

QByteArray readAll(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return QByteArray();
    return file.readAll();
}

// Independent scan used to build the expectations: channels and programmes
// of a fixture file. Returns an empty string on success, the reader error
// otherwise. Walks tokens directly so that nested elements descend and
// channel/programme subtrees are skipped correctly.
QString scanFixture(const QString &path, int *channels, QList<Program> *programs)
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
            program.channel = reader.attributes().value(QLatin1String("channel")).toString();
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

qint64 utcMs(int year, int month, int day, int hour, int minute, int second = 0)
{
    return QDateTime(QDate(year, month, day), QTime(hour, minute, second),
                     Qt::UTC).toMSecsSinceEpoch();
}

const qint64 HOUR = 3600000LL;

} // namespace

class TstXmltvCore : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();

    void parseTime_data();
    void parseTime();

    void stripDoctype();
    void stripDoctypeKeepsBody();
    void stripDoctypeInternalSubset();
    void stripDoctypeBeyondHeaderUntouched();

    void decompressPlain();
    void decompressGzip();
    void decompressZip();
    void decompressGarbage();
    void decompressTruncatedGzip();

    void filterWindow_data();
    void filterWindow();

private:
    QString fixture(const QString &name) const
    {
        return QStringLiteral(TESTS_FIXTURE_DIR) + QLatin1Char('/') + name;
    }
};

void TstXmltvCore::initTestCase()
{
    QVERIFY(QFileInfo::exists(fixture(QStringLiteral("fr-tnt.xml"))));
    QVERIFY(QFileInfo::exists(fixture(QStringLiteral("fr-tnt.zip"))));
}

void TstXmltvCore::parseTime_data()
{
    QTest::addColumn<QString>("value");
    QTest::addColumn<qint64>("expectedMs");

    QTest::newRow("utc offset") << "20260101000000 +0000" << utcMs(2026, 1, 1, 0, 0);
    QTest::newRow("no offset is utc") << "20260101000000" << utcMs(2026, 1, 1, 0, 0);
    QTest::newRow("positive offset") << "20260101013000 +0100" << utcMs(2026, 1, 1, 0, 30);
    QTest::newRow("negative offset") << "20251231190000 -0500" << utcMs(2026, 1, 1, 0, 0);
    QTest::newRow("no seconds") << "202601010100" << utcMs(2026, 1, 1, 1, 0);
    QTest::newRow("fraction ignored") << "20260101000000.500 +0000" << utcMs(2026, 1, 1, 0, 0);
    QTest::newRow("empty") << QString() << qint64(0);
    QTest::newRow("garbage") << QStringLiteral("bientot") << qint64(0);
    QTest::newRow("too short") << QStringLiteral("202601") << qint64(0);
    QTest::newRow("month 13") << QStringLiteral("20261301000000") << qint64(0);
    QTest::newRow("hour 25") << QStringLiteral("20260101250000") << qint64(0);
}

void TstXmltvCore::parseTime()
{
    QFETCH(QString, value);
    QFETCH(qint64, expectedMs);
    QCOMPARE(XmltvCore::parseXmltvTimeMs(value), expectedMs);
}

void TstXmltvCore::stripDoctype()
{
    const QByteArray xml = "<?xml version=\"1.0\"?>\n"
            "<!DOCTYPE tv SYSTEM \"xmltv.dtd\">\n<tv>\n</tv>\n";
    const QByteArray stripped = XmltvCore::stripExternalDoctype(xml);
    QVERIFY(!stripped.contains("<!DOCTYPE"));
    // The surrounding whitespace is data, only the declaration is removed.
    QCOMPARE(stripped, QByteArray("<?xml version=\"1.0\"?>\n\n<tv>\n</tv>\n"));
}

void TstXmltvCore::stripDoctypeKeepsBody()
{
    // Inline form used by the Pluto guides.
    const QByteArray xml = "<?xml version=\"1.0\"?><!DOCTYPE tv SYSTEM \"xmltv.dtd\">"
            "<tv generator-info-name=\"x\"><channel id=\"a\"><display-name>A</display-name>"
            "</channel></tv>";
    const QByteArray stripped = XmltvCore::stripExternalDoctype(xml);
    QVERIFY(!stripped.contains("<!DOCTYPE"));
    QVERIFY(stripped.contains("<tv generator-info-name=\"x\">"));
    QVERIFY(stripped.endsWith("</tv>"));
}

void TstXmltvCore::stripDoctypeInternalSubset()
{
    // ">" is legal inside an internal subset: the declaration ends at "]>".
    const QByteArray xml = "<?xml version=\"1.0\"?>\n"
            "<!DOCTYPE tv [ <!ENTITY x \"a>b\"> ]>\n<tv/>\n";
    const QByteArray stripped = XmltvCore::stripExternalDoctype(xml);
    QVERIFY(!stripped.contains("<!DOCTYPE"));
    QVERIFY(!stripped.contains("ENTITY"));
    QCOMPARE(stripped, QByteArray("<?xml version=\"1.0\"?>\n\n<tv/>\n"));
}

void TstXmltvCore::stripDoctypeBeyondHeaderUntouched()
{
    // A "<!DOCTYPE" written deep in the body (well past the header window)
    // is data, not a declaration: the input must be returned unchanged.
    QByteArray xml = QByteArray("<tv><programme>")
            + QByteArray(4096, 'x')
            + QByteArray("<!DOCTYPE not-a-declaration></programme></tv>");
    QCOMPARE(XmltvCore::stripExternalDoctype(xml), xml);
}

void TstXmltvCore::decompressPlain()
{
    const QByteArray xml = readAll(fixture(QStringLiteral("fr-tnt.xml")));
    QVERIFY(!xml.isEmpty());
    QString error;
    QCOMPARE(XmltvCore::decompressXml(xml, &error), xml);
    QVERIFY(error.isEmpty());
}

void TstXmltvCore::decompressGzip()
{
    const QByteArray xml = readAll(fixture(QStringLiteral("fr-tnt.xml")));
    const QByteArray gz = readAll(fixture(QStringLiteral("fr-tnt.xml.gz")));
    QVERIFY(!gz.isEmpty());
    QString error;
    QCOMPARE(XmltvCore::decompressXml(gz, &error), xml);
    QVERIFY(error.isEmpty());
}

void TstXmltvCore::decompressZip()
{
    const QByteArray xml = readAll(fixture(QStringLiteral("fr-tnt.xml")));
    const QByteArray zip = readAll(fixture(QStringLiteral("fr-tnt.zip")));
    QVERIFY(!zip.isEmpty());
    QString error;
    QCOMPARE(XmltvCore::decompressXml(zip, &error), xml);
    QVERIFY(error.isEmpty());
}

void TstXmltvCore::decompressGarbage()
{
    QString error;
    QVERIFY(XmltvCore::decompressXml(QByteArray("pas du xml"), &error).isEmpty());
    QVERIFY(!error.isEmpty());
}

void TstXmltvCore::decompressTruncatedGzip()
{
    const QByteArray gz = readAll(fixture(QStringLiteral("fr-tnt.xml.gz")));
    QString error;
    QVERIFY(XmltvCore::decompressXml(gz.left(gz.size() / 2), &error).isEmpty());
    QVERIFY(!error.isEmpty());
}

void TstXmltvCore::filterWindow_data()
{
    QTest::addColumn<QString>("fixture");

    QTest::newRow("fr tnt (dtd own line)") << QStringLiteral("fr-tnt.xml");
    QTest::newRow("us pluto (inline dtd)") << QStringLiteral("us-pluto.xml");
    QTest::newRow("ar pluto (arabic)") << QStringLiteral("ar-pluto.xml");
    QTest::newRow("jp japanterebi (single line)") << QStringLiteral("jp-japanterebi.xml");
}

void TstXmltvCore::filterWindow()
{
    QFETCH(QString, fixture);
    const QString inPath = this->fixture(fixture);

    int channelsIn = 0;
    QList<Program> programsIn;
    const QString scanError = scanFixture(inPath, &channelsIn, &programsIn);
    QVERIFY2(scanError.isEmpty(), qPrintable(fixture + QStringLiteral(": ") + scanError));
    QVERIFY(!programsIn.isEmpty());

    qint64 firstStart = 0;
    for (const Program &program : programsIn) {
        if (program.start > 0 && (firstStart == 0 || program.start < firstStart))
            firstStart = program.start;
    }
    QVERIFY(firstStart > 0);

    // Window in the middle of the extract, so the filter must drop the
    // programmes before it and keep the ones overlapping it.
    const qint64 windowStart = firstStart + 6 * HOUR;
    const qint64 windowEnd = firstStart + 12 * HOUR;
    int expected = 0;
    for (const Program &program : programsIn) {
        if (program.start > 0 && program.stop > program.start
                && program.stop > windowStart && program.start < windowEnd)
            expected++;
    }
    QVERIFY2(expected > 0, qPrintable(fixture + QStringLiteral(": empty fixture")));

    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString outPath = dir.filePath(QStringLiteral("slim.xml"));

    const QPair<bool, QString> result
            = XmltvCore::filterXmlWindow(inPath, outPath, windowStart, windowEnd);
    QVERIFY2(result.first, qPrintable(result.second));
    QVERIFY(result.second.startsWith(QStringLiteral("file://")));

    const QByteArray out = readAll(outPath);
    QVERIFY(!out.isEmpty());
    QVERIFY(!out.contains("<!DOCTYPE"));

    int channelsOut = 0;
    QList<Program> programsOut;
    const QString outScanError = scanFixture(outPath, &channelsOut, &programsOut);
    QVERIFY2(outScanError.isEmpty(), qPrintable(outScanError));
    QCOMPARE(channelsOut, channelsIn);
    QCOMPARE(programsOut.size(), expected);
    for (const Program &program : programsOut)
        QVERIFY(program.stop > windowStart && program.start < windowEnd);
}

QTEST_GUILESS_MAIN(TstXmltvCore)
#include "tst_xmltvcore.moc"
