#ifndef TERMINALACCESS_H
#define TERMINALACCESS_H

#include <QObject>
#include <QString>
#include <QStringList>
#include <QProcess>

class Terminalaccess: public QObject {
    Q_OBJECT

public:
    Terminalaccess();
    ~Terminalaccess() = default;

    Q_INVOKABLE bool run(const QString &cmdline, bool reset_err = true, bool reset_out = true);
    Q_INVOKABLE void prepare(const QString &cmdline);
    Q_INVOKABLE bool start(bool reset_err = true, bool reset_out = true);
    Q_INVOKABLE QString getNewOutput();
    Q_INVOKABLE QString getNewError();
    Q_INVOKABLE QString outputUntilEnd();
    Q_INVOKABLE bool input(QString input, bool print = true);
    Q_INVOKABLE bool inputLine(QString input, bool print = true);
    Q_INVOKABLE bool copyFile(const QString &source, const QString &destination);
    Q_INVOKABLE bool linkFile(const QString &source, const QString &destination);
    Q_INVOKABLE bool removeFile(const QString &path);
    Q_INVOKABLE bool makePath(const QString &path);
    Q_INVOKABLE int removeFilesWithExtensions(const QString &dirPath, const QStringList &extensions);
    Q_INVOKABLE bool writeBytes(const QString &path, const QByteArray &data);
    Q_INVOKABLE bool fileExists(const QString &path);
    Q_INVOKABLE bool appendLine(const QString &path, const QString &line);
    // Whether a command coming from an untrusted source (a custom icon
    // "terminal:///" action, a settings value) is on the list of commands
    // allowed without developer mode. Checked before the command reaches
    // "sh -c".
    Q_INVOKABLE bool isCommandAllowed(const QString &cmdline);
public slots:
    void fetchOutput();
    void fetchError();
    void procFinished(int, QProcess::ExitStatus);

signals:
    void newOutputAvailable();
    void newOutputLineAvailable();
    void newErrorAvailable();
    void newErrorLineAvailable();
    void needSudoPassword();
    void finished(int exitcode);

protected:
    QProcess _proc;
    QString _cmd;
    QString _output;
    QString _err;
};

#endif
