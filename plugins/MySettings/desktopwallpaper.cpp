#include "desktopwallpaper.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>
#include <QVariantMap>
#include <QXmlStreamReader>

namespace {

// Wallpaper packages (Plasma) keep their images in contents/images; some
// themes also use contents/screenshot.png. Only the first level is needed.
const char *const imageSuffixes[] = {
    "png", "jpg", "jpeg", "webp", "bmp", "svg", "svgz", "tif", "tiff"
};

QStringList candidateImageFiles(const QString &directory)
{
    const QDir dir(directory);
    if (!dir.exists())
        return {};

    QStringList files;
    const QFileInfoList entries = dir.entryInfoList(QDir::Files | QDir::Readable,
                                                    QDir::Name);
    for (const QFileInfo &entry : entries) {
        if (entry.isFile())
            files << entry.absoluteFilePath();
    }
    return files;
}

} // namespace

QString DesktopWallpaper::currentWallpaper()
{
    const QString desktop = desktopName();

    // Plasma is tried first when it is the session, but also as a fallback
    // when the desktop name is unknown: the service presence check is cheap.
    const bool isKde = desktop.contains(QStringLiteral("kde"))
            || desktop.contains(QStringLiteral("plasma"));
    const bool isXfce = desktop.contains(QStringLiteral("xfce"));
    const bool isLxqt = desktop.contains(QStringLiteral("lxqt"))
            || desktop.contains(QStringLiteral("lxde"));
    const bool isGnome = desktop.contains(QStringLiteral("gnome"))
            || desktop.contains(QStringLiteral("unity"))
            || desktop.contains(QStringLiteral("cinnamon"))
            || desktop.contains(QStringLiteral("mate"))
            || desktop.contains(QStringLiteral("budgie"))
            || desktop.contains(QStringLiteral("pantheon"));

    // Only the running session is queried. A machine can keep the settings of
    // several desktops; reading a stale Plasma or GNOME entry when another
    // desktop is in use would select the wrong image.
    QString wallpaper;

    if (isKde || (!isXfce && !isLxqt && !isGnome)) {
        wallpaper = fromKde();
        if (!wallpaper.isEmpty())
            return wallpaper;
    }

    if (isXfce) {
        wallpaper = fromXfce();
        if (!wallpaper.isEmpty())
            return wallpaper;
    } else if (isLxqt) {
        wallpaper = fromLxqt();
        if (!wallpaper.isEmpty())
            return wallpaper;
    } else if (!isKde) {
        wallpaper = fromGSettings(desktop);
        if (!wallpaper.isEmpty())
            return wallpaper;
    }

    return {};
}

QString DesktopWallpaper::desktopName()
{
    QString desktop = qEnvironmentVariable("XDG_CURRENT_DESKTOP");
    if (desktop.isEmpty())
        desktop = qEnvironmentVariable("DESKTOP_SESSION");
    return desktop.toLower();
}

QString DesktopWallpaper::resolvePath(const QString &rawValue)
{
    QString value = rawValue.trimmed();

    // gsettings prints strings with surrounding quotes; some Plasma configs
    // store the same form.
    if (value.size() >= 2
            && ((value.startsWith(QLatin1Char('\'')) && value.endsWith(QLatin1Char('\'')))
                || (value.startsWith(QLatin1Char('"')) && value.endsWith(QLatin1Char('"'))))) {
        value = value.mid(1, value.size() - 2);
    }

    if (value.isEmpty()
            || value.compare(QStringLiteral("null"), Qt::CaseInsensitive) == 0
            || value.compare(QStringLiteral("none"), Qt::CaseInsensitive) == 0
            || value.compare(QStringLiteral("true"), Qt::CaseInsensitive) == 0)
        return {};

    if (value.startsWith(QStringLiteral("file://"), Qt::CaseInsensitive)) {
        const QUrl url(value);
        if (!url.isLocalFile())
            return {};
        value = url.toLocalFile();
    } else if (value.contains(QStringLiteral("://"))) {
        // Slideshow placeholders and remote URLs are not local images.
        return {};
    }

    if (value.startsWith(QLatin1Char('~')))
        value = QDir::homePath() + value.mid(1);

    QFileInfo info(value);
    if (!info.isAbsolute()) {
        // Plasma may store a wallpaper package id instead of a path.
        const QStringList roots = {
            QStringLiteral("/usr/share/wallpapers"),
            QStringLiteral("/usr/share/backgrounds"),
            QDir::homePath() + QStringLiteral("/.local/share/wallpapers")
        };
        for (const QString &root : roots) {
            const QFileInfo candidate(root + QLatin1Char('/') + value);
            if (candidate.isDir()) {
                const QString image = bestImageInDirectory(candidate.absoluteFilePath());
                if (!image.isEmpty())
                    return image;
            }
            if (candidate.isFile() && candidate.isReadable())
                return candidate.absoluteFilePath();
        }
        info = QFileInfo(value);
    }

    if (info.isDir())
        return bestImageInDirectory(info.absoluteFilePath());
    if (info.isFile() && info.isReadable() && isImageFile(info.absoluteFilePath()))
        return info.absoluteFilePath();

    return {};
}

bool DesktopWallpaper::isImageFile(const QString &path)
{
    const QString suffix = QFileInfo(path).suffix().toLower();
    for (const char *candidate : imageSuffixes) {
        if (suffix == QLatin1String(candidate))
            return true;
    }
    return false;
}

QString DesktopWallpaper::bestImageInDirectory(const QString &path)
{
    QStringList directories;
    const QString contentsImages = path + QStringLiteral("/contents/images");
    const QString contents = path + QStringLiteral("/contents");

    if (QFileInfo(contentsImages).isDir())
        directories << contentsImages;
    else if (QFileInfo(contents).isDir())
        directories << contents;
    else
        directories << path;

    QString best;
    qint64 bestArea = -1;
    qint64 bestSize = -1;
    const QRegularExpression resolution(QStringLiteral("(\\d+)\\s*[xX]\\s*(\\d+)"));

    for (const QString &directory : directories) {
        const QStringList files = candidateImageFiles(directory);
        for (const QString &file : files) {
            if (!isImageFile(file))
                continue;

            const QFileInfo info(file);
            qint64 area = -1;
            const QRegularExpressionMatch match = resolution.match(info.completeBaseName());
            if (match.hasMatch()) {
                const qint64 width = match.captured(1).toLongLong();
                const qint64 height = match.captured(2).toLongLong();
                area = width * height;
            }

            if (best.isEmpty()
                    || area > bestArea
                    || (area == bestArea && info.size() > bestSize)) {
                best = info.absoluteFilePath();
                bestArea = area;
                bestSize = info.size();
            }
        }
    }

    return best;
}

QString DesktopWallpaper::fromKde()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected() && bus.interface()
            && bus.interface()->isServiceRegistered(QStringLiteral("org.kde.plasmashell"))) {
        // wallpaper(0) is the primary screen. Screen 1 is tried as a fallback
        // for setups where the first screen has no wallpaper.
        for (uint screen = 0; screen < 2; ++screen) {
            QDBusMessage message = QDBusMessage::createMethodCall(
                        QStringLiteral("org.kde.plasmashell"),
                        QStringLiteral("/PlasmaShell"),
                        QStringLiteral("org.kde.PlasmaShell"),
                        QStringLiteral("wallpaper"));
            message << screen;

            const QDBusMessage reply = bus.call(message, QDBus::Block, 1000);
            if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
                continue;

            const QVariantMap values = qdbus_cast<QVariantMap>(reply.arguments().first());
            QString wallpaper = resolvePath(values.value(QStringLiteral("Image")).toString());
            if (!wallpaper.isEmpty())
                return wallpaper;

            // Slideshow plugins expose their folders instead of one image.
            const QVariant slidePathsValue = values.value(QStringLiteral("SlidePaths"));
            const QStringList slidePaths = slidePathsValue.toStringList();
            for (const QString &slidePath : slidePaths) {
                wallpaper = resolvePath(slidePath);
                if (!wallpaper.isEmpty())
                    return wallpaper;
            }
        }
        return fromKdeConfig();
    }

    // Plasma is not running. Its configuration is still a useful fallback
    // when the session is KDE but plasmashell is temporarily unavailable.
    const QString desktop = desktopName();
    if (desktop.contains(QStringLiteral("kde"))
            || desktop.contains(QStringLiteral("plasma")))
        return fromKdeConfig();

    return {};
}

QString DesktopWallpaper::fromKdeConfig()
{
    const QString configPath = QStandardPaths::writableLocation(
                QStandardPaths::GenericConfigLocation)
            + QStringLiteral("/plasma-org.kde.plasma.desktop-appletsrc");

    QFile file(configPath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};

    // QSettings does not understand Plasma's nested sections such as
    // [Containments][1][Wallpaper][org.kde.image][General]. Read the few lines
    // needed directly, without interpreting the whole file.
    bool inWallpaperSection = false;
    QTextStream stream(&file);
    while (!stream.atEnd()) {
        const QString line = stream.readLine().trimmed();
        if (line.isEmpty() || line.startsWith(QLatin1Char('#'))
                || line.startsWith(QLatin1Char(';')))
            continue;

        if (line.startsWith(QLatin1Char('[')) && line.endsWith(QLatin1Char(']'))) {
            inWallpaperSection = line.contains(QStringLiteral("Wallpaper"))
                    && line.contains(QStringLiteral("org.kde.image"));
            continue;
        }

        if (!inWallpaperSection)
            continue;

        const int equals = line.indexOf(QLatin1Char('='));
        if (equals <= 0)
            continue;
        if (line.left(equals).trimmed() != QLatin1String("Image"))
            continue;

        const QString wallpaper = resolvePath(line.mid(equals + 1).trimmed());
        if (!wallpaper.isEmpty())
            return wallpaper;
    }

    return {};
}

QString DesktopWallpaper::fromXfce()
{
    const QString configPath = QStandardPaths::writableLocation(
                QStandardPaths::GenericConfigLocation)
            + QStringLiteral("/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml");

    QFile file(configPath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};

    QXmlStreamReader xml(&file);
    while (!xml.atEnd()) {
        xml.readNext();
        if (!xml.isStartElement() || xml.name() != QLatin1String("property"))
            continue;

        const QXmlStreamAttributes attributes = xml.attributes();
        const QString name = attributes.value(QLatin1String("name")).toString();
        if (name != QLatin1String("last-image") && name != QLatin1String("image-path"))
            continue;

        const QString wallpaper = resolvePath(
                    attributes.value(QLatin1String("value")).toString());
        if (!wallpaper.isEmpty())
            return wallpaper;
    }
    return {};
}

QString DesktopWallpaper::fromLxqt()
{
    const QString configDir = QStandardPaths::writableLocation(
                QStandardPaths::GenericConfigLocation);
    const QStringList files = {
        configDir + QStringLiteral("/pcmanfm-qt/lxqt/settings.conf"),
        configDir + QStringLiteral("/pcmanfm/LXDE/desktop-items-0.conf"),
        configDir + QStringLiteral("/pcmanfm/LXDE/desktop-items-1.conf")
    };

    for (const QString &file : files) {
        if (!QFileInfo::exists(file))
            continue;

        QSettings settings(file, QSettings::IniFormat);
        const QStringList keys = settings.allKeys();
        for (const QString &key : keys) {
            const QString normalized = key.toLower();
            if (!normalized.endsWith(QStringLiteral("/wallpaper"))
                    && !normalized.endsWith(QStringLiteral("/wallpaperfile")))
                continue;

            const QString wallpaper = resolvePath(settings.value(key).toString());
            if (!wallpaper.isEmpty())
                return wallpaper;
        }
    }
    return {};
}

QString DesktopWallpaper::readGSettings(const QString &schema, const QString &key)
{
    const QString program = QStandardPaths::findExecutable(QStringLiteral("gsettings"));
    if (program.isEmpty())
        return {};

    QProcess process;
    process.start(program, {QStringLiteral("get"), schema, key});
    if (!process.waitForStarted(300))
        return {};
    if (!process.waitForFinished(1200)) {
        process.kill();
        process.waitForFinished(200);
        return {};
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0)
        return {};

    return parseGSettingsValue(QString::fromUtf8(process.readAllStandardOutput()));
}

QString DesktopWallpaper::parseGSettingsValue(const QString &rawValue)
{
    QString value = rawValue.trimmed();
    if (value.isEmpty())
        return {};

    // gsettings can print a typed value ("@s '…'"); keep the value itself.
    if (value.startsWith(QLatin1Char('@'))) {
        const int space = value.indexOf(QLatin1Char(' '));
        if (space > 0)
            value = value.mid(space + 1).trimmed();
    }

    return resolvePath(value);
}

QString DesktopWallpaper::fromGSettings(const QString &desktop)
{
    if (desktop.contains(QStringLiteral("cinnamon")))
        return readGSettings(QStringLiteral("org.cinnamon.desktop.background"),
                             QStringLiteral("picture-uri"));
    if (desktop.contains(QStringLiteral("mate")))
        return readGSettings(QStringLiteral("org.mate.background"),
                             QStringLiteral("picture-filename"));
    if (desktop.contains(QStringLiteral("gnome"))
            || desktop.contains(QStringLiteral("unity"))
            || desktop.contains(QStringLiteral("budgie"))
            || desktop.contains(QStringLiteral("pantheon")))
        return readGSettings(QStringLiteral("org.gnome.desktop.background"),
                             QStringLiteral("picture-uri"));

    // Unknown session: try the common schemas in turn. The first one that
    // yields an existing image wins; missing schemas fail quickly.
    QString wallpaper = readGSettings(QStringLiteral("org.gnome.desktop.background"),
                                      QStringLiteral("picture-uri"));
    if (wallpaper.isEmpty())
        wallpaper = readGSettings(QStringLiteral("org.cinnamon.desktop.background"),
                                  QStringLiteral("picture-uri"));
    if (wallpaper.isEmpty())
        wallpaper = readGSettings(QStringLiteral("org.mate.background"),
                                  QStringLiteral("picture-filename"));
    return wallpaper;
}
