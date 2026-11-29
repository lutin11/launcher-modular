#ifndef DESKTOPWALLPAPER_H
#define DESKTOPWALLPAPER_H

#include <QString>

// Reads the wallpaper of the running desktop session, for the desktop
// packages (.deb, AppImage, RPM). AccountsService remains the reference on
// Ubuntu Touch; this class is only a fallback for machines where it does not
// provide BackgroundFile.
//
// Supported sources:
//  - KDE Plasma 5/6: org.kde.plasmashell D-Bus, then the Plasma configuration;
//  - Xfce: xfce4-desktop.xml;
//  - LXQt/LXDE: pcmanfm-qt/pcmanfm configuration;
//  - GNOME, Cinnamon, MATE and derived sessions: gsettings.
//
// The returned value is always an absolute path to an existing image, or an
// empty string. No shell is used; gsettings is called directly with fixed
// arguments and a short timeout.
class DesktopWallpaper
{
public:
    // Wallpaper of the current session, or an empty string.
    static QString currentWallpaper();

    // Converts a configured value (path, file:// URL, Plasma package
    // directory) to an existing image file. Returns an empty string when the
    // value is not a readable image.
    static QString resolvePath(const QString &value);

private:
    static QString desktopName();
    static QString fromKde();
    static QString fromKdeConfig();
    static QString fromXfce();
    static QString fromLxqt();
    static QString fromGSettings(const QString &desktop);
    static QString readGSettings(const QString &schema, const QString &key);
    static QString parseGSettingsValue(const QString &rawValue);
    static QString bestImageInDirectory(const QString &path);
    static bool isImageFile(const QString &path);
};

#endif // DESKTOPWALLPAPER_H
