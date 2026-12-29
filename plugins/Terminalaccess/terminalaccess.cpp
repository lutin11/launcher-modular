#include <QDebug>
#include <QFile>
#include <QDir>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QtGlobal>
#ifdef Q_OS_UNIX
#include <unistd.h>
#endif
#include "terminalaccess.h"

namespace {
// Detailed traces (command lines, outputs, stderr) help during development but
// must not end up in the logs of a release build: they can contain sudo
// commands entered through custom icons. Enable them with a debug build or by
// setting LAUNCHERMODULAR_DEBUG=1.
bool verboseLogs()
{
#ifdef QT_DEBUG
    return true;
#else
    static const bool enabled = qEnvironmentVariableIsSet("LAUNCHERMODULAR_DEBUG");
    return enabled;
#endif
}

// Binaries a custom icon may run through "terminal:///" without developer
// mode. Deliberately small: the icon actions are persisted in the settings and
// can come from an imported collection, so they are treated as untrusted.
// Anything else needs developer mode (or an internal, trusted call site).
const QStringList &allowedCommandBinaries()
{
    static const QStringList binaries = {
        QStringLiteral("reboot"), QStringLiteral("poweroff"), QStringLiteral("halt"),
        QStringLiteral("shutdown"), QStringLiteral("sync"), QStringLiteral("uptime"),
        QStringLiteral("date"), QStringLiteral("df"), QStringLiteral("free"),
        QStringLiteral("ls"), QStringLiteral("echo"), QStringLiteral("hostname"),
        QStringLiteral("uname")
    };
    return binaries;
}
} // namespace

Terminalaccess::Terminalaccess() : _proc(), _cmd(), _output(), _err() {
    // The sudo prompt matched in fetchError() is the English one. Forcing the
    // C locale on the children makes sudo (and the other commands) answer in
    // English on every distribution and every user locale, which also keeps
    // the prompt working for accounts other than "phablet".
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    _proc.setProcessEnvironment(env);

    connect(&_proc,  SIGNAL(readyReadStandardOutput()), this, SLOT(fetchOutput()));
    connect(&_proc,  SIGNAL(readyReadStandardError()), this, SLOT(fetchError()));
    connect(&_proc,  SIGNAL(finished(int, QProcess::ExitStatus)), this, SLOT(procFinished(int, QProcess::ExitStatus)));
}

bool Terminalaccess::run(const QString &cmdline, bool reset_err, bool reset_out) {
    if (verboseLogs())
        qDebug() << "Running : " << cmdline;
    prepare(cmdline);
    return start(reset_err, reset_out);
}
void Terminalaccess::prepare(const QString &cmdline) {
    _cmd = cmdline;
}
bool Terminalaccess::start(bool reset_err, bool reset_out) {
    _proc.kill();
    _proc.waitForFinished(5000);
    if(reset_err) {
        if (verboseLogs())
            qDebug() << "Process fail to start :" << _proc.readAllStandardError() << _err;
        _err.clear();
    }
    if(reset_out) {
        _output.clear();
    }
    _proc.start("sh", QStringList() << "-c" << _cmd);
    if(!_proc.waitForStarted(5000)) {
        qWarning() << "Process fail to start :" << _cmd;
        return false;
    }
    return true;
}
QString Terminalaccess::outputUntilEnd() {
    if (!_proc.waitForFinished()) {
        qWarning() << "ERROR RUNNING " << _cmd <<" : " << _proc.errorString();
        if (verboseLogs())
            qDebug() << _proc.readAllStandardError() << _err;
        return getNewOutput();
    }
    else {
        if (verboseLogs())
            qDebug() << _proc.readAllStandardError();
        QString ret = getNewOutput()+_proc.readAll();
        if (verboseLogs())
            qDebug() << "CMD RETURN : " << ret;
        return ret;
    }
}
QString Terminalaccess::getNewOutput() {
    QString newoutput = _output;
    _output = "";
    return newoutput;
}
QString Terminalaccess::getNewError() {
    QString newerror = _err;
    _err = "";
    return newerror;
}
void Terminalaccess::fetchError() {
    QString newerr=QString::fromLocal8Bit(_proc.readAllStandardError());
    // The English sudo prompt, forced by LC_ALL=C above. Matched as a pattern
    // so that any account name works, not just "phablet".
    static const QRegularExpression sudoPrompt(
        QStringLiteral("\\[sudo\\] password for [^:]*:"),
        QRegularExpression::CaseInsensitiveOption);
    if (sudoPrompt.match(newerr).hasMatch()) {
        emit needSudoPassword();
    }
    _err+=newerr;
    if (verboseLogs())
        qDebug() << "SLOT ERR : " << _err;
    if(newerr.contains("\n")){
        emit(newErrorLineAvailable());
    } else {
        emit newErrorAvailable();
    }
}
void Terminalaccess::fetchOutput() {
    QString newout = QString::fromLocal8Bit(_proc.readAllStandardOutput());
    _output+=newout;
    if (verboseLogs())
        qDebug() << "SLOT READ : " << _output;
    if(newout.contains("\n")){
        emit(newOutputLineAvailable());
    } else {
        emit(newOutputAvailable());
    }

}
bool Terminalaccess::input(QString newinput, bool printDebug) {
    //if(printDebug)
    //    qDebug() << "SLOT WRITE : " << newinput;
    if(_proc.write(newinput.toLocal8Bit())) {
    		return true;
    }
    return false;
}
bool Terminalaccess::inputLine(QString newinput, bool printDebug) {
    return input(newinput+"\n", printDebug);
}
void Terminalaccess::procFinished(int exitcode, QProcess::ExitStatus es) {
    if (verboseLogs())
        qDebug() << "FINISHED" << exitcode;
    emit(finished(exitcode));
}

bool Terminalaccess::copyFile(const QString &source, const QString &destination) {
    // QFile::copy() échoue si le fichier de destination existe déjà
    if (QFile::exists(destination)) {
        QFile::remove(destination);
    }
    bool ok = QFile::copy(source, destination);
    if (!ok) {
        qDebug() << "copyFile failed:" << source << "->" << destination;
    }
    return ok;
}

bool Terminalaccess::linkFile(const QString &source, const QString &destination) {
    if (QFile::exists(destination) && !QFile::remove(destination))
        return false;
#ifdef Q_OS_UNIX
    const QByteArray sourcePath = QFile::encodeName(source);
    const QByteArray destinationPath = QFile::encodeName(destination);
    return ::link(sourcePath.constData(), destinationPath.constData()) == 0;
#else
    return false;
#endif
}

bool Terminalaccess::removeFile(const QString &path) {
    if (path.isEmpty() || !QFile::exists(path)) {
        return true; // rien à faire, ce n'est pas un échec
    }
    bool ok = QFile::remove(path);
    if (!ok) {
        qDebug() << "removeFile failed:" << path;
    }
    return ok;
}

bool Terminalaccess::makePath(const QString &path) {
    bool ok = QDir().mkpath(path);
    if (!ok) {
        qDebug() << "makePath failed:" << path;
    }
    return ok;
}

bool Terminalaccess::writeBytes(const QString &path, const QByteArray &data) {
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        qDebug() << "writeBytes failed to open:" << path;
        return false;
    }
    qint64 written = file.write(data);
    file.close();
    if (written != data.size()) {
        qDebug() << "writeBytes incomplete write:" << path << written << "/" << data.size();
        return false;
    }
    return true;
}

int Terminalaccess::removeFilesWithExtensions(const QString &dirPath, const QStringList &extensions) {
    QDir dir(dirPath);
    if (!dir.exists()) return 0;

    QStringList filters;
    for (const QString &ext : extensions) {
        filters << ("*." + ext);
    }

    QStringList files = dir.entryList(filters, QDir::Files);
    int removed = 0;
    for (const QString &file : files) {
        if (dir.remove(file)) {
            removed++;
        } else {
            qWarning() << "removeFilesWithExtensions failed for:" << file;
        }
    }
    return removed;
}

bool Terminalaccess::fileExists(const QString &path) {
    return !path.isEmpty() && QFile::exists(path);
}

bool Terminalaccess::appendLine(const QString &path, const QString &line) {
    QFile file(path);
    if (!file.open(QIODevice::Append | QIODevice::Text)) {
        qWarning() << "appendLine failed to open:" << path;
        return false;
    }
    file.write(line.toUtf8() + "\n");
    file.close();
    return true;
}

bool Terminalaccess::isCommandAllowed(const QString &cmdline) {
    QString cmd = cmdline.trimmed();

    // A "sudo" prefix, with or without options (Home.qml rewrites "sudo " to
    // "sudo -S "): only the command behind it is judged here.
    static const QRegularExpression sudoPrefix(QStringLiteral("^sudo(?:\\s+-[A-Za-z]+)*\\s+"));
    cmd.remove(sudoPrefix);

    // Shell operators, expansions, quotes and redirections are refused: the
    // command must be a single simple invocation, never a script.
    static const QRegularExpression unsafeChars(QStringLiteral("[;|&`$<>(){}*?!'\"\\\\\r\n]"));
    if (unsafeChars.match(cmd).hasMatch())
        return false;

#if QT_VERSION >= QT_VERSION_CHECK(5, 14, 0)
    // Qt::SplitBehavior since Qt 5.14; QString::SkipEmptyParts is deprecated
    // there but remains the only spelling available on the 20.04 target.
    const QStringList tokens = cmd.simplified().split(QLatin1Char(' '), Qt::SkipEmptyParts);
#else
    const QStringList tokens = cmd.simplified().split(QLatin1Char(' '), QString::SkipEmptyParts);
#endif
    if (tokens.isEmpty())
        return false;

    // An absolute path is accepted, but it is the file name that must be on
    // the list ("/sbin/reboot" is "reboot", "/sbin/rm -rf /" is not).
    const QString binary = tokens.first().section(QLatin1Char('/'), -1);
    return allowedCommandBinaries().contains(binary);
}
