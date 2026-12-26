#!/usr/bin/env python3
# SPDX-License-Identifier: LGPL-3.0-or-later
"""Pixel comparison of the Marble file views with a reference build of a file manager, on a private headless mutter.

  file-view-shots.py HARNESS REFERENCE_PREFIX OURS_PREFIX OUT [--only NAME ...]

HARNESS holds shoot.py and seed.py. OURS_PREFIX has bin/com.oculusdesktop.files running tests/file-view-example.
Writes OUT/<scheme>/{reference,ours}/<state>.png (the 808×600 view), OUT/<scheme>-<state>.png (reference, ours,
difference) for states that differ, and OUT/report.md.
"""
import argparse
import os
import shutil
import sys
import time

from PIL import Image, ImageChops

VIEW = (332, 140, 1140, 740)
FOLDER, FILE, NOTES = (535, 200), (535, 390), (945, 390)


def states():
    zoom = {0: ["ctrl+minus"], 1: [], 2: ["ctrl+plus"], 3: ["ctrl+plus"] * 2, 4: ["ctrl+plus"] * 3, 5: ["ctrl+plus"] * 4}
    for level, keys in zoom.items():
        steps = [("key", k) for k in keys]
        yield "zoom%d" % level, {"steps": steps}
        yield "zoom%d-all" % level, {"steps": steps + [("key", "ctrl+a")]}
    yield "selected", {"steps": [("click",) + FILE]}
    yield "selected-away", {"steps": [("click",) + FILE, ("move", 1270, 790)]}
    yield "hover", {"steps": [("move",) + NOTES, ("move", FILE[0] + 3, FILE[1]), ("move",) + FILE]}
    yield "hover-folder", {"steps": [("move",) + NOTES, ("move",) + FOLDER]}
    yield "hidden", {"steps": [("key", "ctrl+h")]}
    yield "cut", {"steps": [("click",) + FILE, ("key", "ctrl+x"), ("key", "escape"), ("move", 1270, 790)],
                  "extra": "--cut=Itinerary.txt"}
    yield "keyboard", {"steps": [("key", "right"), ("key", "down")]}
    yield "shift-range", {"steps": [("click",) + FILE, ("key", "shift+right", "shift+right"), ("move", 1270, 790)]}
    yield "rename", {"steps": [("click",) + FILE, ("key", "f2")]}
    yield "rubberband", {"steps": [("band", (700, 650), (400, 330))]}
    yield "pictures", {"path": "Pictures"}
    yield "pictures-zoom3", {"path": "Pictures", "steps": [("key", "ctrl+plus"), ("key", "ctrl+plus")]}
    yield "rtl", {"steps": [("key", "ctrl+a")], "rtl": True}


# Rows of the list start under its header; rows of a column at the top
def row(n, header=25):
    return 140 + header + 38 * n + 19


def rows_states(view):
    head = 25 if view == "list" else 0
    name = 415 if view == "list" else 400
    folder, travel, file = (name, row(1, head)), (name, row(2, head)), (name, row(6, head))
    empty_space = (560 if view == "columns" else 700, 700)
    away = ("move", 1270, 790)
    levels = {"list": 5, "columns": 4}[view]
    for level in range(levels):
        keys = ["ctrl+minus"] * (2 - level) if level < 2 else ["ctrl+plus"] * (level - 2)
        yield "zoom%d" % level, {"steps": [("key", k) for k in keys]}
    yield "selected", {"steps": [("click",) + file]}
    yield "selected-away", {"steps": [("click",) + file, away]}
    yield "multiple", {"steps": [("key", "ctrl+a"), away]}
    yield "hover", {"steps": [("move",) + file]}
    yield "hover-folder", {"steps": [("move",) + folder]}
    yield "hidden", {"steps": [("key", "ctrl+h")]}
    yield "cut", {"steps": [("click",) + file, ("key", "ctrl+x"), ("key", "escape"), away],
                  "extra": "--cut=Itinerary.txt"}
    yield "shift-range", {"steps": [("click",) + file, ("key", "shift+down", "shift+down"), away]}
    yield "rename", {"steps": [("click",) + file, ("key", "f2"), away]}
    yield "rubberband", {"steps": [("band", empty_space, (name - 20, row(5, head)))]}
    yield "pictures", {"path": "Pictures"}
    yield "rtl", {"steps": [("key", "ctrl+a")], "rtl": True}
    if view == "list":
        triangle = 332 + 8
        yield "expanded", {"steps": [("click", triangle, row(2)), ("click", triangle + 15, row(3)), away]}
        yield "expanded-empty", {"steps": [("click", triangle, row(0)), away]}
        yield "sort-name-up", {"steps": [("click", 500, 152), away]}
        yield "sort-size", {"steps": [("click", 847, 152), away]}
    else:
        yield "open-folder", {"steps": [("click",) + travel, away]}
        yield "open-two", {"steps": [("click",) + travel, ("click", name + 277, row(0, 0)), away]}
        yield "open-empty", {"steps": [("click", name, row(0, 0)), away]}
        yield "open-file", {"steps": [("click",) + file, away]}


def all_states(views):
    for view in views:
        if view == "grid":
            for name, state in states():
                yield view, name, state
        else:
            for name, state in rows_states(view):
                state["view"] = {"list": "list", "columns": "miller_columns"}[view]
                yield view, view + "-" + name, state


def serve(options):
    sys.path.insert(0, options.harness)
    import shoot
    import gi
    gi.require_version("Gst", "1.0")
    import tempfile

    runtime = tempfile.mkdtemp(dir=shoot.RUN)
    screen = shoot.Screen(runtime)
    scheme = options.scheme
    try:
        for view, name, state in all_states(options.views):
            if options.only and name not in options.only:
                continue
            for who, prefix in (("reference", options.reference), ("ours", options.ours)):
                # A Hebrew interface cannot be asked of the reference here
                if state.get("rtl") and who == "reference":
                    continue
                os.environ["EXTRA"] = ("--view=%s " % view) + state.get("extra", "")
                if state.get("rtl"):
                    os.environ["RTL"] = "1"
                else:
                    os.environ.pop("RTL", None)
                app = shoot.launch(screen, os.path.abspath(prefix), scheme, state)
                time.sleep(2)
                screen.settle(1.0, 10)
                screen.move(1270, 790)
                for step in state.get("steps", []):
                    if step[0] == "click":
                        screen.click(*step[1:])
                    elif step[0] == "move":
                        screen.move(*step[1:])
                    elif step[0] == "key":
                        for combo in step[1:]:
                            screen.key(combo)
                            screen.settle(0.3, 3)
                    elif step[0] == "band":
                        (x, y), (x2, y2) = step[1], step[2]
                        screen.move(x, y)
                        screen.session("NotifyPointerButton", "(ib)", (0x110, True))
                        for i in range(1, 9):
                            screen.move(x + (x2 - x) * i / 8, y + (y2 - y) * i / 8)
                    screen.settle(0.4, 4)
                folder = "%s/%s/%s" % (options.out, scheme, who)
                os.makedirs(folder, exist_ok=True)
                screen.shot("%s/%s.png" % (folder, name))
                if any(s[0] == "band" for s in state.get("steps", [])):
                    screen.session("NotifyPointerButton", "(ib)", (0x110, False))
                Image.open("%s/%s.png" % (folder, name)).crop(VIEW).save("%s/%s.png" % (folder, name))
                if app.poll() is not None:
                    print("exited:", who, name)
                app.terminate()
                app.wait(10)
                screen.settle(0.5, 3)
            print(scheme, name, flush=True)
    finally:
        screen.stop()


# The reference's own "N selected" note, which is not part of the view
NOTE = (580, 560, 808, 600)


def report(out):
    rows = []
    for scheme in ("light", "dark"):
        folder = "%s/%s/ours" % (out, scheme)
        if not os.path.isdir(folder):
            continue
        for file in sorted(os.listdir(folder)):
            ref = "%s/%s/reference/%s" % (out, scheme, file)
            if not os.path.exists(ref):
                continue
            a, b = Image.open(ref).convert("RGB"), Image.open(folder + "/" + file).convert("RGB")
            if any(part in file for part in ("all", "rubberband", "shift", "keyboard", "rename", "selected", "multiple",
                                            "open-")):
                a.paste(b.crop(NOTE), NOTE)
            r, g, bl = ImageChops.difference(a, b).split()
            worst = ImageChops.lighter(ImageChops.lighter(r, g), bl)
            histogram = worst.histogram()
            any_count, big = sum(histogram[1:]), sum(histogram[25:])
            sheet_path = "%s/%s-%s" % (out, scheme, file)
            rows.append("| %s | %s | %d | %d | %s |" % (scheme, file[:-4], any_count, big, worst.getbbox()))
            if any_count:
                marked = Image.blend(b, Image.new("RGB", b.size, "white"), 0.6)
                marked.paste((230, 0, 40), mask=worst.point(lambda v: 255 if v > 4 else 0))
                sheet = Image.new("RGB", (a.width * 3 + 16, a.height), (255, 0, 255))
                for i, image in enumerate((a, b, marked)):
                    sheet.paste(image, (i * (a.width + 8), 0))
                sheet.save(sheet_path)
    with open(out + "/report.md", "w") as f:
        f.write("| Scheme | State | Pixels differing | By more than 24 | Box |\n|---|---|---|---|---|\n")
        f.write("\n".join(rows) + "\n")
    print(open(out + "/report.md").read())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("harness", "reference", "ours", "out"):
        parser.add_argument(name)
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--views", nargs="*", default=["grid", "list", "columns"])
    parser.add_argument("--schemes", nargs="*", default=["light", "dark"])
    parser.add_argument("--scheme", help=argparse.SUPPRESS)
    options = parser.parse_args()
    options.harness, options.out = os.path.abspath(options.harness), os.path.abspath(options.out)
    if options.scheme:
        serve(options)
        return
    sys.path.insert(0, options.harness)
    import shoot
    import subprocess
    for scheme in options.schemes:
        shutil.rmtree(shoot.RUN, ignore_errors=True)
        os.makedirs(shoot.RUN)
        with open(shoot.RUN + "/session.conf", "w") as f:
            f.write(shoot.BUS_CONF)
        subprocess.run(["dbus-run-session", "--config-file=" + shoot.RUN + "/session.conf", "--", sys.executable,
                        os.path.abspath(__file__), "--scheme", scheme] + sys.argv[1:], check=True)
    report(options.out)


if __name__ == "__main__":
    main()
