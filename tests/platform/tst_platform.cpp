#include <QtTest>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include "platform.h"

class TestPlatform : public QObject {
    Q_OBJECT

private slots:
    void detectsXmlListModelModule();
    void reportsMissingXmlListModelModule();
};

void TestPlatform::detectsXmlListModelModule() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString moduleDir = dir.filePath("QtQuick/XmlListModel");
    QVERIFY(QDir().mkpath(moduleDir));
    QFile qmldir(moduleDir + "/qmldir");
    QVERIFY(qmldir.open(QIODevice::WriteOnly));
    qmldir.write("module QtQuick.XmlListModel\n");
    qmldir.close();

    Platform::setImportPaths(QStringList() << dir.path());
    Platform platform;
    QVERIFY(platform.hasXmlListModelModule());
    QVERIFY(platform.diagnostics().contains("QtQuick.XmlListModel: 1"));
}

void TestPlatform::reportsMissingXmlListModelModule() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    Platform::setImportPaths(QStringList() << dir.path());
    Platform platform;
    QVERIFY(!platform.hasXmlListModelModule());
    QVERIFY(platform.diagnostics().contains("QtQuick.XmlListModel: 0"));
}

QTEST_GUILESS_MAIN(TestPlatform)
#include "tst_platform.moc"
