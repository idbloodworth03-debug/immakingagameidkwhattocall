"""How an attack moves from frame to frame, as a fight shows it, in numbers.

    python spacing.py                      # every animal on strikes.json's roster
    python spacing.py brown_bear lion      # just those
    python spacing.py --out DIR            # and a speed chart per clip into DIR
    python spacing.py --old OLD.py --old-data OLD.json   # the same for another
                                                          # copy of strikes.py, side by side

(Needs Blender's bpy, like the other tools here: the animals are built by
tools/toys.) It plays each attack clip one displayed frame at a time: 60 a
second at feel.json choreography fight_speed, as a fight shows it. For a few
parts of the body - the striking part (strikes.json style "tip"), the head,
chest, hips, the tail's tip, an ear's tip, a wing's tip - it measures how
far each moves from one frame to the next, in the animal's shoulder height
(motion.py's unit), and reports per clip:

    peak/mean  the fastest frame's motion against the average (one long
               lurch between still stretches scores high; steady motion low)
    still      the share of frames where no part moves more than 5% of its
               own fastest, and the longest such run (frames)
    tip step   the most the striking part moves in one frame
    contact    how many frames the striking part stays within 0.1 of where
               it is at the hit (the blow seen landing)
    lag        how long after the body (hips, chest) the loose parts (tail,
               ears, wings) are at their fastest, in ms on the screen
    swell      the most any bone is grown or shrunk

and marks what misses strikes.json "standard" (peak_mean_max, still_max,
tip_step_max, contact_frames_min, lag_ms_min, and limits swell_max).
"""
import importlib.util
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
sys.path[:0] = [os.path.join(REPO, "tools", "toys"), os.path.join(REPO, "tools", "packs"), HERE]

import numpy as np

import build as B
import motion
import strikes

# The part each style strikes with, when it doesn't say (strikes.json "tip").
TIPS = {"swipe": "fl_foot.R", "rake": "leg.R", "dive": "leg.R", "throw": "fl_foot.R", "lob": "fl_foot.R",
        "stomp": "fl_foot.R", "slam": "chest", "pound": "fl_foot.R", "charge": "head", "handstand": "hips",
        "spit": "head", "bite": "head", "pounce_bite": "head", "special": "head"}
LOOSE = ("tail3", "tail1", "ear.L", "wing_hand.L", "trunk3")


def _engine(path, data):
    """Another copy of strikes.py, with its own strikes.json, for comparing."""
    spec = importlib.util.spec_from_file_location("strikes_other", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.DATA = json.load(open(data))
    module._CLIPS.clear()
    return module


def _fight_speed():
    feel = json.load(open(os.path.join(REPO, "game", "data", "feel.json")))
    return float(feel["choreography"]["fight_speed"])


def measure(c, clip, engine):
    """The numbers for one clip of an animal (see the module's note)."""
    style = "special" if clip == "special" else c.motion[clip]
    spec = engine.spec_of(c, style) or {}
    frames, fps = motion.ANIMATIONS["special" if clip == "special" else "attack"][1:3]
    seconds = frames / float(fps)
    step = _fight_speed() / 60.0 / seconds
    n = int(round(1.0 / step))
    hit = motion.HIT_AT.get(style, 0.45)
    tip = spec.get("tip") or TIPS.get(style, "head")
    unit = engine._unit(motion, c)
    known = {b.name for b in c.bones}
    parts = [p for p in [tip, "head", "chest", "hips"] + list(LOOSE) if p in known]
    parts = list(dict.fromkeys(parts))
    # A loose part's own swing is measured against what it hangs from (it
    # rides on the body, so in the field it moves when the body does).
    anchor = {"tail3": "hips", "tail1": "hips", "ear.L": "head", "wing_hand.L": "chest", "trunk3": "head"}
    ts = [min(1.0, k * step) for k in range(n + 1)]
    if ts[-1] < 1.0:
        ts.append(1.0)
    where, swell = [], 1.0
    for t in ts:
        p = engine.play(motion, c, style, t)
        joints = engine.joints_of(c, p)
        here = {b: np.array(joints[b][1]) for b in parts}
        for b in LOOSE:
            if b in here and anchor[b] in joints:
                here[b] = here[b] - np.array(joints[anchor[b]][0])
        where.append(here)
        for size in p.get("scale", {}).values():
            swell = max(swell, max(max(size), 1.0 / max(min(size), 1e-3)))
    steps = {b: [float(np.linalg.norm(where[i + 1][b] - where[i][b])) / unit for i in range(len(ts) - 1)] for b in parts}
    body = [max(steps[b][i] for b in parts) for i in range(len(ts) - 1)]
    mean = sum(body) / len(body)
    still = [all(steps[b][i] < 0.05 * max(max(steps[b]), 1e-9) for b in parts) for i in range(len(body))]
    run = best = 0
    for s in still:
        run = run + 1 if s else 0
        best = max(best, run)
    at_hit = engine.joints_of(c, engine.play(motion, c, style, hit))[tip][1]
    contact = sum(1 for w in where if float(np.linalg.norm(w[tip] - np.array(at_hit))) / unit < 0.1)
    frame_ms = 1000.0 / 60.0
    core = max(range(len(body)), key=lambda i: max(steps["hips"][i] if "hips" in steps else 0.0, steps["chest"][i] if "chest" in steps else 0.0))
    lags = {b: (max(range(len(body)), key=lambda i: steps[b][i]) - core) * frame_ms for b in LOOSE if b in steps}
    return {"clip": clip, "style": style, "frames": len(body), "peak_mean": max(body) / max(mean, 1e-9),
            "still": sum(still) / len(still), "still_run": best, "tip_step": max(steps[tip]), "contact": contact,
            "lag": min(lags.values()) if lags else None, "swell": swell, "steps": steps, "body": body, "tip": tip,
            "hit_frame": hit / step}


def chart(row, name, out):
    """A speed chart: each part's motion per frame, the hit marked."""
    from PIL import Image, ImageDraw
    w, h, pad = 900, 360, 40
    im = Image.new("RGB", (w, h), "white")
    d = ImageDraw.Draw(im)
    top = max(max(v) for v in row["steps"].values()) or 1.0
    n = len(row["body"])
    x = lambda i: pad + (w - 2 * pad) * i / max(n - 1, 1)
    y = lambda v: h - pad - (h - 2 * pad) * v / top
    colors = ["#d62828", "#1d3557", "#2a9d8f", "#e9c46a", "#8338ec", "#f4a261", "#06d6a0", "#118ab2"]
    d.line([(x(row["hit_frame"]), pad), (x(row["hit_frame"]), h - pad)], fill="#999999", width=2)
    for k, (part, vals) in enumerate(row["steps"].items()):
        d.line([(x(i), y(v)) for i, v in enumerate(vals)], fill=colors[k % len(colors)], width=3 if part == row["tip"] else 1)
        d.text((w - pad - 120, pad + 12 * k), part, fill=colors[k % len(colors)])
    d.text((pad, 8), "%s %s (%s): motion per displayed frame, in shoulder heights (top %.2f); grey: the hit" % (name, row["clip"], row["style"], top), fill="black")
    im.save(os.path.join(out, "%s_%s.png" % (name, row["clip"])))


def clips_of(c):
    out = ["attack"]
    if c.motion.get("attack2"):
        out.append("attack2")
    if c.motion.get("special"):
        out.append("special")
    return out


def main():
    argv = [a for a in sys.argv[1:] if a != "--"]
    opts, names, i = {}, [], 0
    while i < len(argv):
        if argv[i] in ("--out", "--old", "--old-data"):
            opts[argv[i]] = argv[i + 1]
            i += 2
        else:
            names.append(argv[i])
            i += 1
    names = names or list(strikes.DATA["roster"])
    engines = [("new", strikes)]
    if "--old" in opts:
        engines.insert(0, ("old", _engine(opts["--old"], opts["--old-data"])))
    standard = strikes.DATA.get("standard", {})
    swell_max = float(strikes.DATA.get("limits", {}).get("swell_max", 10.0))
    if "--out" in opts:
        os.makedirs(opts["--out"], exist_ok=True)
    print("%-24s %-8s %-12s %-4s %9s %6s %4s %8s %7s %6s %6s" % ("animal", "clip", "style", "", "peak/mean", "still", "run", "tip step", "contact", "lag", "swell"))
    misses = 0
    for name in names:
        c = B.design(name).make().creature
        for clip in clips_of(c):
            for label, engine in engines:
                row = measure(c, clip, engine)
                marks = []
                if row["peak_mean"] > float(standard.get("peak_mean_max", 1e9)):
                    marks.append("lurch")
                if row["still"] > float(standard.get("still_max", 1.0)):
                    marks.append("still")
                if row["tip_step"] > float(standard.get("tip_step_max", 1e9)):
                    marks.append("jump")
                if row["contact"] < int(standard.get("contact_frames_min", 0)):
                    marks.append("unseen")
                if row["lag"] is not None and row["lag"] < float(standard.get("lag_ms_min", -1e9)):
                    marks.append("stiff")
                if row["swell"] > swell_max + 0.01:
                    marks.append("swollen")
                misses += bool(marks) and label == "new"
                print("%-24s %-8s %-12s %-4s %9.1f %5.0f%% %4d %8.2f %7d %6s %6.2f  %s" % (
                    name, clip, row["style"], label, row["peak_mean"], row["still"] * 100, row["still_run"], row["tip_step"],
                    row["contact"], "-" if row["lag"] is None else "%.0f" % row["lag"], row["swell"], " ".join(marks)))
                if "--out" in opts and label == "new":
                    chart(row, name, opts["--out"])
    print("%d clips under the standard" % misses)


if __name__ == "__main__":
    main()
