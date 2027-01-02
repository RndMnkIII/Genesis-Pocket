#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Package this core, with its bitstreams, as a ZIP for the Pocket's SD card.

  package_core.py --dist DIR --bits DIR --url URL --out FILE.zip

DIR of --dist is the repository's own Cores/, Platforms/ and Assets/ tree (no ROMs);
--bits holds every bitstream core.json names, already bit-reversed (the build scripts
write them so). All of them must be there.

The package is the original core with these changes: same author, short name, icon and
core.json, so it is what the original repository would release, and on a card it takes
the original's place. ANALOGIZER_BUILD.txt says which build it is.

With --fork it is a core of its own, installed beside the original: author RndMnkIII,
short name with _Analogizer, in Cores/ and in Assets/<platform>/, released today. That
identity is set only here, so the repository keeps upstream's metadata.
"""
import argparse
import datetime
import hashlib
import json
import sys
import zipfile
from pathlib import Path

AUTHOR, SUFFIX = "RndMnkIII", "_Analogizer"
HERE = Path(__file__).parent
FORBIDDEN = (".rom", ".sof", ".sav", ".zip", ".7z", ".rbf", ".md", ".gen")


def fail(msg):
    print("::error::" + msg)
    sys.exit(1)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for o in ("--dist", "--bits", "--url", "--out"):
        ap.add_argument(o, required=True)
    ap.add_argument("--fork", action="store_true", help="RndMnkIII's own core, not the original's")
    a = ap.parse_args()
    dist, bits, out = Path(a.dist), Path(a.bits), Path(a.out)

    cores = sorted((dist / "Cores").glob("*/core.json"))
    if len(cores) != 1:
        fail(f"expected one core under {dist}/Cores, found {len(cores)}")
    old_id = cores[0].parent.name
    core = json.loads(cores[0].read_text())
    md = core["core"]["metadata"]
    original = f'{md["author"]}.{md["shortname"]} {md["version"]} ({md["url"]})'
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    if a.fork:
        md["author"], md["shortname"] = AUTHOR, md["shortname"] + SUFFIX
        md["url"], md["date_release"] = a.url, today
    new_id = f'{md["author"]}.{md["shortname"]}'
    if len(md["shortname"]) > 31 or len(a.url) > 63:
        fail("shortname or url too long for core.json")

    entries = {}
    for f in sorted(dist.rglob("*")):
        if f.name == ".keep":           # its folder belongs on the card, empty
            entries["/".join(f.relative_to(dist).parts[:-1]) + "/"] = b""
            continue
        if not f.is_file() or f.name == ".DS_Store" or f.name.endswith(".rbf_r"):
            continue
        parts = list(f.relative_to(dist).parts)
        if parts[0] == "Cores" and parts[1] == old_id:
            parts[1] = new_id
        elif parts[0] == "Assets" and len(parts) > 3 and parts[2] == old_id:
            parts[2] = new_id
        name = "/".join(parts)
        if name.lower().endswith(FORBIDDEN):
            fail(f"forbidden entry: {name}")
        entries[name] = f.read_bytes()

    cdir = f"Cores/{new_id}/"
    if a.fork:
        entries[cdir + "core.json"] = (json.dumps(core, indent=4, ensure_ascii=False) + "\n").encode()
        entries[cdir + "icon.bin"] = (HERE / "icon_RndMnkIII.bin").read_bytes()
    for c in core["core"]["cores"]:
        # an artifact keeps the core's folder above the file
        f = next(iter(sorted(bits.rglob(c["filename"]))), None)
        if f is None:
            fail(f"missing bitstream {c['filename']}")
        b = f.read_bytes()
        if not 256 * 1024 < len(b) < 8 * 1024 * 1024:
            fail(f"{c['filename']}: odd size, {len(b)} bytes")
        entries[cdir + c["filename"]] = b
    for n in ("LICENSE", "THIRD-PARTY.md", "Analogizer.md", "Analogizer.es.md"):
        if Path(n).is_file():
            entries[n] = Path(n).read_bytes()
    entries["ANALOGIZER_BUILD.txt"] = (
        f"{new_id} {md['version']} with more for the Analogizer, packaged {today}\n"
        f"Based on {original} by Frazilpop\nSource: {a.url}\n\n"
        "No game data is included. Settings: Assets/analogizer/common/analogizer.bin,\n"
        "made with Analogizer Toolbox.\n").encode()
    entries["SHA256SUMS.txt"] = "".join(
        f"{hashlib.sha256(b).hexdigest()}  {n}\n" for n, b in sorted(entries.items())
        if not n.endswith("/")).encode()

    out.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out, "x", zipfile.ZIP_DEFLATED) as z:
        for n in sorted(entries):
            z.writestr(n, entries[n])
    print(f"{out}: {new_id} {md['version']}, {len(entries)} files")


if __name__ == "__main__":
    main()
