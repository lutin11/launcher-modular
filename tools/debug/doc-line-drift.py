#!/usr/bin/env python3
"""Re-map the "file:line" citations that adding or removing lines has shifted.

Why this device exists. tools/debug/doc-line-check.sh proves that a cited line
EXISTS; it cannot see that the line no longer says what the document claims. As
soon as a cited file loses or gains lines, every citation written before that
change is shifted by the same amount - and the checker stays green. Deleting the
feed sort (27 December) moved 15 lines out of qml/pages/Rss.qml and 2 out of
qml/Main.qml: 36 documentation citations became wrong without any control
saying so.

  python3 tools/debug/doc-line-drift.py                    # report, changes nothing
  python3 tools/debug/doc-line-drift.py --apply            # fix them
  python3 tools/debug/doc-line-drift.py --base HEAD~1      # another base than HEAD
  python3 tools/debug/doc-line-drift.py qml/pages/Rss.qml  # one cited file only

How a line is found again: the content of the cited line in the base; when that
content is ambiguous ("}", a blank line), the five surrounding lines. A RANGE
("file.qml:706-719") is remapped as a block: the cited block must still be
contiguous, and both endpoints move together - remapping only the first number
produced "TvGuide.qml:722-719" on 27 December, an inverted range that
doc-line-check.sh accepts because both numbers exist. What it will not guess: a
citation whose content is gone (the code was deleted) or still ambiguous - those
are reported, and a human rewrites the sentence.

A citation ALREADY wrong in the base is out of scope, and that is not a small
case: on 27 December, the closed rafraichissement-periodique design cited
"Rss.qml:226-247" for the "minuterie maison", but that block had become
updateFeed() during its own chantier - no comparison between the base and the
working tree can see a mistake both sides share. Only re-deriving from the code,
i.e. the human review, catches it.

Order to keep, because the tool compares the BASE (default: the previous commit)
with the WORKING TREE:

  1. the lot that adds or removes lines in a cited file;
  2. doc-line-drift.py (report), then --apply;
  3. rewrite by hand what it reports as unresolved;
  4. sh tools/debug/doc-line-check.sh;
  5. commit the code and the documents TOGETHER.

Step 5 stays the rule, but step 2 is no longer dangerous when it is repeated: a
citation the base version of the document did not contain was written by hand in
this lot, so its number already points at the working tree, and the tool refuses
to derive it (measured on 28 December: relaunched after a manual pass, it asked
to move TvGuide.qml:108 to :113, i.e. a second time, and 79 citations in all -
the tool reads numbers, not intentions). The test is made on the whole line
holding the citation, not on the bare "file:line" string: the same citation can
already appear elsewhere in the base document for another row, and after a first
--apply the remapped number would then be taken for a base citation and moved a
second time (measured on 28 December: pages/nextcloudfolders/Settings.qml:83 in
the nextcloudUrl row, after moving from :82, collided with the base citation of
that file in the nextcloudUser row, which asked for :84). A citation name also
matches only on a path boundary: "Notes.qml" used to select
"NextcloudNotes.qml", and "Folders.qml" selected "NextcloudFolders.qml",
moving citations of untouched pages (measured on 28 December on both). Citations
listed in tools/debug/doc-line-check.ignore are refused too, with the same
reason as the checker: each one is a written decision, not a drift.

Both refusals are PRINTED, never silent: a citation that stops moving must be
visible, otherwise the tool looks green while doing nothing.
"""
import argparse
import io
import os
import re
import subprocess
import sys

REPO = subprocess.run(
    ["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True,
    cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip() or os.getcwd()
DEFAULT_DOCS = ["docs", "AGENTS.md", "SECU.md", "README.md"]
CITATION = re.compile(r"([\w./-]+\.(?:qml|js|mjs|cpp|h|py|sh|md|yaml|in)):(\d+)(?:-(\d+))?")
SKIP_DIRS = {".git", "build", "po"}
IGNORE = os.path.join("tools", "debug", "doc-line-check.ignore")


def waived():
    """Citations that tools/debug/doc-line-check.sh no longer verifies, each one
    with its written reason. A waived number is a decision, not a drift: the
    drift tool must not silently undo what the checker was told to accept."""
    path = os.path.join(REPO, IGNORE)
    out = set()
    if not os.path.isfile(path):
        return out
    for line in io.open(path, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            out.add(line.split("#")[0].strip())
    return out


def git(*args):
    return subprocess.run(("git",) + args, cwd=REPO, capture_output=True, text=True)


def read_lines(path, ref):
    if ref is None:
        return io.open(os.path.join(REPO, path), encoding="utf-8",
                       errors="replace").read().split("\n")
    out = git("show", "%s:%s" % (ref, path))
    return out.stdout.split("\n") if out.returncode == 0 else None


def context(lines, i):
    return [s for s in lines[max(0, i - 5):i + 6] if s.strip()][:8]


def locate(base_lines, work_lines, num):
    """Current number of the cited line, or (None, reason)."""
    if base_lines is None or num > len(base_lines):
        return None, "outside the base"
    old = base_lines[num - 1]
    if num <= len(work_lines) and work_lines[num - 1] == old:
        return num, "ok"
    hits = [i + 1 for i, line in enumerate(work_lines) if line == old]
    if len(hits) == 1:
        return hits[0], "content"
    want = context(base_lines, num - 1)
    cands = [i + 1 for i in range(len(work_lines))
             if len(want) >= 3 and context(work_lines, i) == want]
    if len(cands) == 1:
        return cands[0], "context"
    return None, ("not found (code deleted?)" if not cands
                  else "ambiguous %s" % cands[:4])


def documents(paths):
    files = []
    for p in paths:
        full = os.path.join(REPO, p)
        if os.path.isdir(full):
            for root, dirs, names in os.walk(full):
                dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
                files += [os.path.relpath(os.path.join(root, n), REPO)
                          for n in names if n.endswith(".md")]
        elif os.path.isfile(full):
            files.append(p)
    return sorted(set(files))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("files", nargs="*",
                    help="cited files to process (default: every file changed since --base)")
    ap.add_argument("--base", default="HEAD")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--docs", nargs="*", default=DEFAULT_DOCS)
    args = ap.parse_args()

    changed = args.files or [f for f in git("diff", "--name-only", args.base).
                             stdout.split("\n") if f.strip()]
    changed = [f for f in changed if os.path.isfile(os.path.join(REPO, f))]
    if not changed:
        print("no cited file changed since %s: nothing to do" % args.base)
        return 0
    print("fichiers cites modifies : %s\n" % ", ".join(changed))

    cache = {}

    def lines_of(path, ref):
        if (path, ref) not in cache:
            cache[(path, ref)] = read_lines(path, ref)
        return cache[(path, ref)]

    remapped, unresolved, touched = 0, [], []
    refuses = []
    skip = waived()
    for doc in documents(args.docs):
        text = io.open(os.path.join(REPO, doc), encoding="utf-8").read()
        base_doc = lines_of(doc, args.base)
        base_lines_set = None if base_doc is None else set(base_doc)
        log = []

        def sub(match):
            nonlocal remapped
            name, num, last = match.group(1), int(match.group(2)), match.group(3)
            cite = match.group(0)
            if cite in skip:
                refuses.append((doc, cite, IGNORE))
                return cite
            # A citation the base document did not contain was written by hand in
            # this lot, so its number already names the working tree: deriving it
            # again would move it a second time. The whole line is compared, not
            # the bare citation: the same file:line may exist in the base document
            # on another row (measured 28 December with nextcloudfolders/Settings),
            # and a remapped line no longer matches its base line either.
            line_start = text.rfind("\n", 0, match.start()) + 1
            line_end = text.find("\n", match.end())
            if line_end == -1:
                line_end = len(text)
            current_line = text[line_start:line_end]
            if base_lines_set is not None and current_line not in base_lines_set:
                refuses.append((doc, cite, "ligne absente de %s" % args.base))
                return cite
            # Match on a path boundary: "Notes.qml" must not select
            # "NextcloudNotes.qml", nor "Folders.qml" select
            # "NextcloudFolders.qml" (measured 28 December).
            targets = [f for f in changed if f == name or f.endswith("/" + name)]
            if not targets:
                return match.group(0)
            if len(targets) > 1:
                unresolved.append((doc, match.group(0), "ambiguous between %s" % targets))
                return match.group(0)
            target = targets[0]
            base_lines = lines_of(target, args.base)
            work_lines = lines_of(target, None)
            if last:  # a range: the whole block must still be contiguous
                if base_lines is None or int(last) > len(base_lines):
                    unresolved.append((doc, match.group(0), "outside the base"))
                    return match.group(0)
                want = base_lines[num - 1:int(last)]
                if work_lines[num - 1:int(last)] == want:
                    return match.group(0)
                hits = [i + 1 for i in range(len(work_lines) - len(want) + 1)
                        if work_lines[i:i + len(want)] == want]
                if len(hits) != 1:
                    unresolved.append((doc, match.group(0),
                                       "block not found (code deleted or changed)"
                                       if not hits else "block ambiguous"))
                    return match.group(0)
                remapped += 1
                entry = "%s:%s-%s -> %d-%d" % (name, num, last, hits[0],
                                               hits[0] + len(want) - 1)
                log.append(entry)
                return "%s:%d-%d" % (name, hits[0], hits[0] + len(want) - 1)
            new, how = locate(base_lines, work_lines, num)
            if new == num:
                return match.group(0)
            if new is None:
                unresolved.append((doc, match.group(0), how))
                return match.group(0)
            remapped += 1
            log.append("%s:%d -> %d (%s)" % (name, num, new, how))
            return "%s:%d" % (name, new)

        newtext = CITATION.sub(sub, text)
        if log and args.apply:
            io.open(os.path.join(REPO, doc), "w", encoding="utf-8").write(newtext)
        for entry in log:
            print("%-56s %s" % (doc, entry))
        if log:
            touched.append(doc)

    print("\nCitations repositionnees : %d, dans %d document(s)"
          % (remapped, len(touched)))
    if refuses:
        print("Citations refusees (leur numero est deja un choix, pas une derive) :")
        for d, cite, why in refuses:
            print("   %s  %s  (%s)" % (d, cite, why))
    if unresolved:
        print("Non resolus - a reecrire a la main (le code cite n'existe plus, "
              "ou reste ambigu) :")
        for d, cite, why in unresolved:
            print("   %s  %s  (%s)" % (d, cite, why))
    if not args.apply:
        print("Mode rapport : aucun fichier modifie. Relancer avec --apply.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
