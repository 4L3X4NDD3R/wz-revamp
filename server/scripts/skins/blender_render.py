"""Blender worker: render textured ped meshes from fixed views.

Usage: blender -b --factory-startup --python-exit-code 1 -P blender_render.py -- jobs.json
jobs.json: [{"mesh": "x.npz", "textures": {"0": "tex.png", ...}, "out": "dir"}]
Mesh npz: positions (RW mesh space: X up), faces, face_mat, uvs.
"""
import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

VIEWS = [("Front", 0), ("ThreeQuarter", 35), ("Side", 90), ("Back", 180)]

jobs = json.loads(Path(sys.argv[sys.argv.index("--") + 1]).read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.render.resolution_x, scene.render.resolution_y = 480, 760
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.33, 0.30, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.4

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 2.2
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
scene.collection.objects.link(cam)
scene.camera = cam

images = {}


def material_for(path):
    mat = bpy.data.materials.new("mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.9
    if not path:
        bsdf.inputs["Base Color"].default_value = (0.5, 0.5, 0.5, 1)
        return mat
    if path not in images:
        images[path] = bpy.data.images.load(path)
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = images[path]
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.node_tree.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    mat.blend_method = "CLIP"
    mat.alpha_threshold = 0.5
    return mat


for job in jobs:
    d = np.load(job["mesh"])
    p = d["positions"].astype(np.float64)
    verts = np.column_stack([-p[:, 2], p[:, 1], p[:, 0]])   # RW ped space (X up) -> Blender Z up
    mesh = bpy.data.meshes.new("ped")
    mesh.from_pydata(verts.tolist(), [], d["faces"].tolist())
    mesh.update()
    obj = bpy.data.objects.new("ped", mesh)
    scene.collection.objects.link(obj)
    nmat = int(d["face_mat"].max()) + 1
    for m in range(nmat):
        obj.data.materials.append(material_for(job["textures"].get(str(m))))
    mesh.polygons.foreach_set("material_index", d["face_mat"].astype(np.int32))
    lv = np.zeros(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", lv)
    uvs = d["uvs"].astype(np.float32).copy()
    uvs[:, 1] = 1 - uvs[:, 1]
    mesh.uv_layers.new(name="uv").data.foreach_set("uv", uvs[lv].ravel())
    mesh.shade_smooth()

    center = Vector(((verts[:, 0].max() + verts[:, 0].min()) / 2, (verts[:, 1].max() + verts[:, 1].min()) / 2,
                     (verts[:, 2].max() + verts[:, 2].min()) / 2))
    height = verts[:, 2].max() - verts[:, 2].min()
    out = Path(job["out"]); out.mkdir(parents=True, exist_ok=True)
    for label, yaw in VIEWS:
        a = math.radians(yaw)
        cam.location = center + Vector((math.sin(a) * 5, math.cos(a) * 5, 0))
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = height * 1.08
        scene.render.filepath = str(out / f"{label}.png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(obj)
    print("RENDER_DONE", job["out"], flush=True)
print("RENDER_ALL_DONE", flush=True)
