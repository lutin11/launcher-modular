#!/usr/bin/env python3
"""Remet la fenetre du launcher en avant (elle peut etre reducee par le WM).

Une fenetre reduite (map_state != 1 pour elle ou son cadre) ne rend plus rien :
les captures montrent une image figee, ce qui fait croire a un defaut de l'app.
"""
import ctypes as C
import sys
import time

sys.path.insert(0, "/home/david/Documents/workspace/launcher-modular/tools/debug")
import xraw                                          # noqa: E402

X11 = xraw.X11
W = 0x01e00016

X11.XQueryTree.restype = C.c_int
X11.XQueryTree.argtypes = [C.c_void_p, C.c_ulong, C.POINTER(C.c_ulong),
                           C.POINTER(C.c_ulong), C.POINTER(C.c_ulong),
                           C.POINTER(C.c_uint)]
X11.XMapRaised.restype = C.c_int
X11.XMapRaised.argtypes = [C.c_void_p, C.c_ulong]
X11.XRaiseWindow.restype = C.c_int
X11.XRaiseWindow.argtypes = [C.c_void_p, C.c_ulong]
X11.XSetInputFocus.restype = C.c_int
X11.XSetInputFocus.argtypes = [C.c_void_p, C.c_ulong, C.c_int, C.c_ulong]


def parent_of(wid):
    root = C.c_ulong(0)
    parent = C.c_ulong(0)
    child = C.c_ulong(0)
    n = C.c_uint(0)
    X11.XQueryTree(xraw.DPY, C.c_ulong(wid), C.byref(root), C.byref(parent),
                   C.byref(child), C.byref(n))
    X11.XSync(xraw.DPY, C.c_int(False))
    return root.value, parent.value


def raise_all(wid=W):
    """Map puis raise la fenetre et tous ses ancetres jusqu'a la racine."""
    chain = [wid]
    cur = wid
    for _ in range(6):
        root, parent = parent_of(cur)
        if parent in (0, root, cur):
            break
        chain.append(parent)
        cur = parent
    for w in chain:
        X11.XMapRaised(xraw.DPY, C.c_ulong(w))
    X11.XRaiseWindow(xraw.DPY, C.c_ulong(wid))
    X11.XSetInputFocus(xraw.DPY, C.c_ulong(wid), 1, C.c_ulong(0))  # RevertToParent
    X11.XSync(xraw.DPY, C.c_int(False))
    time.sleep(0.5)
    return ["%#x" % w for w in chain]


if __name__ == "__main__":
    print("chaine montee:", raise_all())
