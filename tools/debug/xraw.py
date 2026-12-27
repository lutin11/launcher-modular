#!/usr/bin/env python3
"""Entrees XTEST brutes (ctypes) pour le launcher desktop.

Utile quand python-xlib (xact.py) se plante en BadWindow a cause d'un
pointeuraccroche a une fenetre detruite. Coordonnees racine (root).
"""
import ctypes as C
import subprocess
import sys
import time

X11 = C.CDLL("libX11.so.6")
XT = C.CDLL("libXtst.so.6")
X11.XOpenDisplay.restype = C.c_void_p
X11.XOpenDisplay.argtypes = [C.c_char_p]
X11.XRootWindow.restype = C.c_ulong
X11.XRootWindow.argtypes = [C.c_void_p, C.c_int]
X11.XWarpPointer.restype = C.c_int
X11.XWarpPointer.argtypes = [C.c_void_p, C.c_ulong, C.c_ulong,
                             C.c_int, C.c_int, C.c_int, C.c_int, C.c_int, C.c_int]
X11.XSync.restype = C.c_int
X11.XSync.argtypes = [C.c_void_p, C.c_int]
XT.XTestFakeMotionEvent.restype = C.c_int
XT.XTestFakeMotionEvent.argtypes = [C.c_void_p, C.c_int, C.c_int, C.c_int, C.c_ulong]
XT.XTestFakeButtonEvent.restype = C.c_int
XT.XTestFakeButtonEvent.argtypes = [C.c_void_p, C.c_uint, C.c_int, C.c_ulong]
XT.XTestFakeKeyEvent.restype = C.c_int
XT.XTestFakeKeyEvent.argtypes = [C.c_void_p, C.c_uint, C.c_int, C.c_ulong]

DPY = X11.XOpenDisplay(b":1")
ROOT = X11.XRootWindow(DPY, 0)


def sync():
    X11.XSync(DPY, False)


def move(x, y):
    """move en coordonnees ROOT.

    Sous Xwayland, XTestFakeMotionEvent n'est pas toujours transmis ; la
    warp pointer Xlib (XWarpPointer vers la racine) l'est. On combine les
    deux puis on emet le bouton via XTEST.
    """
    X11.XWarpPointer.restype = C.c_int
    X11.XWarpPointer.argtypes = [C.c_void_p, C.c_ulong, C.c_ulong,
                                 C.c_int, C.c_int, C.c_int, C.c_int,
                                 C.c_int, C.c_int]
    X11.XRootWindow.restype = C.c_ulong
    X11.XRootWindow.argtypes = [C.c_void_p, C.c_int]
    root = X11.XRootWindow(DPY, 0)
    X11.XWarpPointer(DPY, 0, C.c_ulong(root), 0, 0, 0, 0, C.c_int(x), C.c_int(y))
    sync()
    XT.XTestFakeMotionEvent(DPY, -1, x, y, 0)
    sync()


def win_offset(win_id):
    """Offset root d'une fenetre (coord content -> coord root)."""
    X11.XTranslateCoordinates.restype = C.c_int
    X11.XTranslateCoordinates.argtypes = [C.c_void_p, C.c_ulong, C.c_ulong,
                                          C.c_int, C.c_int,
                                          C.POINTER(C.c_int), C.POINTER(C.c_int),
                                          C.POINTER(C.c_bool)]
    X11.XRootWindow.restype = C.c_ulong
    X11.XRootWindow.argtypes = [C.c_void_p, C.c_int]
    root = X11.XRootWindow(DPY, 0)
    xo, yo = C.c_int(0), C.c_int(0)
    real = C.c_bool(False)
    X11.XTranslateCoordinates(DPY, C.c_ulong(win_id), C.c_ulong(root),
                              0, 0, C.byref(xo), C.byref(yo), C.byref(real))
    sync()
    return xo.value, yo.value


WIN = 0x01e00016
OFF = (0, 0)


def refresh_offset(win=None):
    global OFF
    OFF = win_offset(win or WIN)
    return OFF


def move_c(x, y, win=None):
    """move en coordonnees CONTENU de fenetre."""
    ox, oy = win_offset(win or WIN) if OFF == (0, 0) else OFF
    move(x + ox, y + oy)


def press(x=None, y=None):
    if x is not None:
        move(x, y)
        time.sleep(0.2)
    XT.XTestFakeButtonEvent(DPY, 1, True, 0)
    sync()


def release():
    XT.XTestFakeButtonEvent(DPY, 1, False, 0)
    sync()


def click(x, y, pause=0.5, content=True):
    (move_c if content else move)(x, y)
    time.sleep(0.2)
    press()
    time.sleep(0.09)
    release()
    time.sleep(pause)


def dblclick(x, y, pause=0.5, content=True):
    (move_c if content else move)(x, y)
    time.sleep(0.2)
    for _ in range(2):
        press()
        time.sleep(0.06)
        release()
        time.sleep(0.07)
    time.sleep(pause)


def swipe(x1, y1, x2, y2, steps=20, pause=1.0, content=True):
    ox, oy = OFF if content else (0, 0)
    move(x1 + ox, y1 + oy)
    time.sleep(0.2)
    press()
    for i in range(1, steps + 1):
        move(x1 + (x2 - x1) * i // steps + ox, y1 + (y2 - y1) * i // steps + oy)
        time.sleep(0.02)
    release()
    time.sleep(pause)


def cap(name, win="0x01e00016"):
    out = "/home/david/tmp/opencode/%s.png" % name
    # xgrab peut segvader a la fermeture tout en ayant sauvegarde l'image :
    # on se fie a l'existence du fichier.
    subprocess.run(["python3", "/home/david/Documents/workspace/launcher-modular/"
                    "tools/debug/xgrab.py", win, out])
    return out


def orange(win="0x01e00016"):
    p = cap("_probe_orange", win)
    from PIL import Image
    px = Image.open(p).convert("RGB").load()
    best, cnt = "?", 0
    for cx, label in ((145, "Home"), (187, "Calendar"), (228, "Music"),
                      (269, "Rss"), (310, "Todo")):
        o = sum(1 for x in range(cx - 11, cx + 11) for y in range(726, 748)
                if px[x, y][0] > 170 and px[x, y][2] < 110)
        if o > cnt:
            cnt, best = o, label
    return best if cnt > 15 else "?"


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "help"
    if cmd == "move":
        move(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == "click":
        click(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == "dbl":
        dblclick(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == "swipe":
        swipe(*(int(v) for v in sys.argv[2:6]))
    elif cmd == "orange":
        print(orange())
    else:
        print("usage: xraw.py move|click|dbl X Y | swipe X1 Y1 X2 Y2 | orange")
