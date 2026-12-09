"""Blender worker: decimate a skinned ped mesh while keeping UVs, materials and bone weights.

Usage: blender -b --factory-startup --python-exit-code 1 -P blender_decimate.py -- in.npz out.npz target_tris
Input npz: positions (nv,3), faces (nt,3), face_mat (nt,), uvs (nv,2), bone_idx (nv,4), bone_w (nv,4), num_mats.
Output npz: same keys for the reduced mesh (per-vertex UV, so seam vertices are split again).
"""
import sys

import bmesh
import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
src, dst, target = args[0], args[1], int(args[2])
d = np.load(src)
pos, faces, fmat, uvs = d["positions"], d["faces"], d["face_mat"], d["uvs"]
bidx, bw, num_mats = d["bone_idx"], d["bone_w"], int(d["num_mats"])

bpy.ops.wm.read_factory_settings(use_empty=True)
mesh = bpy.data.meshes.new("ped")
mesh.from_pydata(pos.tolist(), [], faces.tolist())
mesh.update()
obj = bpy.data.objects.new("ped", mesh)
bpy.context.scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)

for m in range(num_mats * 2):  # second half: double-sided copies of each material
    obj.data.materials.append(bpy.data.materials.new(f"m{m}"))
mesh.polygons.foreach_set("material_index", fmat.astype(np.int32))

uv = mesh.uv_layers.new(name="uv")
loop_vert = np.zeros(len(mesh.loops), np.int32)
mesh.loops.foreach_get("vertex_index", loop_vert)
uv.data.foreach_set("uv", uvs[loop_vert].astype(np.float32).ravel())

import time
t0 = time.time()
for i in range(int(bidx.max()) + 1):
    obj.vertex_groups.new(name=str(i))

# Weights go in through the bmesh deform layer: per-vertex vertex_groups.add() calls are far
# too slow on 50k+ vertex meshes.
bm = bmesh.new()
bm.from_mesh(mesh)
deform = bm.verts.layers.deform.verify()
bm.verts.ensure_lookup_table()
for v in range(len(pos)):
    dv = bm.verts[v][deform]
    for k in range(4):
        w = float(bw[v, k])
        if w > 0:
            b = int(bidx[v, k])
            dv[b] = dv.get(b, 0.0) + w
print(f"weights {time.time() - t0:.1f}s", flush=True)

# Weld the vertices the RW exporter duplicated along UV seams so the decimator sees one
# connected surface and cannot open cracks. UVs stay per loop, so seams are kept.
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)

# Converted models are full of double-sided faces (the same triangle twice, reversed) and
# slivers that collapse to nothing once welded. Both make the collapse decimator crawl or hang.
# Keep one face per vertex set; flag the double-sided ones by moving them to material + num_mats
# so the export can rebuild the back face after decimation.
print(f"weld {time.time() - t0:.1f}s", flush=True)
bm.verts.index_update()
bm.faces.ensure_lookup_table()
by_verts, doomed = {}, []
for f in bm.faces:
    ids = [v.index for v in f.verts]
    key = frozenset(ids)
    if len(key) < 3:
        doomed.append(f)
        continue
    keep = by_verts.get(key)
    if keep is None:
        by_verts[key] = f
        continue
    k_ids = [v.index for v in keep.verts]
    i = k_ids.index(ids[0])
    same_winding = len(ids) == len(k_ids) and k_ids[(i + 1) % len(k_ids)] == ids[1]
    if not same_winding and keep.material_index < num_mats:
        keep.material_index += num_mats
    doomed.append(f)
bmesh.ops.delete(bm, geom=doomed, context="FACES_ONLY")
print(f"cleanup removed {len(doomed)} faces, double-sided {sum(f.material_index >= num_mats for f in bm.faces)}", flush=True)
bm.to_mesh(mesh)
bm.free()
mesh.update()
print(f"weld {time.time() - t0:.1f}s", flush=True)

tris_now = len(mesh.polygons)
ratio = min(1.0, target / max(1, tris_now))
mod = obj.modifiers.new("dec", "DECIMATE")
mod.decimate_type = "COLLAPSE"
mod.ratio = ratio
mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=mod.name)
mesh = obj.data
mesh.calc_loop_triangles()
print(f"decimate {time.time() - t0:.1f}s", flush=True)

# Split vertices again by (vertex, uv) so RenderWare gets one UV per vertex.
nl = len(mesh.loops)
lv = np.zeros(nl, np.int32); mesh.loops.foreach_get("vertex_index", lv)
luv = np.zeros(nl * 2, np.float32); mesh.uv_layers["uv"].data.foreach_get("uv", luv); luv = luv.reshape(-1, 2)
key = np.concatenate([lv[:, None].astype(np.float64), np.round(luv.astype(np.float64), 6)], 1)
uniq, inverse = np.unique(key, axis=0, return_inverse=True)
inverse = inverse.reshape(-1)
src_vert = uniq[:, 0].astype(np.int64)

co = np.zeros(len(mesh.vertices) * 3, np.float32); mesh.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
nrm = np.zeros(len(mesh.vertices) * 3, np.float32); mesh.vertices.foreach_get("normal", nrm); nrm = nrm.reshape(-1, 3)

names = {g.index: int(g.name) for g in obj.vertex_groups}
out_idx = np.zeros((len(mesh.vertices), 4), np.uint8)
out_w = np.zeros((len(mesh.vertices), 4), np.float32)
bm = bmesh.new()
bm.from_mesh(mesh)
deform = bm.verts.layers.deform.verify()
bm.verts.ensure_lookup_table()
for v in bm.verts:
    inf = sorted(((w, names[g]) for g, w in v[deform].items() if w > 1e-4), reverse=True)[:4]
    total = sum(w for w, _ in inf)
    if total <= 0:
        continue
    for k, (w, b) in enumerate(inf):
        out_idx[v.index, k] = b
        out_w[v.index, k] = w / total
bm.free()
print(f"export {time.time() - t0:.1f}s", flush=True)

tri_loops = np.zeros(len(mesh.loop_triangles) * 3, np.int32)
mesh.loop_triangles.foreach_get("loops", tri_loops)
tri_mat = np.zeros(len(mesh.loop_triangles), np.int32)
mesh.loop_triangles.foreach_get("material_index", tri_mat)

out_faces = inverse[tri_loops].reshape(-1, 3)
double = tri_mat >= num_mats
tri_mat = np.where(double, tri_mat - num_mats, tri_mat)
# Rebuild the back side of double-sided faces (reversed winding, same vertices).
out_faces = np.concatenate([out_faces, out_faces[double][:, ::-1]])
tri_mat = np.concatenate([tri_mat, tri_mat[double]])

np.savez(
    dst,
    positions=co[src_vert], normals=nrm[src_vert], uvs=uniq[:, 1:3].astype(np.float32),
    faces=out_faces, face_mat=tri_mat,
    bone_idx=out_idx[src_vert], bone_w=out_w[src_vert],
    welded_tris=tris_now,
)
print(f"DECIMATE_DONE tris {tris_now} -> {len(tri_mat)} verts {len(src_vert)}", flush=True)
