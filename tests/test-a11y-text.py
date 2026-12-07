#!/usr/bin/env python3
"""Every text the shell draws says what it is to accessibility.

Qt publishes a Text only when it has a role, so one left bare is missing from
the tree: a screen reader skips it and on-screen search cannot find it. Each
raw Text, TextInput and TextEdit under src/ declares an Accessible property:
a role and name of its own, or `Accessible.ignored` where what holds it
speaks for it (a button named by its label, a bar module's ClickArea.shows).
Text that is only words reaches for PopupText, which does this already."""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
OPEN = re.compile(r"^\s*(Text|TextInput|TextEdit)\s*\{")


def blocks(lines):
    """Each raw text element: its line and its own body, nested items left out."""
    for start, line in enumerate(lines):
        if not OPEN.match(line):
            continue
        depth, own = 0, []
        for line in lines[start:]:
            if depth == 1:
                own.append(line)
            depth += line.count("{") - line.count("}")
            if depth <= 0:
                break
        yield start + 1, own


def main():
    bare = []
    for path in sorted((ROOT / "src").rglob("*.qml")):
        lines = path.read_text().split("\n")
        for number, own in blocks(lines):
            if not any("Accessible." in line for line in own):
                bare.append(f"{path.relative_to(ROOT)}:{number}")
    if bare:
        print("FAIL: text with no Accessible role or owner:\n  " + "\n  ".join(bare))
        return 1
    print("PASS: every raw text declares how it is spoken")
    return 0


if __name__ == "__main__":
    sys.exit(main())
