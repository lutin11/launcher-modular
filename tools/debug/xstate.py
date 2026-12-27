#!/usr/bin/env python3
"""Change la valeur de _NET_WM_STATE de la fenetre (via XSendEvent).

Le bureau met parfois la fenetre en plein ecran (double clic sur sa barre de
titre), ce qui fausse tous les gestes pilotaux bases sur des coordonnees. Ce
petit outil retire ou ajoute un etat, par exemple :

    python3 tools/debug/xstate.py remove fullscreen
    python3 tools/debug/xstate.py add fullscreen
"""
import ctypes
import ctypes.util
import os
import sys

WID = int(os.environ.get("WIN_ID", "0x01e00016"), 0)
x11 = ctypes.CDLL(ctypes.util.find_library("X11"))
x11.XOpenDisplay.restype = ctypes.c_void_p
_d = x11.XOpenDisplay(None)
if not _d:
    sys.exit("no display")
DPY = ctypes.c_void_p(_d)
C = ctypes


class ClientMessage(C.Structure):
    _fields_ = [("type", C.c_int), ("serial", C.c_ulong), ("send_event", C.c_int),
                ("display", C.c_void_p), ("window", C.c_ulong),
                ("message_type", C.c_ulong), ("format", C.c_int),
                ("pad", C.c_int), ("data", C.c_ulong * 5)]


def atom(name):
    x11.XInternAtom.restype = C.c_ulong
    return x11.XInternAtom(DPY, C.c_char_p(name.encode()), C.c_int(0))


def set_state(mode, name):
    """mode: "add" (1), "remove" (0) ou "toggle" (2)."""
    event = ClientMessage()
    event.type = 33                                  # ClientMessage
    event.send_event = 1
    event.window = WID
    event.message_type = atom("_NET_WM_STATE")
    event.format = 32
    event.data[0] = {"add": 1, "remove": 0, "toggle": 2}[mode]
    event.data[1] = atom("_NET_WM_STATE_" + name.upper())
    event.data[2] = 0
    x11.XSendEvent.argtypes = [C.c_void_p, C.c_ulong, C.c_int, C.c_long, C.c_void_p]
    root = x11.XDefaultRootWindow(DPY) & 0xFFFFFFFF
    mask = (1 << 19) | (1 << 17)                     # SubstructureNotify | StructureNotify
    x11.XSendEvent(DPY, C.c_ulong(root), C.c_int(0), C.c_long(mask), C.byref(event))
    x11.XFlush(DPY)


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("add", "remove", "toggle"):
        sys.exit(__doc__)
    set_state(sys.argv[1], sys.argv[2])
    print("etat %s %s envoye a 0x%x" % (sys.argv[1], sys.argv[2], WID))
