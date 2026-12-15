# M8.5 copy pass: every visible public string, diffed against the voice specimen.
#
# Layer-2 style check (O43 spirit): the specimen mock
# (design-refs/mocks/copy-specimen.html) is the primary source of the voice.
# This tool:
#   A. extracts every visible text node from the BUILT pages (dist/*.html),
#   B. auto-classifies a chunk as SPECIMEN when it appears verbatim in the
#      specimen's own text (parsed from the mock, not from memory),
#   C. otherwise requires the chunk in an explicit ledger: PROPOSAL (assistant
#      prose; every set ratified by owner, latest 2026-12-15), LABEL (ui labels,
#      table headers, button names),
#      or a MECHANICAL regex (numbers, addresses, skeletons, status lines),
#   D. checks every DYNAMIC template (strings the browser injects at runtime)
#      literally exists in its named source file, so runtime voice is ledged
#      too, not just static HTML,
#   E. checks every entry the code tags SPECIMEN (explicit list) really is
#      verbatim specimen text (mistag guard).
# Success per S13: "OK!" and zero unplanned chunks.
import html
import json
import re
import sys
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIST = ROOT / "app" / "dist"
SPECIMEN = ROOT / "design-refs" / "mocks" / "copy-specimen.html"

SKIP_TAGS = {"script", "style", "svg", "title"}  # non-void only: meta/link never
# emit an end tag, so counting them would latch the skipper open forever
# (pass-1 bug: every page came back with zero chunks).


def norm(s):
    return re.sub(r"\s+", " ", html.unescape(s)).strip()


class TextGrab(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.skip = 0
        self.chunks = []

    def handle_starttag(self, tag, attrs):
        if tag in SKIP_TAGS:
            self.skip += 1

    def handle_endtag(self, tag):
        if tag in SKIP_TAGS and self.skip:
            self.skip -= 1

    def handle_data(self, data):
        if self.skip:
            return
        t = norm(data)
        if t:
            self.chunks.append(t)


def grab(path):
    p = TextGrab()
    p.feed(Path(path).read_text(encoding="utf-8"))
    return p.chunks


specimen_text = norm(" ".join(grab(SPECIMEN)))

from copy_ledger import PROPOSAL, LABEL, MECHANICAL, DYNAMIC, SPECIMEN_TAGGED  # noqa: E402

PAGES = ["index.html", "bank/index.html", "watcher/index.html", "about/index.html"]

mech = [re.compile(m) for m in MECHANICAL]
ledger_prop = {norm(s) for s in PROPOSAL}
ledger_label = {norm(s) for s in LABEL}
ledger_spec = {norm(s) for s in SPECIMEN_TAGGED}

unplanned = []
counts = {}
for page in PAGES:
    f = DIST / page
    if not f.exists():
        print("MISSING PAGE:", page)
        unplanned.append(page)
        continue
    chunks = grab(f)
    counts[page] = len(chunks)
    for c in chunks:
        if c in ledger_prop or c in ledger_label or c in ledger_spec:
            continue
        if c in specimen_text:
            continue  # auto: verbatim specimen voice
        if any(m.search(c) for m in mech):
            continue
        unplanned.append((page, c))

mistags = [s for s in ledger_spec if norm(s) not in specimen_text]

stale = []
for template, src in DYNAMIC:
    path = ROOT / "app" / src
    if not path.exists() or norm(template) not in norm(path.read_text(encoding="utf-8")):
        stale.append((template, src))

print("page chunk counts:", json.dumps(counts))
print("specimen text length:", len(specimen_text))
if unplanned:
    print("UNPLANNED PUBLIC STRINGS:")
    for u in unplanned:
        print("  ", u)
if mistags:
    print("MISTAGGED SPECIMEN ENTRIES (not verbatim in the specimen):")
    for m in mistags:
        print("  ", m)
if stale:
    print("STALE DYNAMIC LEDGER ENTRIES (template not found in source):")
    for s in stale:
        print("  ", s)
if not unplanned and not mistags and not stale:
    print("copy pass: every visible string is specimen-verbatim, ledged, or mechanical")
    print("OK!")
    sys.exit(0)
print("FAILURES:", len(unplanned) + len(mistags) + len(stale))
sys.exit(1)
