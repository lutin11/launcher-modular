#!/usr/bin/env python3
"""Read and write the QSettings values of the application.

The profile (``~/.clickable/home/.config/launchermodular.lut11/...conf``, the
home "clickable desktop" mounts as /home/phablet) mixes two forms, and these
tools write each one the way Qt 5.15 writes it:

* **scalars as plain text** - ``rssAutoRefresh=true``, ``rssRefreshMinutes=15``,
  ``searchEngine="https://duckduckgo.com/?q="``;
* **lists as ``@Variant`` blocks** - the profile of this application holds one
  block per element, separated by ", " (one block per page), which is what Qt
  produces; a single block carrying a ``QVariantList`` is read just as well
  (verified with a Qt program reading the profile back), and that is what
  ``write_values`` writes: one value, no quoting ambiguity.

A block is the serialised QVariant of ``QDataStream``, in text form:

    page=@Variant(\\0\\0\\0\\b\\0\\0\\0\\x5\\0\\0\\0\\x6\\0u\\0i\\0d...)

* a payload containing a ``"`` is wrapped in double quotes;
* strings are UTF-16BE, prefixed by their length **in bytes**, or by
  ``0xFFFFFFFF`` when null;
* escapes are as short as Qt can make them - ``\\x5`` and not ``\\x05``, ``\\0``
  for NUL, ``\\n`` for a line feed - and a printable hex digit right after a
  ``\\x`` escape is escaped too (``\\x5\\x61`` for 0x05 'a'), or the reader would
  absorb it into the previous escape;
* QColor (type 67) is one byte of spec, four qint16 (alpha, red, green, blue)
  and two more bytes; it is kept verbatim so editing another key cannot corrupt
  a colour.

Commands::

    python3 tools/debug/qsettings_variant.py list
    python3 tools/debug/qsettings_variant.py dump page
    python3 tools/debug/qsettings_variant.py set pages '[{"name": "Home.qml"}]'
    python3 tools/debug/qsettings_variant.py set rssRefreshMinutes 15
    python3 tools/debug/qsettings_variant.py check

``check`` decodes every key and writes it back in memory: that is what makes the
other commands safe to run on a profile you did not create. ``set`` refuses to
write while the launcher runs, because QSettings is kept in memory and rewritten
on exit, which would silently undo the change; a backup of the file is taken
before every write.
"""

import argparse
import json
import os
import re
import struct
import sys
import time

APP = "launchermodular.lut11"
INVALID = "@Invalid()"

# QVariant::Type values used by the settings of this application.
TYPES = {
    1: "bool",
    2: "int",
    4: "float",
    6: "double",
    8: "map",
    9: "list",
    10: "string",
    67: "QColor",
}


def conf_path():
    return os.path.expanduser("~/.clickable/home/.config/%s/%s.conf" % (APP, APP))


# ---------------------------------------------------------------- decoding
class Truncated(Exception):
    pass


class Reader:
    def __init__(self, data, pos=0):
        self.data = data
        self.pos = pos

    def take(self, count):
        if self.pos + count > len(self.data):
            raise Truncated("block ends inside a value")
        chunk = self.data[self.pos:self.pos + count]
        self.pos += count
        return chunk

    def u32(self):
        return struct.unpack(">I", self.take(4))[0]

    def string(self):
        """A QString: byte length then UTF-16BE, or -1 when null."""
        raw = self.take(4)
        length = struct.unpack(">i", raw)[0]
        if length == -1:
            return None
        return self.take(length).decode("utf-16-be")


class Opaque:
    """A QVariant whose payload is kept verbatim (type and bytes).

    Used for the types the tools never edit, QColor today. Keeping the bytes is
    what allows ``check`` and ``set`` to write a key back without corrupting a
    value they do not understand.
    """

    def __init__(self, variant_type, raw):
        self.type = variant_type
        self.raw = raw

    def __eq__(self, other):
        return isinstance(other, Opaque) and (self.type, self.raw) == (other.type, other.raw)

    def __repr__(self):
        name = TYPES.get(self.type, "type %d" % self.type)
        if self.type == 67 and len(self.raw) >= 9:
            alpha, red, green, blue = struct.unpack(">HHHH", self.raw[1:9])
            return "%s(#%02x%02x%02x, a=%d)" % (name, red >> 8, green >> 8,
                                                blue >> 8, alpha >> 8)
        return "%s(%s)" % (name, self.raw.hex())


# Payload size, after the type, of the QColor specs this Qt writes: one byte of
# spec, then the components. Anything else is refused rather than guessed.
QCOLOR_SIZES = {0: 10, 1: 10}


def read_variant(reader):
    """One QVariant (type + payload) at the current position."""
    variant_type = reader.u32()
    if variant_type == 1:
        return reader.take(1) != b"\x00"
    if variant_type == 2:
        return struct.unpack(">i", reader.take(4))[0]
    if variant_type == 4:
        return struct.unpack(">f", reader.take(4))[0]
    if variant_type == 6:
        return struct.unpack(">d", reader.take(8))[0]
    if variant_type == 10:
        return reader.string()
    if variant_type == 8:
        count = reader.u32()
        result = {}
        for _ in range(count):
            key = reader.string()
            result[key] = read_variant(reader)
        return result
    if variant_type == 9:
        count = reader.u32()
        return [read_variant(reader) for _ in range(count)]
    if variant_type == 67:  # QColor
        spec = reader.take(1)[0]
        if spec not in QCOLOR_SIZES:
            raise Truncated("QColor spec %d is not handled by these tools" % spec)
        return Opaque(67, bytes([spec]) + reader.take(QCOLOR_SIZES[spec]))
    raise Truncated("unsupported QVariant type %d" % variant_type)


def decode_unit(payload):
    """The Python value of one @Variant() payload (bytes or str of hex escapes)."""
    data = unescape(payload) if isinstance(payload, str) else payload
    reader = Reader(data)
    value = read_variant(reader)
    if reader.pos != len(data):
        raise Truncated("%d trailing byte(s) after the value" % (len(data) - reader.pos))
    return value


def split_units(text):
    """Split the text of a key into @Variant(...) payloads, quotes included.

    Several blocks are separated by ", ", and a payload containing a double
    quote is wrapped in quotes with its own quotes escaped.

    Parentheses are NOT counted: Qt writes printable bytes as they are, so a
    literal "(" sits in real profiles - the length prefix of a 40-byte string
    (0x28) is one, and a ")" inside a QString comes out as the pair "\\0)" -
    and a counter closes blocks at the wrong parenthesis (measured on the
    demo profile on 2026-12-30: "unbalanced @Variant( at offset 6178" on a
    page= line holding four Today pages). Each ")" is instead a candidate end
    verified by decoding: only a candidate whose bytes form exactly one
    complete value, with no trailing byte, ends the block.
    """
    units = []
    i = 0
    while i < len(text):
        match = re.compile(r"@Variant\(").match(text, i)
        if not match:
            i += 1
            continue
        start = match.end()
        end = None
        j = start
        quoted = False
        while j < len(text):
            char = text[j]
            if char == "\\":
                j += 2
                continue
            if char == '"':
                quoted = not quoted
            elif not quoted and char == ")":
                try:
                    decode_unit(text[start:j])
                except Exception:
                    j += 1
                    continue
                end = j
                break
            j += 1
        if end is None:
            raise Truncated("no @Variant payload decodes after offset %d" % i)
        units.append(text[start:end])
        i = end + 1
    return units


def unescape(text):
    """Turn the ``\\0\\x2a`` text of a block into bytes.

    Qt escapes with the shortest hex sequence it can (``\\x5``, not ``\\x05``) and
    escapes a following printable hex digit (``\\x5\\x61`` for 0x05 'a') so the
    text stays unambiguous; octal escapes (``\\0``, ``\\101``) appear too.
    """
    out = bytearray()
    i = 0
    hexdigits = "0123456789abcdefABCDEF"
    while i < len(text):
        char = text[i]
        if char == "\\":
            nxt = text[i + 1] if i + 1 < len(text) else ""
            if nxt == "x":
                digits = ""
                j = i + 2
                while j < len(text) and len(digits) < 2 and text[j] in hexdigits:
                    digits += text[j]
                    j += 1
                if digits:
                    out.append(int(digits, 16))
                    i = j
                    continue
            if nxt in "01234567":
                digits = ""
                j = i + 1
                while j < len(text) and len(digits) < 3 and text[j] in "01234567":
                    digits += text[j]
                    j += 1
                out.append(int(digits, 8))
                i = j
                continue
            simple = {"a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11,
                      '"': 34, "\\": 92}
            if nxt in simple:
                out.append(simple[nxt])
                i += 2
                continue
        out += char.encode("utf-8")
        i += 1
    return bytes(out)


def escape(data):
    """Inverse of unescape(): the text Qt writes inside @Variant().

    Non printable bytes become ``\\xNN``. A printable hex digit right after such
    an escape is escaped too, exactly like Qt does: without that the reader would
    absorb it into the previous escape (``\\x5`` followed by ``a`` reads 0x5a).
    """
    hexdigits = "0123456789abcdefABCDEF"
    out = []
    after_hex_escape = False
    for byte in data:
        char = chr(byte)
        if byte == 0x5C:
            out.append("\\\\")
            after_hex_escape = False
            continue
        if byte == 0x22:
            out.append("\\x22")
            after_hex_escape = True
            continue
        if not (0x20 <= byte < 0x7F):
            out.append("\\x%02x" % byte)
            after_hex_escape = True
            continue
        if after_hex_escape and char in hexdigits:
            out.append("\\x%02x" % byte)
            after_hex_escape = True
            continue
        out.append(char)
        after_hex_escape = False
    return "".join(out)


def wrap(text):
    """Qt wraps a payload containing a double quote in double quotes."""
    if '"' in text:
        return '"%s"' % text.replace('"', '\\"')
    return text


# ---------------------------------------------------------------- encoding
def encode_variant(value):
    """One QVariant (type + payload) as bytes."""
    if isinstance(value, Opaque):
        return struct.pack(">I", value.type) + value.raw
    if isinstance(value, bool):
        return struct.pack(">IB", 1, 1 if value else 0)
    if isinstance(value, int):
        return struct.pack(">Ii", 2, value)
    if isinstance(value, float):
        return struct.pack(">Id", 6, value)
    if value is None:
        return struct.pack(">Ii", 10, -1)
    if isinstance(value, str):
        raw = value.encode("utf-16-be")
        return struct.pack(">Ii", 10, len(raw)) + raw
    if isinstance(value, dict):
        out = struct.pack(">II", 8, len(value))
        for key, item in value.items():
            raw = key.encode("utf-16-be")
            out += struct.pack(">i", len(raw)) + raw + encode_variant(item)
        return out
    if isinstance(value, (list, tuple)):
        out = struct.pack(">II", 9, len(value))
        for item in value:
            out += encode_variant(item)
        return out
    raise ValueError("cannot store %s in QSettings" % type(value).__name__)


def format_scalar(value):
    """The text Qt writes for a scalar (its own profile uses no @Variant there).

    ``rssAutoRefresh=true``, ``rssRefreshMinutes=15``; a string is written bare,
    and Qt only adds quotes when it must: an empty string, one with a leading or
    trailing space, or one that would look like a group. Reusing that rule keeps
    the profile byte-identical for the keys these tools touch.
    """
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return repr(value)
    if isinstance(value, str):
        needs_quotes = (value == "" or value[0] in " " or value[-1] in " "
                        or (value[0] == "[" and value[-1] == "]"))
        text = escape_string(value)
        return '"%s"' % text if needs_quotes else text
    raise ValueError("not a scalar: %r" % (value,))


def escape_string(text):
    """The escapes Qt uses inside a plain value (``\\n``, ``\\"``, ``\\x01``)."""
    out = []
    for char in text:
        code = ord(char)
        if char == "\\":
            out.append("\\\\")
        elif char == '"':
            out.append("\\\"")
        elif char == "\n":
            out.append("\\n")
        elif char == "\t":
            out.append("\\t")
        elif char == "\r":
            out.append("\\r")
        elif code < 0x20 or code == 0x7F:
            out.append("\\x%02x" % code)
        else:
            out.append(char)
    return "".join(out)


def unescape_string(text):
    """Inverse of escape_string()."""
    out = []
    i = 0
    hexdigits = "0123456789abcdefABCDEF"
    simple = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}
    while i < len(text):
        char = text[i]
        if char == "\\" and i + 1 < len(text):
            nxt = text[i + 1]
            if nxt == "x":
                digits = ""
                j = i + 2
                while j < len(text) and len(digits) < 2 and text[j] in hexdigits:
                    digits += text[j]
                    j += 1
                if digits:
                    out.append(chr(int(digits, 16)))
                    i = j
                    continue
            if nxt in simple:
                out.append(simple[nxt])
                i += 2
                continue
        out.append(char)
        i += 1
    return "".join(out)


def parse_scalar(text):
    """The value Qt reads from a plain (non @Variant) entry."""
    if text in ("true", "false"):
        return text == "true"
    if len(text) >= 2 and text.startswith('"') and text.endswith('"'):
        return unescape_string(text[1:-1])
    try:
        return int(text)
    except ValueError:
        pass
    try:
        return float(text)
    except ValueError:
        return unescape_string(text)


def encode_unit(value):
    return "@Variant(%s)" % wrap(escape(encode_variant(value)))


def encode_value(value):
    """The whole right hand side of a key, in the form Qt itself would write."""
    try:
        return format_scalar(value)
    except ValueError:
        return encode_unit(value)


def decode_value(text):
    """The value Qt reads from the right hand side of a key."""
    if "@Variant" not in text:
        return parse_scalar(text)
    units = split_units(strip_quotes(text))
    values = [decode_unit(unit) for unit in units]
    if len(units) == 1:
        return values[0]
    return values


# ------------------------------------------------------------------- keys
def read_line(text, key):
    """The raw (still escaped) text of a key, or None."""
    match = re.search(r"(?m)^%s=(.*)$" % re.escape(key), text)
    return match.group(1) if match else None


def read_values(conf, key):
    """The value of a key and the form the file gives it.

    Forms: "absent", "plain" (a scalar Qt writes as text: ``true``, ``15``,
    ``"https://..."``), "list" (one @Variant block holding a QVariantList),
    "blocks" (one @Variant block per element, the form this Qt writes for a list
    of maps), "variant" (one @Variant block that is not a list).
    """
    with open(conf, encoding="latin-1") as handle:
        raw = read_line(handle.read(), key)
    if raw is None or raw.startswith(INVALID):
        return None, "absent"
    if "@Variant" not in raw:
        return parse_scalar(raw), "plain"
    units = split_units(strip_quotes(raw))
    values = [decode_unit(unit) for unit in units]
    if len(units) == 1 and isinstance(values[0], list):
        return values[0], "list"
    if len(units) > 1:
        return values, "blocks"
    return values[0], "variant"


def write_values(conf, key, value):
    """Replace a key the way Qt would. The application must be stopped.

    Scalars go back as plain text, lists and maps as one @Variant block holding
    a QVariantList: Qt 5.15 reads that form and it avoids the quoting rules a
    list written as several blocks would need. Returns where the file was kept.
    """
    return replace_line(conf, key, encode_value(value))


def strip_quotes(raw):
    """Undo the double quote wrapping of a payload that contains a quote."""
    if len(raw) >= 2 and raw.startswith('"') and raw.endswith('"'):
        return raw[1:-1].replace('\\"', '"')
    return raw


def replace_line(conf, key, replacement):
    """Replace the text of one key; returns where the previous file was kept."""
    with open(conf, encoding="latin-1", newline="") as handle:
        text = handle.read()
    if read_line(text, key) is None:
        raise ValueError("key %r not present in %s" % (key, conf))
    newline = re.sub(r"(?m)^%s=.*$" % re.escape(key),
                     lambda m: "%s=%s" % (key, replacement), text, count=1)
    backup = "%s.bak-%s" % (conf, time.strftime("%Y%m%d-%H%M%S"))
    with open(backup, "w", encoding="latin-1", newline="") as handle:
        handle.write(text)
    with open(conf, "w", encoding="latin-1", newline="") as handle:
        handle.write(newline)
    return backup


def running_pids():
    """PIDs of the launcher, from /proc (no external command)."""
    pids = []
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open("/proc/%s/comm" % entry) as handle:
                if handle.read().strip() == "launchermodular":
                    pids.append(int(entry))
        except OSError:
            continue
    return pids


def refuse_if_running(force):
    pids = running_pids()
    if pids and not force:
        sys.exit("launchermodular tourne (pid %s): arrete-le, sinon QSettings "
                 "ecrasera ce changement a la sortie, ou ajoute --force"
                 % ", ".join(str(pid) for pid in pids))
    return pids


def summary(value):
    if isinstance(value, dict):
        return "map(%d) %s" % (len(value), json.dumps(value, ensure_ascii=False,
                                                       default=str)[:120])
    if isinstance(value, list):
        return "list(%d)" % len(value)
    return repr(value)


# ------------------------------------------------------------------ shell
def command_list(_args):
    conf = conf_path()
    if not os.path.exists(conf):
        sys.exit("pas de profil ici: %s" % conf)
    with open(conf, encoding="latin-1") as handle:
        for line in handle.read().splitlines():
            if "@Variant" in line or line.startswith(INVALID):
                key = line.split("=", 1)[0]
                raw = line.split("=", 1)[1] if "=" in line else ""
                units = split_units(strip_quotes(raw))
                print("%-28s %d bloc(s)" % (key, len(units)))


def command_dump(args):
    values, form = read_values(conf_path(), args.key)
    print("forme dans le fichier: %s" % form)
    if isinstance(values, list):
        for index, value in enumerate(values):
            print("%3d  %s" % (index, json.dumps(value, ensure_ascii=False)[:200]))
    else:
        print("     %s" % json.dumps(values, ensure_ascii=False)[:400])


def command_set(args):
    conf = conf_path()
    refuse_if_running(args.force)
    try:
        value = json.loads(args.value)
    except ValueError as exc:
        sys.exit("valeur JSON invalide: %s" % exc)
    backup = write_values(conf, args.key, value)
    print("sauvegarde: %s" % backup)
    again, _ = read_values(conf, args.key)
    if again != value:
        sys.exit("ECHEC: relecture differente de ce qui a ete ecrit\n"
                 "attendu: %r\nobtenu: %r" % (value, again))
    print("%s ecrit et relu a l'identique" % args.key)


def command_check(_args):
    """Every key of the profile: does it decode, and survive being written back?

    The invariant is the value, not the text: Qt writes ``\\1`` where these tools
    write ``\\x01``, and quotes a string only when it must. A key whose text the
    tools would write differently is reported as "forme non canonique", which is
    information, not a failure; a key whose value would change is a failure.
    """
    conf = conf_path()
    bad = 0
    with open(conf, encoding="latin-1") as handle:
        lines = handle.read().splitlines()
    for line in lines:
        if "=" not in line or line.startswith("[") or line.startswith("#"):
            continue
        key, raw = line.split("=", 1)
        try:
            values, form = read_values(conf, key)
            written = encode_value(values)
            again = decode_value(written)
        except Truncated as exc:
            bad += 1
            print("%-26s NON DECODE: %s" % (key, exc))
            continue
        if again != values:
            bad += 1
            print("%-26s %s %s -> REECRITURE DIFFERENTE: %s" % (
                key, form, summary(values), summary(again)))
        elif written != raw:
            print("%-26s %s %s  (forme non canonique dans le fichier)" % (
                key, form, summary(values)))
        else:
            print("%-26s %s %s" % (key, form, summary(values)))
    print("%d cle(s) non decodee(s) ou non rejouable(s)" % bad)
    return 1 if bad else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("list", help="les cles @Variant du profil")
    dumper = commands.add_parser("dump", help="lire une cle")
    dumper.add_argument("key")
    setter = commands.add_parser("set", help="ecrire une cle (JSON)")
    setter.add_argument("key")
    setter.add_argument("value")
    setter.add_argument("--force", action="store_true")
    commands.add_parser("check", help="verifier que tout se relit")
    args = parser.parse_args()

    handlers = {"list": command_list, "dump": command_dump,
                "set": command_set, "check": command_check}
    result = handlers[args.command](args)
    sys.exit(result or 0)


if __name__ == "__main__":
    main()
