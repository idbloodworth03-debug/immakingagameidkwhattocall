"""Attacks, played from key poses (strikes.json).

An attack is a short list of poses and the moment each is reached: the
wind-up (the body going the other way first, held a beat), the strike (a
couple of frames, landing on the clip's hit moment exactly), the
follow-through (the blow carrying on past the hit) and the way back. This
module blends between them, lets the loose parts (a tail, ears, a trunk,
wings) trail a little behind the body and wobble to a stop after the hit,
and squashes and stretches the body. Every number is in strikes.json;
tools/creatures/README.md ("Attacks") explains how to write one.

A clip's length and its hit moment are motion.py's (ANIMATIONS, HIT_AT),
as before: the game times its hits to them.
"""
import json
import math
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = json.load(open(os.path.join(HERE, "strikes.json")))
GAME = os.path.join(HERE, "..", "..", "game")

AXES = "xyz"
# The whole body's channels (a pose's top-level numbers).
BODY = ("rear", "dip", "pitch", "turn", "roll", "squash", "stretch", "swell")


def _ease(kind, u):
    """How a pose is arrived at: "out" brakes into it (a wind-up settling),
    "in" speeds into it (a strike landing at full speed), "inout" does
    both, "linear" neither; "hold" stays on the pose before until the very
    end."""
    u = min(max(u, 0.0), 1.0)
    if kind == "in":
        return u * u * u
    if kind == "in2":
        return u * u
    if kind == "out":
        return 1.0 - (1.0 - u) ** 3
    if kind == "out2":
        return 1.0 - (1.0 - u) ** 2
    if kind == "linear":
        return u
    if kind == "hold":
        return 1.0 if u >= 1.0 else 0.0
    return u * u * (3.0 - 2.0 * u)


def _merge(base, over):
    """`over` laid on `base`: tables merge, anything else replaces."""
    out = dict(base)
    for key, value in over.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict) and not value.get("replace"):
            out[key] = _merge(out[key], value)
        else:
            out[key] = value
    return out


def spec_of(c, style):
    """An animal's attack of a style: the style's own (strikes.json
    "styles"), its body plan's if that has one (a snake's bite is not a
    wolf's), then the animal's own changes on top ("animals")."""
    spec = DATA["styles"].get(style)
    body = DATA.get("bodies", {}).get(c.motion.get("body") or c.motion.get("gait") or "", {}).get(style)
    if body is not None:
        spec = body if spec is None or body.get("replace") else _merge(spec, body)
    own = DATA.get("animals", {}).get(c.name, {}).get(style)
    if own is not None:
        spec = own if spec is None else _merge(spec, own)
    return _whole(spec)


def _whole(spec, depth=0):
    """A style built on another ("like": its name, or "body.style" for a
    body plan's), with its own keys and poses laid on top."""
    if spec is None or "like" not in spec or depth > 4:
        return spec
    name = spec["like"]
    if "." in name:
        body, style = name.split(".", 1)
        base = DATA.get("bodies", {}).get(body, {}).get(style)
    else:
        base = DATA["styles"].get(name)
    if base is None:
        raise KeyError(f"strikes.json: no style '{name}' to build on")
    return _merge(_whole(base, depth + 1), {k: v for k, v in spec.items() if k != "like"})


def has(c, style):
    """Whether an animal's attack of a style is played from key poses: its
    name is on the roster (strikes.json) and the style has them."""
    return c.name in DATA.get("roster", []) and spec_of(c, style) is not None


def _channels(spec, poses, depth=0):
    """A key pose as {channel: value}. A pose may build on another one
    ("like": its name, "times": how much of it), with its own numbers laid
    on top."""
    out = {}
    if "like" in spec and depth < 8:
        k = float(spec.get("times", 1.0))
        out = {ch: v * k for ch, v in _channels(poses[spec["like"]], poses, depth + 1).items()}
    for name in BODY:
        if name in spec:
            out[("body", name)] = float(spec[name])
    if "move" in spec:
        for i, axis in enumerate(AXES):
            out[("move", axis)] = float(spec["move"][i])
    for bone, rot in spec.get("bones", {}).items():
        for i, axis in enumerate(AXES):
            out[("rot", bone, axis)] = float(rot[i])
    for leg, values in spec.get("legs", {}).items():
        kind, side = leg.split(".")
        values = list(values) + [0.0] * (4 - len(values))
        out[("rot", f"{kind}_upper.{side}", "x")] = float(values[0])
        out[("rot", f"{kind}_lower.{side}", "x")] = float(values[1])
        out[("rot", f"{kind}_foot.{side}", "x")] = float(values[2])
        out[("rot", f"{kind}_upper.{side}", "z")] = float(values[3])
    if "wings" in spec:
        # Both wings, as motion._wings: raise at the shoulder, the elbow
        # and the hand, sweep back, twist.
        w = list(spec["wings"]) + [0.0] * (5 - len(spec["wings"]))
        for side, sign in (("L", 1.0), ("R", -1.0)):
            out[("rot", "wing_upper." + side, "x")] = w[0]
            out[("rot", "wing_lower." + side, "x")] = w[1]
            out[("rot", "wing_hand." + side, "x")] = w[2]
            out[("rot", "wing_upper." + side, "z")] = -w[3] * sign
            out[("rot", "wing_lower." + side, "z")] = -w[3] * 0.6 * sign
            out[("rot", "wing_hand." + side, "z")] = -w[3] * 0.4 * sign
            out[("rot", "wing_upper." + side, "y")] = w[4] * sign
    if "tail" in spec:
        # The whole tail: curl (up is below 0) and swing to its left.
        curl, swing = (list(spec["tail"]) + [0.0])[:2]
        for i, bone in enumerate(("tail1", "tail2", "tail3")):
            out[("rot", bone, "x")] = curl * (0.8 + 0.2 * i) / 3.0
            out[("rot", bone, "z")] = swing * (0.6 + 0.3 * i) / 3.0
    if "trunk" in spec:
        curl, swing = (list(spec["trunk"]) + [0.0])[:2]
        for bone, k, kz in (("trunk1", 0.5, 0.5), ("trunk2", 0.8, 0.7), ("trunk3", 1.0, 1.0)):
            out[("rot", bone, "x")] = curl * k
            out[("rot", bone, "z")] = swing * kz
    if "ears" in spec:
        # Both ears: back (below 0 lays them flat) and out to the sides.
        back, out_ = (list(spec["ears"]) + [0.0])[:2]
        for side, sign in (("L", 1.0), ("R", -1.0)):
            out[("rot", "ear." + side, "x")] = back
            out[("rot", "ear." + side, "z")] = out_ * sign
    for bone, size in spec.get("scale", {}).items():
        for i, axis in enumerate(AXES):
            out[("scale", bone, axis)] = float(size[i]) - 1.0
    for bone, by in spec.get("shift", {}).items():
        for i, axis in enumerate(AXES):
            out[("shift", bone, axis)] = float(by[i])
    return out


def _when(value, hit):
    """A key's moment in the clip (0-1): a number, or "hit", "hit-0.2",
    "hit+0.07" (so a style keeps its shape whatever its hit moment)."""
    if isinstance(value, str):
        rest = value.replace("hit", "", 1).strip()
        return hit + (float(rest) if rest else 0.0)
    return float(value)


def _mirrored(channels):
    """The same pose led by the other side."""
    out = {}
    for ch, v in channels.items():
        kind = ch[0]
        if kind in ("rot", "scale", "shift"):
            bone = ch[1]
            if bone.endswith(".L"):
                bone = bone[:-2] + ".R"
            elif bone.endswith(".R"):
                bone = bone[:-2] + ".L"
            flip = (kind == "rot" and ch[2] in ("y", "z")) or (kind == "shift" and ch[2] == "x")
            out[(kind, bone, ch[2])] = -v if flip else v
        elif ch in (("body", "turn"), ("body", "roll"), ("move", "x")):
            out[ch] = -v
        else:
            out[ch] = v
    return out


def _shivers(spec):
    """Loose bones trembling through the wind-up's held beat (a rattling
    tail, a wiggling rump): {bone: (axis, size in radians, shakes)}."""
    out = {}
    for name, w in spec.get("shiver", {}).items():
        w = list(w)
        axis = w.pop(0) if isinstance(w[0], str) else "z"
        size, shakes = (w + [3.0])[:2]
        if name == "tail":
            for i, bone in enumerate(("tail1", "tail2", "tail3")):
                out[bone] = (axis, size * (0.5 + 0.5 * i), shakes, 0.2 * i)
        else:
            out[name] = (axis, size, shakes, 0.0)
    return out


# --- Curves through the keys ----------------------------------------------------
# A channel moves on a smooth curve through its keys (a cubic Hermite curve):
# its speed carries on through a key instead of stopping there, and it only
# comes to rest where it turns round (an extreme: wound right up, struck
# right through) or where a key says so. That is what keeps an attack alive
# between its poses: the old way eased into and out of every key on its own,
# so every part of the body stopped dead at every key, all at once.

# A key's third element: how the curve passes through it. "smooth" (the
# default): never overshooting between keys, easing in and out where the
# channel turns round; "flow": keeps its speed through, overshooting if the
# neighbours ask for it (a whip, a settle); "stop": comes to rest on it;
# "hold": the curve stays on the key before and only reaches this one at its
# moment (a jump); "linear": a straight line into it. The old names ("in",
# "out", "inout", ...) mean "smooth".
MODES = ("smooth", "flow", "stop", "hold", "linear")


def _mode(name):
    return name if name in MODES else "smooth"


class Curve:
    """One channel's curve through (time, value) keys, 0-1 of the clip."""

    def __init__(self, times, values, modes):
        self.t = list(times)
        self.v = list(values)
        self.mode = list(modes)
        n = len(self.t)
        slope = [(self.v[i + 1] - self.v[i]) / max(self.t[i + 1] - self.t[i], 1e-9) for i in range(n - 1)]
        m = [0.0] * n
        for i in range(1, n - 1):
            mode = self.mode[i]
            if mode in ("stop", "hold") or self.mode[i + 1] == "hold":
                continue
            h0, h1 = self.t[i] - self.t[i - 1], self.t[i + 1] - self.t[i]
            d0, d1 = slope[i - 1], slope[i]
            if mode == "flow":
                m[i] = (d0 * h1 + d1 * h0) / max(h0 + h1, 1e-9)
            elif d0 * d1 > 0.0:
                # Monotone (as PCHIP): a weighted harmonic mean of the two
                # slopes, so the curve never overshoots either key.
                w1, w2 = 2.0 * h1 + h0, h1 + 2.0 * h0
                m[i] = (w1 + w2) / (w1 / d0 + w2 / d1)
        # (The first and last keys are the rest pose: it leaves and comes back
        # to it at rest.)
        self.m = m

    def __call__(self, t):
        ts = self.t
        if t <= ts[0]:
            return self.v[0]
        if t >= ts[-1]:
            return self.v[-1]
        i = 0
        while t > ts[i + 1]:
            i += 1
        t0, t1 = ts[i], ts[i + 1]
        h = max(t1 - t0, 1e-9)
        u = (t - t0) / h
        v0, v1 = self.v[i], self.v[i + 1]
        mode = self.mode[i + 1]
        if mode == "hold":
            return v0
        if mode == "linear":
            return v0 + (v1 - v0) * u
        u2, u3 = u * u, u * u * u
        return ((2 * u3 - 3 * u2 + 1) * v0 + (u3 - 2 * u2 + u) * h * self.m[i]
                + (-2 * u3 + 3 * u2) * v1 + (u3 - u2) * h * self.m[i + 1])


# --- Overlap: the body leads, the ends follow ----------------------------------
# Each part of the body has its own timing (strikes.json "overlap": a style's
# own on top of the shared one): a group "leads" by so many frames as the
# fight shows them (60 a second at feel.json choreography fight_speed), so the
# hips start a move and stop first, the chest a beat later, the shoulder,
# then the forearm, and the paw lands last - exactly on the hit. Through a
# window that is 0 at both ends, so the whole body still leaves rest and
# comes back to it together.

GROUPS = ("core", "chest", "neck", "head", "upper", "lower", "foot")


def _group(bone):
    """Which overlap group a bone is in (None: a loose part on a spring)."""
    if bone in ("root", "hips"):
        return "core"
    if bone == "chest":
        return "chest"
    if bone.startswith("neck"):
        return "neck"
    if bone in ("head", "jaw"):
        return "head"
    if bone.startswith(("tail", "ear.", "trunk")):
        return None
    if "_upper" in bone or bone.startswith("leg."):
        return "upper"
    if "_lower" in bone:
        return "lower"
    if "_foot" in bone or "_hand" in bone:
        return "foot"
    return "core"


def _channel_group(channel):
    if channel[0] in ("body", "move"):
        return "core"
    return _group(channel[1])


def _fight_speed():
    try:
        feel = json.load(open(os.path.join(GAME, "data", "feel.json")))
        return float(feel["choreography"]["fight_speed"])
    except (OSError, KeyError, ValueError):
        return 1.0


FIGHT_SPEED = _fight_speed()


def _smoothstep(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


# --- Springs: loose parts drag, overshoot and settle ----------------------------
# A tail, the ears, a trunk and a wing's outer half aren't keyed into place:
# each hangs on the part it grows from and follows its own keys through a
# damped spring (strikes.json "springs": {chain: [how fast it swings back, in
# swings a second of the clip; how damped, 1 = no overshoot; how much of the
# body's own motion it feels, 0-1]}), so it drags behind a move, swings past
# and settles - and keeps moving after the body has stopped. It is back on
# its keys by the end of the clip.

CHAINS = {"tail": ("tail1", "tail2", "tail3"), "ears": ("ear.L", "ear.R"), "trunk": ("trunk1", "trunk2", "trunk3"),
          "wings": ("wing_lower.L", "wing_hand.L", "wing_lower.R", "wing_hand.R")}
STEPS = 600


def _chain_of(bone):
    for name, bones in CHAINS.items():
        if bone in bones:
            return name
    return None


class Clip:
    """One animal's attack, ready to sample."""

    def __init__(self, c, style, hit, seconds=0.625):
        spec = spec_of(c, style)
        self.spec = spec
        self.hit = hit
        self.seconds = float(seconds)
        poses = dict(spec.get("poses", {}))
        poses.setdefault("rest", {})
        mirror = bool(spec.get("mirror"))
        self.mirror = mirror
        self.stance = _channels(spec.get("stance", {}), poses)
        if mirror:
            self.stance = _mirrored(self.stance)
        keys = []
        for key in spec["keys"]:
            when, name = key[0], key[1]
            mode = _mode(key[2] if len(key) > 2 else "smooth")
            channels = _channels(poses[name], poses)
            keys.append((_when(when, hit), _mirrored(channels) if mirror else channels, mode))
        keys.sort(key=lambda k: k[0])
        self.keys = keys
        self.all = set(self.stance)
        for _, channels, _ in keys:
            self.all.update(channels)
        self.curves = {ch: Curve([k[0] for k in keys], [k[1].get(ch, 0.0) for k in keys], [k[2] for k in keys])
                       for ch in self.all}
        self.shivers = _shivers(spec)
        if mirror:
            flip = lambda bone: bone[:-2] + (".R" if bone.endswith(".L") else ".L") if bone[-2:] in (".L", ".R") else bone
            self.shivers = {flip(b): v for b, v in self.shivers.items()}
        # The held beat: from the first pose reached to the hit.
        self.beat = keys[1][0] if len(keys) > 1 else 0.0
        # How far ahead each group runs, in shares of the clip.
        frame = FIGHT_SPEED / 60.0 / max(self.seconds, 1e-6)
        overlap = _merge(DATA.get("overlap", {}), spec.get("overlap", {}))
        self.leads = {g: float(overlap.get("lead", {}).get(g, 0.0)) * frame for g in GROUPS}
        self.ramp = [float(x) for x in overlap.get("ramp", [0.15, 0.2])]
        # The side that doesn't lead runs a little late and does a little less.
        asym = spec.get("asym", DATA.get("asym", [0.0, 1.0]))
        self.lagging_side = ".R" if mirror else ".L"
        self.asym_lag = float(asym[0]) * frame
        self.asym_k = float(asym[1])
        # The head and neck keep the face on the target as the body tips.
        aim = _merge(DATA.get("aim", {}), spec.get("aim", {}))
        self.aim = {"head": float(aim.get("head", 0.0)), "neck": float(aim.get("neck", 0.0))}
        limits = _merge(DATA.get("limits", {}), spec.get("limits", {}))
        self.swell_max = float(limits.get("swell_max", 10.0))
        self.springs = _merge(DATA.get("springs", {}), spec.get("springs", {}))
        self._sprung = None
        self.c = c
        self.gain = 1.0

    # -- timing --

    def window(self, t):
        rin, rout = self.ramp
        return _smoothstep(t / max(rin, 1e-6)) * _smoothstep((1.0 - t) / max(rout, 1e-6))

    def when(self, channel, t):
        """The moment of the clip a channel shows at the clip's moment t."""
        group = _channel_group(channel)
        lead = self.leads.get(group, 0.0) if group else 0.0
        if channel[0] in ("rot", "scale", "shift") and channel[1].endswith(self.lagging_side):
            lead -= self.asym_lag
        if lead:
            t = t + lead * self.window(t)
        return min(max(t, 0.0), 1.0)

    def value(self, channel, t):
        v = self.curves[channel](self.when(channel, t)) if channel in self.curves else 0.0
        if channel[0] in ("rot", "scale", "shift") and channel[1].endswith(self.lagging_side):
            v *= self.asym_k
        return v

    # -- springs --

    def _sprung_parts(self):
        """The loose parts' values on the springs, precomputed over the clip:
        {channel: [value at i / STEPS]}."""
        if self._sprung is not None:
            return self._sprung
        self._sprung = {}
        c = self.c
        known = {b.name: b for b in c.bones}
        rests = _rests(c)
        loose = [ch for ch in self.all | {("rot", b, a) for b in known for a in "xz" if _chain_of(b)}
                 if ch[0] == "rot" and _chain_of(ch[1]) and ch[1] in known]
        if not loose:
            return self._sprung
        ts = [i / STEPS for i in range(STEPS + 1)]
        dt = self.seconds / STEPS
        body_axes = {"pitch": np.array([1.0, 0.0, 0.0]), "roll": np.array([0.0, 1.0, 0.0]), "turn": np.array([0.0, 0.0, 1.0])}

        def ancestors(bone):
            out = []
            p = known[bone].parent
            while p:
                out.append(p)
                p = known[p].parent if p in known else None
            return out

        for ch in sorted(loose):
            bone, axis = ch[1], ch[2]
            chain = _chain_of(bone)
            freq, damping, drag = (list(self.springs.get(chain, [4.0, 0.5, 1.0])) + [1.0])[:3]
            if bone.endswith(self.lagging_side):
                freq *= 0.92
            w = math.tau * float(freq) * self.seconds  # (per unit of clip time)
            axis_vec = rests[bone][0][:3, "xyz".index(axis)]
            # How the parts it hangs from turn it, about its own axis.
            parents = []
            for p in ancestors(bone):
                if p not in rests:
                    continue
                for a in "xyz":
                    k = float(rests[p][0][:3, "xyz".index(a)] @ axis_vec)
                    if abs(k) > 0.05 and ("rot", p, a) in self.all:
                        parents.append((("rot", p, a), k))
            body = [(name, float(vec @ axis_vec)) for name, vec in body_axes.items()]

            def parent_angle(t):
                total = 0.0
                for pch, k in parents:
                    total += k * (self.stance.get(pch, 0.0) + self.value(pch, t))
                if any(abs(k) > 0.05 for _, k in body):
                    get = lambda n: self.stance.get(("body", n), 0.0) + (self.value(("body", n), t) if ("body", n) in self.curves else 0.0)
                    pitch = get("rear") - get("dip") + get("pitch")
                    for name, k in body:
                        total += k * (pitch if name == "pitch" else get(name))
                return total

            # Its own keys come at its parent's timing (the group of the part
            # it hangs from).
            def own(t):
                if ch not in self.curves:
                    return 0.0
                return self.curves[ch](self.when(("rot", known[bone].parent or "hips", axis), t))

            angles = [parent_angle(t) for t in ts]
            targets = [float(drag) * a + own(t) for a, t in zip(angles, ts)]
            x, v = targets[0], 0.0
            values = []
            for i, t in enumerate(ts):
                values.append(x - float(drag) * angles[i])
                # (semi-implicit Euler in clip time, finely stepped)
                acc = w * w * (targets[i] - x) - 2.0 * float(damping) * w * v
                v += acc / STEPS
                x += v / STEPS
            # Back on its keys by the end of the clip.
            rout = self.ramp[1]
            for i, t in enumerate(ts):
                k = _smoothstep((t - (1.0 - rout)) / max(rout, 1e-6))
                values[i] = values[i] * (1.0 - k) + own(t) * k
            self._sprung[ch] = values
            self.all.add(ch)
        return self._sprung

    def _spring(self, channel, t):
        values = self._sprung_parts().get(channel)
        if values is None:
            return None
        x = min(max(t, 0.0), 1.0) * STEPS
        i = min(int(x), STEPS - 1)
        u = x - i
        return values[i] * (1.0 - u) + values[i + 1] * u

    # -- the pose --

    def sample(self, t):
        """{channel: value} at a moment of the clip (0-1), the stance
        included."""
        sprung = self._sprung_parts()
        out = {}
        for channel in self.all:
            s = self._spring(channel, t) if channel in sprung else None
            v = s if s is not None else self.value(channel, t)
            if self.gain != 1.0 and ((channel == ("move", "y") and v > 0.0) or (channel[0] == "shift" and self.gain < 1.0)):
                # (The reach rule: its own travel forward, drawn in or let out.)
                v *= self.gain
            out[channel] = self.stance.get(channel, 0.0) + v
        # The head and neck turn back against the body's pitch and turn, so
        # the face stays on the target (aim).
        if any(self.aim.values()):
            body = lambda n: out.get(("body", n), 0.0)
            pitch = body("rear") - body("dip") + body("pitch")
            turn = body("turn")
            rests = _rests(self.c)
            for bone, k in self.aim.items():
                if not k or bone not in rests:
                    continue
                m = rests[bone][0][:3, :3]
                back = -k * (np.array([1.0, 0.0, 0.0]) * pitch + np.array([0.0, 0.0, 1.0]) * turn)
                local = m.T @ back
                for i, a in enumerate("xyz"):
                    if abs(local[i]) > 1e-6:
                        out[("rot", bone, a)] = out.get(("rot", bone, a), 0.0) + float(local[i])
        # Swelling and shrinking only so far, softly (limits swell_max).
        if self.swell_max < 9.0:
            top = math.log(self.swell_max)
            for channel in list(out):
                if channel[0] == "scale":
                    f = max(1.0 + out[channel], 1e-3)
                    out[channel] = math.exp(top * math.tanh(math.log(f) / top)) - 1.0
        if self.shivers and self.beat * 0.5 < t < self.hit:
            u = (t - self.beat * 0.5) / max(1e-6, self.hit - self.beat * 0.5)
            for bone, (axis, size, shakes, late) in self.shivers.items():
                bump = size * math.sin(math.tau * (u * shakes - late)) * math.sin(math.pi * u) ** 0.6
                out[("rot", bone, axis)] = out.get(("rot", bone, axis), 0.0) + bump
        return out

    def keep(self, motion, c):
        """The reach rule for this clip: (where its front and its back end
        are as it starts, how far forward its front may be at the hit and
        at most, how far back its back end), or None when it has no reach
        to keep to. Its own steps forward and its bones' slides are drawn
        in (or, for a lunge, let out) to fit: self.gain; where a pose
        would still pass the mark, the body is held at it (held())."""
        if not hasattr(self, "_keep"):
            self._keep = None
            allowed = _reach(c)
            if allowed is not None:
                at_hit, most, backward = allowed
                at_hit *= float(self.spec.get("reach", 1.0))
                most *= float(self.spec.get("reach", 1.0))
                front0, back0 = _ends(c, _pose(motion, c, self.sample(0.0)))
                moments = [i / 40.0 for i in range(41)] + [self.hit]

                def travel():
                    ends = [_ends(c, _pose(motion, c, self.sample(t))) for t in moments]
                    return max(e[0] for e in ends) - front0, ends[-1][0] - front0, back0 - min(e[1] for e in ends)

                far, hit, behind = travel()
                first = (far, hit)
                # A lunge ("fill") steps as far as its reach allows, whatever
                # the animal's build; any other clip only ever steps less.
                # (A shooter stands off and has nothing to step up to.)
                shooter = bool(_BODIES["bodies"].get(c.name, {}).get("shooter"))
                more = (4.0, 3.0, 2.5, 2.0, 1.7, 1.45, 1.2) if self.spec.get("fill") and not shooter else ()
                for gain in more + (1.0, 0.85, 0.7, 0.55, 0.4, 0.25, 0.1, 0.0):
                    self.gain = gain
                    far, hit, behind = travel()
                    if far <= most * 1.001 and hit <= at_hit * 1.001:
                        break
                self._keep = (front0, back0, at_hit, most, backward)
                self.travel = {"asked_most": first[0], "asked_at_hit": first[1], "gain": self.gain, "ahead_at_hit": min(hit, at_hit),
                               "ahead_most": min(far, most), "behind": min(behind, backward),
                               "held": max(0.0, hit - at_hit, far - most), "allowed": (at_hit, most, backward)}
        return self._keep

    def held(self, c, p, t):
        """How far to slide the body in a pose so that its front is no
        further forward than the rule allows at this moment (its mark at
        the hit, easing out to its furthest just after), nor its back end
        further back: like leaning into a wall, it eases to a stop there
        (softly: the slide grows smoothly as the mark nears, so it adds no
        jolt) and the rest of the pose carries on."""
        front0, back0, at_hit, most, backward = self._keep
        front, back = _ends(c, p)
        mark = at_hit + (most - at_hit) * _smoothstep((t - self.hit) / 0.05)
        x = front - front0
        slide = _soft_min(x, mark, 0.1 * max(abs(mark), 1e-4)) - x
        y = back0 - back
        slide += y - _soft_min(y, backward, 0.1 * max(abs(backward), 1e-4))
        return slide


def _soft_min(x, mark, width):
    """x, but never past mark: the same far below it, easing onto it as it
    nears (smooth all the way, unlike min())."""
    z = (mark - x) / width
    if z > 30.0:
        return x
    return mark - width * math.log1p(math.exp(z))


_CLIPS = {}


def clip(c, style, hit, seconds=None):
    if seconds is None:
        seconds = _seconds_of(None, style)
    key = (c.name, style, hit, seconds, id(DATA))
    if key not in _CLIPS:
        _CLIPS[key] = Clip(c, style, hit, seconds)
    return _CLIPS[key]


def _seconds_of(motion, style):
    """How long a style's clip lasts (motion.py ANIMATIONS): the special's
    own, or an attack's."""
    if motion is None:
        import motion as motion_module
        motion = motion_module
    frames, fps = motion.ANIMATIONS["special" if style == "special" else "attack"][1:3]
    return frames / float(fps)


def play(motion, c, style, t):
    """The pose of an animal's attack of a style at t (0-1): a motion.Pose
    with the bones' turns, the body's move and turn, and bones' sizes
    ("scale") and slides ("shift"). Its body never travels further than its
    reach allows (the reach rule, below), and its feet never sink into the
    ground: where a pose would take them under it, the body is lifted."""
    hit = motion.HIT_AT.get(style, 0.45)
    cl = clip(c, style, hit, _seconds_of(motion, style))
    # (The rule first: it settles how far the clip's own steps go.)
    keep = cl.keep(motion, c)
    p = _pose(motion, c, cl.sample(t))
    if keep is not None:
        slide = cl.held(c, p, t)
        if abs(slide) > 1e-9:
            p.move(y=slide)
    if c.motion.get("body") not in ("bird", "winged"):
        if not hasattr(cl, "floor"):
            cl.floor = _lowest(c, _pose(motion, c, cl.sample(0.0)))
        low = _lowest(c, p)
        if low < cl.floor - 1e-6:
            p.move(z=cl.floor - low)
    return p


def _lowest(c, p):
    """How low its feet reach in a pose (the lowest end of a foot or lower
    leg, in the rig's space)."""
    joints = joints_of(c, p)
    feet = [end[2] for bone, ends in joints.items() if "_foot" in bone or "_lower" in bone or bone.startswith("leg.")
            for end in ends]
    return min(feet) if feet else 0.0


def _pose(motion, c, values):
    """A motion.Pose from a clip's channels."""
    p = motion.Pose()
    bones = {}
    for channel, v in values.items():
        if channel[0] == "rot" and abs(v) > 1e-6:
            rot = bones.setdefault(channel[1], [0.0, 0.0, 0.0])
            rot[AXES.index(channel[2])] += v
    known = {b.name for b in c.bones}
    gape = float(c.motion.get("gape", DATA.get("gape", 0.5)))
    for bone, rot in bones.items():
        if bone not in known:
            continue
        if bone == "jaw":
            # A jaw's opening is in the animal's own gapes (a hippo's is huge).
            rot = [rot[0] * gape, rot[1], rot[2]]
        p.rot(bone, *rot)
    body = lambda name: values.get(("body", name), 0.0)
    s = _unit(motion, c)
    rear, dip = body("rear"), body("dip")
    # (Where the feet stand, from the rig's own origin: the body turns about that.)
    hind_y = _toe(c, "hind")
    front_y = _toe(c, "front")
    if abs(rear) > 1e-6:
        # Nose up, the hind feet staying where they stand.
        p.move(y=hind_y * (1 - math.cos(rear)), z=-hind_y * math.sin(rear))
    if abs(dip) > 1e-6:
        # Nose down, the front feet staying where they stand.
        p.move(y=front_y * (1 - math.cos(dip)), z=front_y * math.sin(dip))
    pitch = rear - dip + body("pitch")
    turn, roll = body("turn"), body("roll")
    if abs(turn) > 1e-6:
        # Turning on the feet it stands on: the hind ones when reared up,
        # the front ones when tipped forward, else on the spot.
        about = hind_y * min(1.0, abs(rear) / 0.3) + front_y * min(1.0, abs(dip) / 0.3)
        p.move(x=about * math.sin(turn), y=about * (1 - math.cos(turn)))
    if any(abs(v) > 1e-6 for v in (pitch, roll, turn)):
        rr = p.get("root_rot", (0.0, 0.0, 0.0))
        p["root_rot"] = (rr[0] + pitch, rr[1] + roll, rr[2] + turn)
    move = [values.get(("move", axis), 0.0) * s for axis in AXES]
    if any(abs(v) > 1e-9 for v in move):
        p.move(*move)
    scale, shift = {}, {}
    squash, stretch, swell = body("squash"), body("stretch"), body("swell")
    if any(abs(v) > 1e-6 for v in (squash, stretch, swell)):
        # The whole body, about the ground under it, keeping its volume:
        # squashed lower and wider, stretched longer and thinner, or
        # swollen all round (a puffed-up threat).
        tall = 1.0 - squash
        long = 1.0 + stretch
        wide = 1.0 / math.sqrt(max(0.2, tall * long))
        k = 1.0 + swell
        scale["root"] = (wide * k, long * k, tall * k)
        if "head" in known:
            # The head keeps its own shape (and its eyes theirs): it takes
            # the squash and stretch back off, about its own axes.
            m = _rests(c)["head"][0][:3, :3]
            body = (wide, long, tall)
            head = []
            for i in range(3):
                along = int(np.argmax(np.abs(m[:, i])))
                head.append(1.0 / max(body[along], 1e-3))
            scale["head"] = tuple(head)
    for channel, v in values.items():
        if channel[0] == "scale" and channel[1] in known:
            cur = scale.setdefault(channel[1], [1.0, 1.0, 1.0])
            cur = list(cur)
            cur[AXES.index(channel[2])] *= 1.0 + v
            scale[channel[1]] = tuple(cur)
        elif channel[0] == "shift" and channel[1] in known and abs(v) > 1e-9:
            cur = list(shift.get(channel[1], (0.0, 0.0, 0.0)))
            cur[AXES.index(channel[2])] += v * s
            shift[channel[1]] = tuple(cur)
    scale = {b: v for b, v in scale.items() if any(abs(x - 1.0) > 1e-5 for x in v)}
    if scale:
        p["scale"] = scale
    if shift:
        p["shift"] = shift
    return p


def _unit(motion, c):
    """What a pose's moves and slides are measured in: the animal's height
    at the shoulder (a field tile for a flier, a legless body's length)."""
    if c.motion.get("body") in ("bird", "winged"):
        # A flier's moves are in field tiles: it flies a set height over the
        # field (feel.json acting air_height_tiles) and stoops onto animals
        # standing on it, whatever its own size.
        _reach(c)
        model = _BODIES["models"].get(c.name)
        return 1.0 / float(model["tile_scale"]) if model else float(c.motion.get("altitude", 0.5)) * 0.5
    if "withers" in c.joints and c.joints["withers"][2] > 0.05 and c.motion.get("body") not in ("serpent", "pinniped"):
        return c.joints["withers"][2]
    return motion._size(c)


def _toe(c, which):
    for name in (f"{which}_toe.L", "foot.L"):
        if name in c.joints:
            return c.joints[name][1]
    return c.joints["root"][1]


# --- The reach rule ---------------------------------------------------------------
# In a fight an animal stands its reach away from its target (bodies.json),
# and the game's own lunge carries it part of the way across (feel.json
# combat lunge_gap_share). So a clip's own travel is held to the rest: at
# the hit its front (its nose, a paw) is at most "reach_at_hit" of its
# reach ahead of where it stood, and never more than "reach_most"; a
# shooter, which stands far off, and a flier, which is over its target,
# have their own allowances; nor does its back end push further back than
# "back_tiles" into whoever stands behind (strikes.json "limits"). A clip
# that would go further has its own steps forward drawn in; and where a
# pose still passes the mark (a long arm, a bowing head), the body is held
# there as if it met a wall, while the pose carries on.

def _euler(rx, ry, rz):
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    mx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    my = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    mz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return mz @ my @ mx


_RESTS = {}


def _rests(c):
    """Each bone at rest in the rig's space, as scene._armature builds it:
    (4x4, its length)."""
    kept = _RESTS.get(id(c))
    if kept is not None:
        return kept[1]
    out = {}
    for b in c.bones:
        head = np.array(c.joints[b.head], float)
        along = np.array(c.joints[b.tail], float) - head
        length = float(np.linalg.norm(along))
        y = along / max(length, 1e-9)
        z = np.array(b.up, float) if b.up is not None else np.cross([1.0, 0.0, 0.0], y)
        if np.linalg.norm(z) < 1e-4:
            z = np.array([0.0, 1.0, 0.0])
        z = z - y * float(z @ y)
        z /= max(float(np.linalg.norm(z)), 1e-9)
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = np.cross(y, z), y, z, head
        out[b.name] = (m, length)
    # (Kept with the animal itself: an id is only its own while it lives,
    # and several animals are built in one run.)
    _RESTS[id(c)] = (c, out)
    return out


def joints_of(c, p):
    """Where every bone's two ends are in a pose (the rig's space, the
    body's own move and turn included): {bone: (head, tail)}."""
    rests = _rests(c)
    body = np.eye(4)
    body[:3, :3] = _euler(*p.get("root_rot", (0.0, 0.0, 0.0)))
    body[:3, 3] = p.get("root_loc", (0.0, 0.0, 0.0))
    scale, shift = p.get("scale", {}), p.get("shift", {})
    world, out = {}, {}
    todo = list(c.bones)
    while todo:
        b = todo.pop(0)
        if b.parent and b.parent not in world:
            todo.append(b)
            continue
        rest, length = rests[b.name]
        local = np.eye(4)
        local[:3, :3] = _euler(*p.get(b.name, (0.0, 0.0, 0.0))) * np.array(scale.get(b.name, (1.0, 1.0, 1.0)))
        local[:3, 3] = shift.get(b.name, (0.0, 0.0, 0.0))
        if b.parent:
            m = world[b.parent] @ np.linalg.inv(rests[b.parent][0]) @ rest @ local
        else:
            m = body @ rest @ local
        world[b.name] = m
        out[b.name] = (m[:3, 3].copy(), (m @ np.array([0.0, length, 0.0, 1.0]))[:3])
    return out


def _ends(c, p):
    """How far forward its front is and how far back its back end, in a
    pose (its ears aside: their tips tipping forward are no part of a
    blow)."""
    joints = joints_of(c, p)
    front = [end[1] for bone, ends in joints.items() if not bone.startswith("ear.") for end in ends]
    # (Nor is a tail swung up behind it a body backing into someone.)
    back = [end[1] for bone, ends in joints.items() if not bone.startswith("tail") for end in ends]
    return max(front), min(back)


_BODIES = {}


def _reach(c):
    """An animal's reach and how far a clip may carry it, in its model's
    own units: (forward at the hit, forward at most, backward at most), or
    None for an animal the game doesn't have yet."""
    if not _BODIES:
        try:
            _BODIES["bodies"] = json.load(open(os.path.join(GAME, "data", "bodies.json")))["animals"]
            _BODIES["models"] = json.load(open(os.path.join(GAME, "art", "models", "battle", "models.json")))
        except (OSError, KeyError, ValueError):
            _BODIES["bodies"], _BODIES["models"] = {}, {}
    body, model = _BODIES["bodies"].get(c.name), _BODIES["models"].get(c.name)
    if body is None or model is None:
        return None
    limits = DATA["limits"]
    tile = 1.0 / float(model["tile_scale"])
    if body.get("shooter"):
        at_hit = most = float(limits["shooter_ahead_tiles"]) * tile
    else:
        reach = float(body["reach"]) * tile
        k = float(limits["flier_reach"]) if c.motion.get("body") in ("bird", "winged") else 1.0
        at_hit, most = reach * k * float(limits["reach_at_hit"]), reach * k * float(limits["reach_most"])
    return at_hit, most, float(limits["back_tiles"]) * tile
