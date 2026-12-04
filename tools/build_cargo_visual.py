"""Bake the covered F-16, pallet and tie-downs for the road carrier."""
from collections import Counter
import bpy
import sys
from pathlib import Path
from mathutils import Vector

rail_media, transport_source, media = map(Path, sys.argv[-3:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(rail_media/"models_X/AcesRail/AcesRailFlatcarAircraft.fbx"))
mesh = bpy.data.objects["AcesRailFlatcarAircraft"]
mesh.data.calc_loop_triangles()
uv = mesh.data.uv_layers.active.data
tie_downs = {16, 30}
visible = {8, 9, 10, 19, 20, 21, 22, 28} | tie_downs
columns = Counter()
vertices = []
normals = []
uvs = []
rail_nozzle = []


def append(point, normal, uv):
    p, n = point, normal
    vertices.append((p.x*1.05, (p.z-1.157)*1.05+.400, p.y*1.05))
    normals.append((n.x,n.z,n.y))
    uvs.append((uv[0],1-uv[1]))


for face in mesh.data.loop_triangles:
    column = int(uv[face.loops[0]].uv.x * 64)
    if column not in visible:
        continue
    columns[column] += 1
    for i in reversed(face.loops):
        loop = mesh.data.loops[i]
        p = mesh.matrix_world @ mesh.data.vertices[loop.vertex_index].co
        n = (mesh.matrix_world.to_3x3() @ mesh.data.corner_normals[i].vector).normalized()
        append(p, n, uv[i].uv)
        if column == 22:
            rail_nozzle.append(p)
assert vertices and min(v[2] for v in vertices) > -6.84 and max(v[2] for v in vertices) < 6.84
assert tie_downs <= columns.keys(), "Railroaded cargo mesh is missing tie-down geometry"

# Transfer the updated mounting ring using the two nozzle mouths as references.
ring_name = "Nozzle mounting ring"
with bpy.data.libraries.load(str(transport_source), link=False) as (source, loaded):
    loaded.objects = [name for name in source.objects if name == ring_name
                      or (name.startswith("VSC_F16MotionNozzlePetal") and name.endswith("_Detail03"))]
ring = next(obj for obj in loaded.objects if obj.name == ring_name)
petals = [obj for obj in loaded.objects if obj is not ring]
assert len(petals) == 12 and rail_nozzle


def extents(points):
    return [(min(v[axis] for v in points), max(v[axis] for v in points)) for axis in range(3)]


original = extents([obj.matrix_world @ vertex.co for obj in petals for vertex in obj.data.vertices])
target = extents(rail_nozzle)
scale = [(dst[1]-dst[0])/(src[1]-src[0]) for src,dst in zip(original,target)]
assert all(.6 < factor < 1.5 for factor in scale)
ring.data.calc_loop_triangles()
ring_column = 31
assert ring_column not in columns
for face in ring.data.loop_triangles:
    for i in reversed(face.loops):
        p = ring.matrix_world @ ring.data.vertices[ring.data.loops[i].vertex_index].co
        n = ring.matrix_world.to_3x3() @ ring.data.corner_normals[i].vector
        fitted = Vector(tuple(dst[0]+(p[a]-src[0])*scale[a] for a,(src,dst) in enumerate(zip(original,target))))
        adjusted_normal = Vector(tuple(n[a]/scale[a] for a in range(3))).normalized()
        append(fitted, adjusted_normal, ((ring_column+.5)/64, .5))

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
column_width = atlas.size[0] // 64
for y in range(atlas.size[1]):
    for x in range(ring_column*column_width, (ring_column+1)*column_width):
        i = (y*atlas.size[0]+x)*4
        pixels[i:i+3] = (.32,.30,.27)
atlas.pixels.foreach_set(pixels)
atlas.filepath_raw = str(media/"textures/Vehicles/AcesW900CoveredF16.png")
atlas.save()
print("Baked", len(faces), "cargo triangles, including", len(ring.data.loop_triangles), "mounting ring triangles")
