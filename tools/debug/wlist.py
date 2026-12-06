#!/usr/bin/env python3
"""List the X11 windows of the session and find the application's WIN_ID.

Replaces ``xprop -root _NET_CLIENT_LIST`` + a manual ``xprop -id`` for each
window: one call, with the class, the title and the size of every managed
window, and the ``export`` line the other tools (xact.py, xgrab.py) expect.

    export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth
    python3 tools/debug/wlist.py                # every window
    python3 tools/debug/wlist.py launcher       # only the matching ones

The id changes at every launch, so run this after starting the app. Only
libX11 through ctypes, like the other tools here.
"""
import ctypes
import ctypes.util
import os
import sys

x11 = ctypes.CDLL(ctypes.util.find_library("X11"))
x11.XOpenDisplay.restype = ctypes.c_void_p
display = x11.XOpenDisplay(None)  # None: use $DISPLAY
if not display:
    sys.exit("no display (export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth)")
DPY = ctypes.c_void_p(display)

x11.XDefaultRootWindow.restype = ctypes.c_ulong
x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
root = x11.XDefaultRootWindow(display)

x11.XInternAtom.restype = ctypes.c_ulong
x11.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]


def property_values(win, atom_name, element_type):
    """A window property as a list of elements, or None when absent."""
    raw = ctypes.POINTER(element_type)()
    actual_type = ctypes.c_ulong()
    fmt = ctypes.c_int()
    count = ctypes.c_ulong()
    after = ctypes.c_ulong()
    atom = x11.XInternAtom(display, atom_name, 0)
    x11.XGetWindowProperty.argtypes = [
        ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_long, ctypes.c_long,
        ctypes.c_int, ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_ulong),
        ctypes.POINTER(ctypes.POINTER(element_type))]
    result = x11.XGetWindowProperty(
        display, win, atom, 0, 4096, 0, 0,
        ctypes.byref(actual_type), ctypes.byref(fmt),
        ctypes.byref(count), ctypes.byref(after), ctypes.byref(raw))
    if result != 0 or not raw:
        return None
    return [raw[i] for i in range(count.value)]


def text_property(win, atom_name):
    raw = property_values(win, atom_name, ctypes.c_ubyte)
    if not raw:
        return ""
    return bytes(bytearray(raw)).decode("utf-8", "replace").rstrip("\0")


class WindowAttributes(ctypes.Structure):
    """XWindowAttributes, same layout as the verified one in xgrab.py."""
    _fields_ = [("x", ctypes.c_int), ("y", ctypes.c_int),
                ("width", ctypes.c_int), ("height", ctypes.c_int),
                ("border_width", ctypes.c_int), ("depth", ctypes.c_int),
                ("visual", ctypes.c_void_p), ("root", ctypes.c_ulong),
                ("class", ctypes.c_int), ("bit_gravity", ctypes.c_int),
                ("win_gravity", ctypes.c_int), ("backing_store", ctypes.c_int),
                ("backing_planes", ctypes.c_ulong), ("backing_pixel", ctypes.c_ulong),
                ("save_under", ctypes.c_int), ("colormap", ctypes.c_ulong),
                ("map_installed", ctypes.c_int), ("map_state", ctypes.c_int),
                ("all_event_masks", ctypes.c_long), ("your_event_mask", ctypes.c_long),
                ("do_not_propagate_mask", ctypes.c_short),
                ("override_redirect", ctypes.c_int), ("pad", ctypes.c_int)]


x11.XGetWindowAttributes.argtypes = [ctypes.c_void_p, ctypes.c_ulong,
                                     ctypes.POINTER(WindowAttributes)]
MAP_STATE = {0: "unmapped", 1: "unviewable", 2: "viewable"}

windows = property_values(root, b"_NET_CLIENT_LIST", ctypes.c_ulong) or []
if not windows:
    sys.exit("_NET_CLIENT_LIST vide : le gestionnaire de fenetres n'expose rien")

wanted = sys.argv[1].lower() if len(sys.argv) > 1 else None
shown = 0
for win in windows:
    attributes = WindowAttributes()
    x11.XGetWindowAttributes(display, win, ctypes.byref(attributes))
    # WM_CLASS is two NUL separated strings: the instance, then the class.
    klass = text_property(win, b"WM_CLASS").replace("\0", "/").strip("/")
    title = text_property(win, b"WM_NAME")
    line = "0x%08x  %-10s %4dx%-4d  class=%-28s title=%s" % (
        win, MAP_STATE.get(attributes.map_state, attributes.map_state),
        attributes.width, attributes.height, klass or "?", title or "?")
    if wanted and wanted not in line.lower():
        continue
    shown += 1
    print(line)

if not shown:
    print("aucune fenetre ne contient %r (%d au total)" % (wanted, len(windows)))
elif shown == 1:
    print("export WIN_ID=0x%08x" % win)

# Xlib segfaults when the library is unloaded with a display still open (the
# same at the end of xgrab.py); closing it, then leaving by os._exit, keeps a
# clean exit code for scripts that chain on this tool.
x11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
x11.XSync(DPY, ctypes.c_int(False))
x11.XCloseDisplay(DPY)
# os._exit skips the buffers: flush first or nothing of the above is printed.
sys.stdout.flush()
os._exit(0)
