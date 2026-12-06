#!/usr/bin/env python3
"""Put a custom icon tile in the desktop profile (repro of the AppHandler crash).

A custom icon is a tile of the Home page defined by a name, an icon file and an
action string, stored in the ``customIcon`` key of the profile. Some of the
crashes reported by the maintainer only appear with one, and typing the dialog
by hand is slow; this writes the tile directly.

    python3 tools/debug/seed-customicon.py seed
    python3 tools/debug/seed-customicon.py list
    python3 tools/debug/seed-customicon.py clear

``seed`` replaces the tiles with one test tile: the action is a harmless
``terminal:///echo`` unless another is given, so nothing destructive runs when
the tile is pressed.

The application must be stopped, or QSettings overwrites the file when it
exits. The profile edited by default is the one "clickable desktop" mounts as
/home/phablet; pass --conf for another one.
"""
import argparse
import os
import shutil
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import qsettings_variant as qv  # noqa: E402

DEFAULT_TILE = {
    "name": "CrashTest",
    "icon": "/usr/share/icons/Adwaita/16x16/apps/system-file-manager.png",
    "action": "terminal:///echo bonjour",
}


def application_is_running():
    try:
        result = subprocess.run(["pgrep", "-x", "launchermodular"],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        return False
    return result.returncode == 0


def conf_path(explicit):
    return explicit or qv.conf_path()


def read_tiles(conf):
    value, _ = qv.read_values(conf, "customIcon")
    if value is None:
        return []
    if isinstance(value, dict):
        return [value]
    return list(value)


def write_tiles(conf, tiles):
    print("sauvegarde:", qv.write_values(conf, "customIcon", tiles))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("action", choices=("list", "seed", "clear"))
    parser.add_argument("--conf", default=None, help="profile to edit")
    parser.add_argument("--name", default=DEFAULT_TILE["name"])
    parser.add_argument("--icon", default=DEFAULT_TILE["icon"], help="icon file")
    parser.add_argument("--action-url", dest="action_url",
                        default=DEFAULT_TILE["action"],
                        help="what the tile does when pressed")
    parser.add_argument("--force", action="store_true",
                        help="write even if the application is running")
    arguments = parser.parse_args()
    conf = conf_path(arguments.conf)

    if not os.path.exists(conf):
        sys.exit("no such file: %s" % conf)

    tiles = read_tiles(conf)

    if arguments.action == "list":
        if not tiles:
            print("(aucune icone perso)")
        for index, tile in enumerate(tiles):
            print("%2d  %-14s %-60s %s" % (index, tile.get("name"), tile.get("icon"),
                                           tile.get("action")))
        return

    # Reading is always safe; writing while the application runs is not.
    if application_is_running() and not arguments.force:
        sys.exit("launchermodular tourne: arrete-le (sinon QSettings ecrasera ce "
                 "changement a la sortie) ou ajoute --force")

    if arguments.action == "clear":
        write_tiles(conf, [])
        print("%d icone(s) retiree(s)" % len(tiles))
        return

    tile = dict(DEFAULT_TILE, name=arguments.name, icon=arguments.icon,
                action=arguments.action_url)
    write_tiles(conf, [tile])
    print("icone %r ecrite (relire: %s)" % (tile["name"], read_tiles(conf)))


if __name__ == "__main__":
    main()
