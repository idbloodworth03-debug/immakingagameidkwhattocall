"""A quick look at an attack as a fight shows it, frame by frame, from
strikes.json straight (no model to rebuild):

    python strike_film.py brown_bear                 # its attack
    python strike_film.py brown_bear attack2 --out DIR
    python strike_film.py lion --every 2             # every other frame
    python strike_film.py lion --cell 320            # bigger pictures

(Blender's bpy, like the other tools here.) It builds the toy (tools/toys),
poses it for every displayed frame - 60 a second at feel.json choreography
fight_speed - exactly as the bake does (export_gltf.bake), and renders it
in its own colors (its materials), lit simply, from the fight's camera (feel.json camera
tilt_degrees), from behind (as your own animals are seen) and from the
front (the enemy's), plus from the side. Writes one sheet per clip,
<id>_<clip>.png: a row per view, the hit's frame marked.
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
sys.path[:0] = [os.path.join(REPO, "tools", "toys"), os.path.join(REPO, "tools", "packs"), HERE]

import bpy
from mathutils import Euler, Matrix
from PIL import Image, ImageDraw

import build as B
import motion
import toy as T

CELL = 160


def _stage(height):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 6
    sc.cycles.use_denoising = False
    sc.render.resolution_x = sc.render.resolution_y = CELL
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.62, 0.36, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sc.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.0
    lamp = bpy.data.objects.new("sun", sun)
    lamp.rotation_euler = (math.radians(40), math.radians(-25), math.radians(30))
    sc.collection.objects.link(lamp)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = height * 2.1
    ob = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(ob)
    sc.camera = ob
    return ob


def _aim(cam, view, height, tilt):
    """The camera for a view: 'behind' and 'front' as the fight's camera
    looks down (tilt from straight down), 'side' level from its right."""
    centre = (0.0, 0.0, height * 0.45)
    d = 10.0 * height
    if view == "side":
        cam.location = (centre[0] + d, centre[1], centre[2])
        cam.rotation_euler = (math.radians(90), 0.0, math.radians(90))
        return
    down = math.radians(90.0 - tilt)
    sign = -1.0 if view == "behind" else 1.0
    cam.location = (centre[0], centre[1] + sign * d * math.cos(down), centre[2] + d * math.sin(down))
    cam.rotation_euler = (math.radians(90) - down, 0.0, 0.0 if view == "behind" else math.radians(180))


def _pose(arm, pose):
    """Exactly as export_gltf.bake applies a pose."""
    motion.apply(arm, pose)
    arm.location = arm["rest_offset"]
    arm.rotation_euler = (0, 0, 0)
    m = Matrix.Translation(pose.get("root_loc", (0, 0, 0))) @ Euler(pose.get("root_rot", (0, 0, 0))).to_matrix().to_4x4()
    for pb in arm.pose.bones:
        if pb.parent is None:
            pb.rotation_mode = "QUATERNION"
            rest = pb.bone.matrix_local
            basis = Euler(pose.get(pb.name, (0, 0, 0))).to_matrix().to_4x4()
            loc, rot, _ = (rest.inverted() @ m @ rest @ basis).decompose()
            pb.location = loc
            pb.rotation_quaternion = rot
    bpy.context.view_layer.update()


def film(name, clip, out, every=1):
    made = B.design(name).make()
    T.S.reset()
    arm, ob = T.assemble(made, 1)
    c = made.creature
    style = "special" if clip == "special" else c.motion[clip]
    fn = {"attack": motion.attack, "attack2": motion.attack2, "special": motion.special}[clip]
    frames, fps = motion.ANIMATIONS[clip][1:3]
    feel = json.load(open(os.path.join(REPO, "game", "data", "feel.json")))
    step = float(feel["choreography"]["fight_speed"]) / 60.0 / (frames / float(fps))
    tilt = float(feel["camera"]["tilt_degrees"])
    n = int(round(1.0 / step))
    moments = [min(1.0, k * step) for k in range(0, n + 1, every)]
    height = max(0.3, max(v[2] for v in c.joints.values()) - min(v[2] for v in c.joints.values()))
    cam = _stage(height)
    views = ("behind", "front", "side")
    sheet = Image.new("RGB", (CELL * len(moments), (CELL + 16) * len(views) + 18), "white")
    draw = ImageDraw.Draw(sheet)
    hit = motion.HIT_AT.get(style, 0.45)
    tmp = os.path.join(out, "_frame.png")
    for k, t in enumerate(moments):
        _pose(arm, fn(c, t))
        for r, view in enumerate(views):
            _aim(cam, view, height, tilt)
            bpy.context.scene.render.filepath = tmp
            bpy.ops.render.render(write_still=True)
            y = 18 + r * (CELL + 16)
            sheet.paste(Image.open(tmp).convert("RGB"), (k * CELL, y + 16))
            label = "%d%s" % (k * every, "  HIT" if abs(t - hit) < step * every / 2 + 1e-6 else "")
            draw.text((k * CELL + 4, y + 2), label, fill="red" if "HIT" in label else "black")
    draw.text((4, 2), "%s %s (%s): every %d frame(s) at fight speed; rows: behind, front, side" % (name, clip, style, every), fill="black")
    os.remove(tmp)
    path = os.path.join(out, "%s_%s.png" % (name, clip))
    sheet.save(path)
    print("[film]", path, len(moments), "frames")
    return path


def main():
    global CELL
    argv = [a for a in sys.argv[1:] if a != "--"]
    out, every, rest = ".", 1, []
    i = 0
    while i < len(argv):
        if argv[i] == "--out":
            out = argv[i + 1]
            i += 2
        elif argv[i] == "--cell":
            CELL = int(argv[i + 1])
            i += 2
        elif argv[i] == "--every":
            every = int(argv[i + 1])
            i += 2
        else:
            rest.append(argv[i])
            i += 1
    os.makedirs(out, exist_ok=True)
    name = rest[0]
    clip = rest[1] if len(rest) > 1 else "attack"
    film(name, clip, out, every)


if __name__ == "__main__":
    main()
