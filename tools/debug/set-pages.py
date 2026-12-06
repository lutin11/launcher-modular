#!/usr/bin/env python3
"""Add, remove or list the pages of the desktop profile.

Handy to test a page that is not in the default configuration (a personal page
dropped in ~/.launchermodular/pages/, the RSS page, several copies of a page to
check what page churn does), without driving the "Manage pages" dialog by hand.

    python3 tools/debug/set-pages.py list
    python3 tools/debug/set-pages.py add Rss.qml
    python3 tools/debug/set-pages.py add TutorialPage.qml --directory "$HOME/.clickable/home/.launchermodular/pages/"
    python3 tools/debug/set-pages.py remove Rss.qml --all
    python3 tools/debug/set-pages.py only Home.qml

The application must be stopped: Qt.labs.Settings writes the whole file when
the app exits and would erase the change. A backup of the file is kept next to
it before writing. The desktop profile lives in the home mounted by
"clickable desktop" (~/.clickable/home), not in the real home: pass --conf if
yours is elsewhere.
"""
import argparse
import os
import shutil
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import qsettings_variant as qv  # noqa: E402

BUILT_IN_DIRECTORY = "pages/"


def new_uid():
    """Same shape as launchermodular.newPageUid(): "p" + time in base 36 + random."""
    digits = "0123456789abcdefghijklmnopqrstuvwxyz"

    def base36(value, width=0):
        out = ""
        while value:
            value, rest = divmod(value, 36)
            out = digits[rest] + out
        return out.rjust(width, "0") or "0"

    return "p" + base36(int(time.time() * 1000)) + base36(int(time.time() * 7919) % 1679616, 3)


def application_is_running():
    try:
        out = subprocess.run(["pgrep", "-x", "launchermodular"],
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        return False
    return out.returncode == 0


def conf_path(explicit):
    return explicit or qv.conf_path()


def load(conf):
    """The configured pages, as a list of maps, whatever form the file holds."""
    value, _ = qv.read_values(conf, "page")
    if value is None:
        return []
    if isinstance(value, dict):
        return [value]
    return list(value)


def assert_round_trip(conf):
    """Refuse a file whose values we cannot write back unchanged.

    A QSettings written by another Qt may escape or quote differently; editing it
    with the wrong rules would corrupt every list of the profile, not just the
    pages. Reading the key and reading back what the tools would write must give
    the same value.
    """
    with open(conf, encoding="latin-1") as handle:
        text = handle.read()
    raw = qv.read_line(text, "page")
    if raw is None:
        sys.exit("aucune cle page= dans %s\n(createz-la en demarrant clickable desktop "
                 "une fois, avec HOME=/home/phablet)" % conf)
    if raw.startswith(qv.INVALID):
        return
    try:
        pages = qv.decode_value(raw)
        again = qv.decode_value(qv.encode_value(pages))
    except qv.Truncated as error:
        sys.exit("%s\nformat de %s non compris, fichier laisse intact" % (error, conf))
    if again != pages:
        sys.exit("le format de page= dans %s n'est pas rejouable a l'identique\n"
                 "(autre version de Qt ?) : fichier laisse intact" % conf)


def save(conf, pages):
    backup = qv.write_values(conf, "page", pages)
    print("sauvegarde:", backup)
    check = load(conf)
    if [page.get("name") for page in check] != [page.get("name") for page in pages]:
        sys.exit("la relecture ne correspond pas, restaurez %s" % backup)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--conf", default=None, help="desktop .conf to edit")
    parser.add_argument("--force", action="store_true",
                        help="write even if the application is running")
    action = parser.add_subparsers(dest="action", required=True)

    action.add_parser("list", help="print the configured pages")

    add = action.add_parser("add", help="append a page")
    add.add_argument("name", help="page file, e.g. Rss.qml")
    add.add_argument("--directory", default=BUILT_IN_DIRECTORY,
                     help='"pages/" for a built-in page, a full path for a personal one')
    add.add_argument("--icon", default="", help="icon path, relative to qml/")

    remove = action.add_parser("remove", help="remove page(s) by file name")
    remove.add_argument("name")
    remove.add_argument("--all", action="store_true", help="remove every copy")

    only = action.add_parser("only", help="keep only the given file names")
    only.add_argument("names", nargs="+")

    arguments = parser.parse_args()
    conf = conf_path(arguments.conf)

    if not os.path.exists(conf):
        sys.exit("no such file: %s\n(create it by starting clickable desktop once)" % conf)

    pages = load(conf)

    if arguments.action == "list":
        if not pages:
            print("(aucune page)")
        for index, page in enumerate(pages):
            print("%2d  %-24s %-50s %s" % (index, page.get("name"),
                                           page.get("directory"), page.get("uid")))
        return

    # Writing while the application runs is useless: Qt.labs.Settings rewrites
    # the file when the app exits. Reading is always safe.
    if application_is_running() and not arguments.force:
        sys.exit("launchermodular tourne: arrete-le (sinon QSettings ecrasera ce "
                 "changement a la sortie) ou ajoute --force")

    assert_round_trip(conf)

    if arguments.action == "add":
        pages = pages + [{
            "uid": new_uid(),
            "name": arguments.name,
            "icon": arguments.icon,
            "directory": arguments.directory,
            "data": {},
        }]
    elif arguments.action == "remove":
        kept = []
        removed = 0
        for page in pages:
            if page.get("name") == arguments.name and (arguments.all or removed == 0):
                removed += 1
                continue
            kept.append(page)
        if not removed:
            print("%s: pas dans la liste" % arguments.name)
            return
        pages = kept
    elif arguments.action == "only":
        wanted = set(arguments.names)
        pages = [page for page in pages if page.get("name") in wanted]

    save(conf, pages)
    print("pages:", [page.get("name") for page in pages])


if __name__ == "__main__":
    main()
