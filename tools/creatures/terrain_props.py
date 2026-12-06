"""Renders the props the arenas' terrain is drawn with (game/data/terrain.json
looks): tall grass, reeds, ferns, rocks, flower beds and snow mounds, a few
of each, built, lit and outlined exactly as the arena scenery is (arena.py's
Library), seen from the battle camera, on a clear background with their
shadows.

    python terrain_props.py [--only boulder reeds] [--ppt 64] [--samples 32]

Writes game/art/terrain/<prop>.webp (its variants side by side) and
props.json: for each variant, where it is in the picture, its anchor (the
pixel over the prop's foot) and its footprint's radius in field tiles (how
far it spreads round its foot), so the game can scale a rock to the rock it
stands for.
"""
import argparse
import json
import math
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy
import numpy as np
from PIL import Image

import arena as A
import scene as S
from sdf import cone, ellipsoid
from sprites import ELEVATION
from treehouse import _mat, _shade, organic

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "game", "art", "terrain")

# Each prop: the builder it's made with (TerrainLibrary below), the colors
# it takes (a theme for the builder), how big, and how many different ones.
# Cover is chunky tufts (they're small on a phone: thin blades would be all
# outline); rocks are low piles.
PROPS = {
    "tall_grass": dict(kind="grass_tuft", theme={"blades": ("#f2da7a", "#a8862c")}, scale=1.0, count=4),
    "tall_grass_green": dict(kind="grass_tuft", theme={"blades": ("#a8e070", "#3c8a2c")}, scale=1.0, count=4),
    "reeds": dict(kind="reed_tuft", theme={}, scale=1.0, count=4),
    "fern": dict(kind="fern_tuft", theme={}, scale=1.0, count=3),
    "boulder": dict(kind="rock_pile", theme={"rock": ("#b8bcc6", "#5a5e6c")}, scale=1.0, count=3, round=True),
    "red_rock": dict(kind="rock_pile", theme={"rock": ("#c8603a", "#5e2614")}, scale=1.0, count=3, round=True),
    "flower_bed": dict(kind="flower_patch", theme={"flowers": ["#ff6b6b", "#ffd84a", "#ffffff", "#c58bff"]},
                       scale=1.0, count=2, round=True),
    "shell_rock": dict(kind="rock_pile", theme={"rock": ("#f6ead8", "#b09676")}, scale=1.0, count=2, round=True),
    "snow_mound": dict(kind="snow_mound", theme={}, scale=0.8, count=3),
}
# A rock (round) stands for a round patch of the field: the field's ground
# is seen foreshortened (its rows are 1/SIN apart on the ground the camera
# sees), so a rock is stretched along it to stand on a round foot on the
# screen, like the patch it blocks.
# Each picture's cell on the sheet, in tiles, and where in it the prop's
# foot is (props rise up the picture from there).
CELL = 5.0
FOOT = (2.5, 3.4)
COLUMNS = 4


class TerrainLibrary(A.Library):
    """The arena scenery's builders, and chunkier ones for the terrain."""

    def grass_tuft(self, rng):
        blades = []
        for i in range(7):
            a = i / 7 * math.tau + rng.uniform(-0.3, 0.3)
            r = rng.uniform(0.02, 0.14)
            base = (math.cos(a) * r, math.sin(a) * r, 0)
            lean = rng.uniform(0.12, 0.26)
            tip = (base[0] + math.cos(a) * lean, base[1] + math.sin(a) * lean, rng.uniform(0.48, 0.72))
            blades.append(cone(base, tip, 0.085, 0.012, "grass", "t", blend=0.04))
        top, low = self.theme.get("blades", ("#f2da7a", "#a8862c"))
        organic("grass", blades, lambda m: _shade(m, top, low, low=-0.8, high=0.9), voxel=0.018)[0] \
            .data.materials.append(self._vc("grass", 0.8))

    def reed_tuft(self, rng):
        leaves = []
        heads = []
        for i in range(6):
            a = i / 6 * math.tau + rng.uniform(-0.3, 0.3)
            r = rng.uniform(0.02, 0.12)
            base = (math.cos(a) * r, math.sin(a) * r, 0)
            if i % 2 == 0:
                h = rng.uniform(0.75, 0.95)
                top = (base[0] + math.cos(a) * 0.05, base[1] + math.sin(a) * 0.05, h)
                leaves.append(cone(base, top, 0.04, 0.025, "stem", "t", blend=0.02))
                heads.append(ellipsoid((top[0], top[1], h - 0.08), (0.07, 0.07, 0.15), "head", "t", blend=0.01))
            else:
                lean = rng.uniform(0.15, 0.25)
                tip = (base[0] + math.cos(a) * lean, base[1] + math.sin(a) * lean, rng.uniform(0.5, 0.7))
                leaves.append(cone(base, tip, 0.07, 0.012, "leaf", "t", blend=0.03))
        organic("reeds", leaves, lambda m: _shade(m, "#8ccc5a", "#3a7a34", low=-0.8, high=0.9), voxel=0.016)[0] \
            .data.materials.append(self._vc("reeds", 0.8))
        organic("cattails", heads, lambda m: _shade(m, "#9a6438", "#5a3418"), voxel=0.016)[0] \
            .data.materials.append(self._vc("cattails", 0.7))

    def fern_tuft(self, rng):
        fronds = [ellipsoid((0, 0, 0.08), (0.16, 0.16, 0.1), "leaf", "t", blend=0.04)]
        for i in range(7):
            a = i / 7 * math.tau + rng.uniform(-0.2, 0.2)
            reach = rng.uniform(0.3, 0.38)
            fronds.append(ellipsoid((math.cos(a) * reach, math.sin(a) * reach, 0.2), (0.36, 0.12, 0.045), "leaf", "t",
                                    blend=0.05, yaw=a, roll=-0.5))
        organic("fern", fronds, lambda m: _shade(m, "#6ee07a", "#1c7034", low=-0.6, high=0.9), voxel=0.02)[0] \
            .data.materials.append(self._vc("fern", 0.6))

    def rock_pile(self, rng):
        blobs = [ellipsoid((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), 0.1),
                           (rng.uniform(0.55, 0.62), rng.uniform(0.5, 0.58), rng.uniform(0.38, 0.46)), "rock", "t",
                           blend=0.08, yaw=rng.uniform(0, math.tau))]
        for i in range(rng.integers(2, 4)):
            a = rng.uniform(0, math.tau)
            r = rng.uniform(0.2, 0.3)
            blobs.append(ellipsoid((math.cos(a) * 0.5, math.sin(a) * 0.5, 0.04), (r, r * 0.85, r * 0.75), "rock", "t",
                                   blend=0.08, yaw=a))
        top, low = self.theme.get("rock", ("#b8bcc6", "#5a5e6c"))
        organic("rock", blobs, lambda m: _shade(m, top, low), voxel=0.025)[0].data.materials.append(self._vc("rock", 0.85))

    def flower_patch(self, rng):
        organic("bed", [ellipsoid((0, 0, 0.02), (0.6, 0.6, 0.2), "leaf", "t", blend=0.05)],
                lambda m: _shade(m, "#7cd052", "#2f7a2a"), voxel=0.03)[0].data.materials.append(self._vc("bed", 0.8))
        colors = self.theme["flowers"]
        for i in range(14):
            a = rng.uniform(0, math.tau)
            r = math.sqrt(rng.uniform(0, 1)) * 0.46
            z = 0.02 + 0.2 * math.sqrt(max(0.0, 1 - (r / 0.6) ** 2)) + 0.03
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.1, location=(math.cos(a) * r, math.sin(a) * r, z),
                                                 segments=10, ring_count=6)
            bpy.context.object.data.materials.append(_mat(f"bloom{i % len(colors)}", colors[i % len(colors)],
                                                          roughness=0.5))


def _footprint(objs, scale, stretched):
    """How far the prop spreads round its foot on the field, in tiles (the
    field's rows are 1/SIN apart on the ground)."""
    far = 0.0
    for o in objs:
        for v in o.data.vertices:
            p = o.matrix_world @ v.co
            far = max(far, math.hypot(p.x, p.y if stretched else p.y * A.SIN))
    return far * scale


def render(names, ppt, samples, out_dir):
    sc = S.reset()
    sc.cycles.samples = samples
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    jobs = []
    for name in names:
        for n in range(PROPS[name]["count"]):
            jobs.append((name, n))
    rows = math.ceil(len(jobs) / COLUMNS)
    width, height = COLUMNS * CELL, rows * CELL
    # The ground only catches the props' shadows.
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(width / 2, A.wy(height / 2), 0))
    plane = bpy.context.object
    plane.scale = (width + 4, height / A.SIN + 4, 1)
    plane.is_shadow_catcher = True
    keep_flat = bpy.data.collections.new("no_outline")
    sc.collection.children.link(keep_flat)
    for col in plane.users_collection:
        col.objects.unlink(plane)
    keep_flat.objects.link(plane)

    meta = {}
    libraries = {}
    for i, (name, n) in enumerate(jobs):
        spec = PROPS[name]
        theme = dict(A.THEMES["rescue_center"])
        theme.update(spec["theme"])
        key = json.dumps(spec["theme"], sort_keys=True)
        if key not in libraries:
            libraries[key] = TerrainLibrary(theme, np.random.default_rng(7))
        lib = libraries[key]
        made = lib._build(spec["kind"], n)
        copies = []
        for o in made:
            c = o.copy()
            sc.collection.objects.link(c)
            copies.append(c)
        col, row = i % COLUMNS, i // COLUMNS
        x, t = col * CELL + FOOT[0], row * CELL + FOOT[1]
        A._place(copies, x, t, scale=spec["scale"], turn=(n * 2.1) % math.tau)
        stretched = spec.get("round", False)
        if stretched:
            for c in copies:
                c.scale = (spec["scale"], spec["scale"] / A.SIN, spec["scale"])
                c.rotation_euler = (0, 0, 0)
        meta.setdefault(name, []).append(
            {"cell": [col, row], "radius": round(_footprint(made, spec["scale"], stretched), 3)})
    for lib in libraries.values():
        lib.hidden.hide_render = True

    S.lights(0.62)
    S.outline(max(1.2, ppt / 32.0))
    cam = S.ortho_camera(ELEVATION, height, target=(width / 2, A.wy(height / 2), 0.0), distance=80.0)
    cam.data.sensor_fit = "VERTICAL"
    cam.data.clip_end = 300.0
    sc.render.resolution_x = int(round(width * ppt))
    sc.render.resolution_y = int(round(height * ppt))
    tmp = os.path.join(tempfile.gettempdir(), "_terrain_props.png")
    sc.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    sheet = Image.open(tmp).convert("RGBA")
    os.remove(tmp)

    out = {"pixels_per_tile": ppt, "props": {}}
    alpha = np.array(sheet)[..., 3]
    for name, pictures in meta.items():
        # One picture per prop, its variants side by side (so the game
        # draws a patch's clumps from one texture, in one batch).
        crops = []
        for n, pic in enumerate(pictures):
            col, row = pic["cell"]
            x0, y0 = int(col * CELL * ppt), int(row * CELL * ppt)
            x1, y1 = int(x0 + CELL * ppt), int(y0 + CELL * ppt)
            ys, xs = np.nonzero(alpha[y0:y1, x0:x1] > 16)
            if len(xs) == 0:
                print("empty", name, n, flush=True)
                continue
            left, top, right, bottom = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
            crops.append((sheet.crop((x0 + left, y0 + top, x0 + right, y0 + bottom)),
                          (FOOT[0] * ppt - left, FOOT[1] * ppt - top), pic["radius"]))
        if not crops:
            continue
        gap = 2
        strip = Image.new("RGBA", (sum(c[0].width + gap for c in crops), max(c[0].height for c in crops)))
        variants = []
        at = 0
        for crop, foot, radius in crops:
            strip.paste(crop, (at, 0))
            variants.append({"rect": [at, 0, crop.width, crop.height],
                             "anchor": [round(foot[0], 1), round(foot[1], 1)], "radius": radius})
            at += crop.width + gap
        file_name = f"{name}.webp"
        # Lossless: the game compresses it once, on import.
        strip.save(os.path.join(out_dir, file_name), "WEBP", lossless=True, quality=100, method=4)
        out["props"][name] = {"file": file_name, "variants": variants}
        print("prop", name, strip.size, flush=True)
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--ppt", type=int, default=64)
    parser.add_argument("--samples", type=int, default=32)
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)
    names = args.only or list(PROPS)
    made = render(names, args.ppt, args.samples, args.out)
    path = os.path.join(args.out, "props.json")
    old = json.load(open(path)) if os.path.exists(path) else {"props": {}}
    old["props"].update(made["props"])
    old["pixels_per_tile"] = made["pixels_per_tile"]
    with open(path, "w") as f:
        json.dump(old, f, indent=1)


if __name__ == "__main__":
    main()
