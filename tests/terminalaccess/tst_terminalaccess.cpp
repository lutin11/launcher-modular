#include <QtTest>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include "terminalaccess.h"

class TestTerminalaccess : public QObject {
    Q_OBJECT

private slots:
    void linksWithoutCopying();
    void replacesExistingDestination();
    void refusesMissingSource();
};

void TestTerminalaccess::linksWithoutCopying() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString source = dir.filePath("source.mp3");
    const QString destination = dir.filePath("destination.mp3");

    QFile file(source);
    QVERIFY(file.open(QIODevice::WriteOnly));
    QCOMPARE(file.write("audio"), qint64(5));
    file.close();

    Terminalaccess access;
    QVERIFY(access.linkFile(source, destination));
    QVERIFY(QFile::exists(destination));
    QVERIFY(!QFileInfo(destination).isSymLink());
    QCOMPARE(QFileInfo(destination).size(), qint64(5));

    QFile linked(destination);
    QVERIFY(linked.open(QIODevice::ReadOnly));
    QCOMPARE(linked.readAll(), QByteArray("audio"));
    linked.close();

    QVERIFY(access.removeFile(destination));
    QVERIFY(!QFile::exists(destination));
    QVERIFY(QFile::exists(source));
}

void TestTerminalaccess::replacesExistingDestination() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString source = dir.filePath("source.mp3");
    const QString destination = dir.filePath("destination.mp3");

    QFile sourceFile(source);
    QVERIFY(sourceFile.open(QIODevice::WriteOnly));
    sourceFile.write("new");
    sourceFile.close();
    QFile oldFile(destination);
    QVERIFY(oldFile.open(QIODevice::WriteOnly));
    oldFile.write("old");
    oldFile.close();

    Terminalaccess access;
    QVERIFY(access.linkFile(source, destination));
    QFile linked(destination);
    QVERIFY(linked.open(QIODevice::ReadOnly));
    QCOMPARE(linked.readAll(), QByteArray("new"));
    linked.close();
}

void TestTerminalaccess::refusesMissingSource() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    Terminalaccess access;
    QVERIFY(!access.linkFile(dir.filePath("missing.mp3"),
                             dir.filePath("destination.mp3")));
    QVERIFY(!QFile::exists(dir.filePath("destination.mp3")));
}

QTEST_MAIN(TestTerminalaccess)
#include "tst_terminalaccess.moc"
