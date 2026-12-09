"""Blender worker for render_vehicle.py: textured vehicle renders from three views.

Usage: blender -b --factory-startup --python-exit-code 1 -P blender_render_vehicle.py -- jobs.json
Mesh npz: positions (RW vehicle space: X right, Y front, Z up), faces, face_mat, uvs.
"""
import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

jobs = json.loads(Path(sys.argv[sys.argv.index("--") + 1]).read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.render.resolution_x, scene.render.resolution_y = 800, 600
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.45, 0.50, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.2
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 2.6
sun.rotation_euler = (math.radians(45), math.radians(10), math.radians(40))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
scene.collection.objects.link(cam)
scene.camera = cam
images = {}
PRIMARY, SECONDARY = (60, 255, 0), (255, 0, 175)


def make_material(m):
    mat = bpy.data.materials.new("m")
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.8
    r, g, bl, a = m["color"]
    if (r, g, bl) == PRIMARY:
        base = (0.30, 0.34, 0.20, 1)
    elif (r, g, bl) == SECONDARY:
        base = (0.75, 0.75, 0.75, 1)
    else:
        base = (r / 255, g / 255, bl / 255, 1)
    b.inputs["Base Color"].default_value = base
    path = m["tex"]
    if path:
        if path not in images:
            images[path] = bpy.data.images.load(path)
        t = mat.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = images[path]
        mat.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
        mat.node_tree.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        mat.blend_method = "CLIP"
        mat.alpha_threshold = 0.5
    elif m["name"]:
        b.inputs["Base Color"].default_value = (0.5, 0.5, 0.5, 1)
    return mat


for job in jobs:
    d = np.load(job["mesh"])
    p = d["positions"].astype(np.float64)
    mesh = bpy.data.meshes.new("veh")
    mesh.from_pydata(p.tolist(), [], d["faces"].tolist())
    mesh.update()
    obj = bpy.data.objects.new("veh", mesh)
    scene.collection.objects.link(obj)
    nmat = len(job["mats"])
    for m in job["mats"]:
        obj.data.materials.append(make_material(m))
    mesh.polygons.foreach_set("material_index", np.clip(d["face_mat"], 0, nmat - 1).astype(np.int32))
    lv = np.zeros(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", lv)
    uvs = d["uvs"].astype(np.float32).copy()
    uvs[:, 1] = 1 - uvs[:, 1]
    mesh.uv_layers.new(name="uv").data.foreach_set("uv", uvs[lv].ravel())
    mesh.shade_smooth()
    lo, hi = p.min(0), p.max(0)
    center = Vector(((lo + hi) / 2).tolist())
    size = float(max(hi - lo))
    out = Path(job["out"])
    out.mkdir(parents=True, exist_ok=True)
    # camera directions (from the car): front-left-above 3/4, pure side, top
    views = [("ThreeQuarter", Vector((-0.75, 0.9, 0.55))), ("Side", Vector((-1, 0, 0.05))),
             ("Top", Vector((0, 0.001, 1)))]
    for label, direction in views:
        cam.location = center + direction.normalized() * size * 3
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = size * 1.15
        scene.render.filepath = str(out / f"{label}.png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(obj)
    print("RENDER_DONE", job["name"], flush=True)
print("RENDER_ALL_DONE", flush=True)
