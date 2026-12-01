#include <QVariant>
#include <QString>
#include <QUrl>
#include <QFileInfo>
#include "mysettings.h"
#include "desktopwallpaper.h"
#include <QDir>
#include <QStandardPaths>

MySettings::MySettings() : _acc() {}

QString MySettings::getBackgroundFile()
{
    QVariant answer = _acc.getUserProperty(
        "org.freedesktop.Accounts.User",
        "BackgroundFile");

    // AccountsService is the reference on Ubuntu Touch / Lomiri. Keep its
    // file as-is, even without a known image suffix: the platform chose it.
    QString filename = answer.toString();
    if (filename.startsWith(QStringLiteral("file://"), Qt::CaseInsensitive)) {
        const QUrl url(filename);
        if (url.isLocalFile())
            filename = url.toLocalFile();
    }
    const QFileInfo accountsFile(filename);
    if (accountsFile.isFile() && accountsFile.isReadable())
        return accountsFile.absoluteFilePath();

    // On a plain desktop AccountsService often has no BackgroundFile property,
    // so fall back to the wallpaper of the running session (KDE, Xfce, LXQt,
    // GNOME, Cinnamon…).
    QString wallpaper = DesktopWallpaper::resolvePath(answer.toString());
    if (!wallpaper.isEmpty())
        return wallpaper;

    wallpaper = DesktopWallpaper::currentWallpaper();
    if (!wallpaper.isEmpty())
        return wallpaper;

    return "../assets/wallpaper.png";
}

void MySettings::setBackgroundFile(const QString &filename)
{
    QUrl backgroundFile(filename);
    if (!backgroundFile.isLocalFile())
		    return;

    _acc.customSetUserProperty("SetBackgroundFile", backgroundFile.path());

    emit(backgroundFileChanged());
}

QString MySettings::getHomeLocation() {
    return QDir::homePath();
}

bool MySettings::isDirectory(const QString &path) const
{
    if (path.isEmpty())
        return false;

    QString expanded = path;
    if (expanded.startsWith(QLatin1Char('~')))
        expanded = QDir::homePath() + expanded.mid(1);
    if (expanded.startsWith(QStringLiteral("file://"), Qt::CaseInsensitive)) {
        const QUrl url(expanded);
        if (url.isLocalFile())
            expanded = url.toLocalFile();
    }
    return QFileInfo(expanded).isDir();
}

QString MySettings::getPicturesLocation() {
    return QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + "/camera.ubports";
}

QString MySettings::getMusicLocation() {
    return QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
}

QString MySettings::getVideoLocation() {
    return QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
}
