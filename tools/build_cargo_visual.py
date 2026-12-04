"""Bake the covered F-16, pallet and tie-downs for the road carrier."""
from collections import Counter
import bpy
import sys
from pathlib import Path

rail_media, media = map(Path, sys.argv[-2:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(rail_media/"models_X/AcesRail/AcesRailFlatcarAircraft.fbx"))
mesh = next(obj for obj in bpy.context.scene.objects if obj.type == "MESH")
mesh.data.calc_loop_triangles()
uv = mesh.data.uv_layers.active.data
tie_downs = {16, 30}
visible = {8, 9, 10, 19, 20, 21, 22, 28} | tie_downs
columns = Counter()
vertices = []
normals = []
uvs = []
for face in mesh.data.loop_triangles:
    column = int(uv[face.loops[0]].uv.x * 64)
    if column not in visible:
        continue
    columns[column] += 1
    for i in reversed(face.loops):
        loop = mesh.data.loops[i]
        p = mesh.matrix_world @ mesh.data.vertices[loop.vertex_index].co
        n = (mesh.matrix_world.to_3x3() @ mesh.data.corner_normals[i].vector).normalized()
        vertices.append((p.x*1.05, (p.z-1.157)*1.05+.400, p.y*1.05))
        normals.append((n.x,n.z,n.y))
        u,v = uv[i].uv
        uvs.append((u,1-v))
assert vertices and min(v[2] for v in vertices) > -6.84 and max(v[2] for v in vertices) < 6.84
assert tie_downs <= columns.keys(), "Railroaded cargo mesh is missing tie-down geometry"

def coordinates(coords):
    for i, pos in enumerate(coords):
        yield ";".join(f"{n:.6f}" for n in pos)+(";;" if i == len(coords)-1 else ";,")

faces = [f"3;{i},{i+1},{i+2};"+(";" if i+3 == len(vertices) else ",") for i in range(0,len(vertices),3)]
out=["xof 0303txt 0032","Mesh AcesW900CoveredF16 {", f"{len(vertices)};",*coordinates(vertices),
     f"{len(faces)};",*faces,"MeshNormals {",f"{len(normals)};",*coordinates(normals),
     f"{len(faces)};",*faces,"}","MeshTextureCoords {",f"{len(uvs)};",*coordinates(uvs),"}","}"]
(media/"models_X/AcesW900CoveredF16.x").write_text("\n".join(out)+"\n",encoding="ascii",newline="\n")
atlas_file = rail_media/"textures/Body/AcesRailFlatcarCargo200.png"
atlas = bpy.data.images.load(str(atlas_file))
# The rail shader uses alpha as material data. The road load is fully opaque.
atlas.alpha_mode = "CHANNEL_PACKED"
pixels = list(atlas.pixels)
pixels[3::4] = [1.0] * (len(pixels) // 4)
atlas.pixels.foreach_set(pixels)
atlas.filepath_raw = str(media/"textures/Vehicles/AcesW900CoveredF16.png")
atlas.save()
print("Baked", len(faces), "cargo triangles, including", sum(columns[key] for key in tie_downs), "tie-down triangles")
