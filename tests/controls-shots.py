#!/usr/bin/env python3
# SPDX-License-Identifier: LGPL-3.0-or-later
"""Pixel comparison of the places sidebar and the tab bar with screenshots of a file manager, on a private headless
mutter.

  controls-shots.py HARNESS REFERENCE_SHOTS OURS_PREFIX OUT [--only NAME ...]

HARNESS holds shoot.py and seed.py. REFERENCE_SHOTS holds 1280×800 screenshots of the reference's 1000×680 window.
OURS_PREFIX has bin/com.oculusdesktop.files running tests/controls-example. Writes OUT/ours/<state>.png,
OUT/<state>-<part>.png (reference, ours, difference) and OUT/report.md.
"""
import argparse
import os
import shutil
import subprocess
import sys
import time

from PIL import Image, ImageChops

PARTS = {"sidebar": (140, 105, 332, 740), "tabs": (332, 105, 1140, 142)}
AWAY = ("move", 1270, 790)
CUSTOM = "--custom --rename=%s"

# name: (reference, scheme, arguments, steps, parts)
STATES = {
    "base": ("base", "light", "", [], "sidebar tabs"),
    "dark": ("dark", "dark", "", [("move", 200, 200)], "sidebar tabs"),
    "hover-row": ("hover-row", "light", "", [("move", 200, 200)], "sidebar"),
    "header-hover": ("hdr-hover-expanded", "light", "", [("move", 200, 118)], "sidebar"),
    "rename": ("rename", "light", "--custom --rename=Recipes", [], "sidebar"),
    "reorder-gap": ("dnd-gap", "light", "--custom", [("drag", (200, 209), (210, 184))], "sidebar"),
    "drop-into": ("dnd-onfolder", "light", "--custom", [("drag", (700, 500), (200, 169))], "sidebar"),
    "many": ("many", "light", "--many --names=home", [], "sidebar"),
    "tabs2": ("t2", "light", "--tabs=2 --active=1 --names=Documents,home", [("move", 349, 122)], "tabs"),
    "tab-hover": ("t2-hover-inactive", "light", "--tabs=2 --active=1 --names=Documents,home",
                  [("move", 440, 122)], "tabs"),
    "tabs-dark": ("dark-tabs", "dark", "--tabs=3 --active=2 --names=Documents,home,home", [("move", 440, 122)], "tabs"),
    "tabs-overflow": ("ov-mid", "light", "--tabs=8 --active=4 --names=home", [], "tabs"),
    "rtl": ("rtl", "light", "", [], "sidebar tabs"),
}


def serve(options):
    sys.path.insert(0, options.harness)
    import shoot
    import tempfile
    import gi
    gi.require_version("Gst", "1.0")

    screen = shoot.Screen(tempfile.mkdtemp(dir=shoot.RUN))
    try:
        for name, (_, scheme, extra, steps, _) in STATES.items():
            if scheme != options.scheme or (options.only and name not in options.only):
                continue
            os.environ["EXTRA"] = extra
            if name == "rtl":
                os.environ["RTL"] = "1"
            else:
                os.environ.pop("RTL", None)
            app = shoot.launch(screen, os.path.abspath(options.ours), scheme, {})
            time.sleep(2)
            screen.settle(1.0, 10)
            screen.move(*AWAY[1:])
            held = False
            for step in steps:
                if step[0] == "move":
                    screen.move(*step[1:])
                elif step[0] == "drag":
                    (x, y), (x2, y2) = step[1], step[2]
                    screen.move(x, y)
                    screen.session("NotifyPointerButton", "(ib)", (0x110, True))
                    held = True
                    for i in range(1, 17):
                        screen.move(x + (x2 - x) * i / 16, y + (y2 - y) * i / 16)
                screen.settle(0.5, 4)
            os.makedirs(options.out + "/ours", exist_ok=True)
            screen.shot("%s/ours/%s.png" % (options.out, name))
            if held:
                screen.session("NotifyPointerButton", "(ib)", (0x110, False))
            if app.poll() is not None:
                print("exited:", name)
            app.terminate()
            app.wait(10)
            screen.settle(0.5, 3)
            print(name, flush=True)
    finally:
        screen.stop()


def report(options):
    rows = []
    for name, (reference, scheme, _, _, parts) in STATES.items():
        ours = "%s/ours/%s.png" % (options.out, name)
        if not os.path.exists(ours) or (options.only and name not in options.only):
            continue
        for part in parts.split():
            box = PARTS[part]
            if name == "rtl":
                box = (1280 - box[2], box[1], 1280 - box[0], box[3])
            a = Image.open("%s/%s.png" % (options.reference, reference)).convert("RGB").crop(box)
            b = Image.open(ours).convert("RGB").crop(box)
            r, g, bl = ImageChops.difference(a, b).split()
            worst = ImageChops.lighter(ImageChops.lighter(r, g), bl)
            histogram = worst.histogram()
            total = a.width * a.height
            rows.append("| %s | %s | %s | %.2f%% | %.2f%% |" % (name, scheme, part, 100.0 * sum(histogram[9:]) / total,
                                                             100.0 * sum(histogram[33:]) / total))
            marked = Image.blend(b, Image.new("RGB", b.size, "white"), 0.6)
            marked.paste((230, 0, 40), mask=worst.point(lambda v: 255 if v > 8 else 0))
            across = part == "sidebar"
            size = (a.width * 3 + 16, a.height) if across else (a.width, a.height * 3 + 16)
            sheet = Image.new("RGB", size, (255, 0, 255))
            for i, image in enumerate((a, b, marked)):
                sheet.paste(image, (i * (a.width + 8), 0) if across else (0, i * (a.height + 8)))
            sheet.save("%s/%s-%s.png" % (options.out, name, part))
    text = "| State | Scheme | Part | Differing by >8 | by >32 |\n|---|---|---|---|---|\n" + "\n".join(rows) + "\n"
    with open(options.out + "/report.md", "w") as f:
        f.write(text)
    print(text)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("harness", "reference", "ours", "out"):
        parser.add_argument(name)
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--scheme", help=argparse.SUPPRESS)
    options = parser.parse_args()
    options.harness, options.out = os.path.abspath(options.harness), os.path.abspath(options.out)
    if options.scheme:
        serve(options)
        return
    sys.path.insert(0, options.harness)
    import shoot
    made = not os.path.isdir(shoot.RUN)
    os.makedirs(shoot.RUN, exist_ok=True)
    with open(shoot.RUN + "/session.conf", "w") as f:
        f.write(shoot.BUS_CONF)
    for scheme in ("light", "dark"):
        subprocess.run(["dbus-run-session", "--config-file=" + shoot.RUN + "/session.conf", "--", sys.executable,
                        os.path.abspath(__file__), "--scheme", scheme] + sys.argv[1:], check=True)
    if made:
        shutil.rmtree(shoot.RUN, ignore_errors=True)
    report(options)


if __name__ == "__main__":
    main()
