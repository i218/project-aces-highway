"""Bake the disassembled aircraft into the Highway road transport pose."""
from array import array
from math import radians
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

media = Path(sys.argv[-1]).resolve()
atlas_cols, atlas_rows, tile = 4, 4, 384
materials = {}
swatches = {
    "Frame": (.19, .23, .19, 1), "Root": (.20,.21,.22,1), "Wood": (.31, .22, .12, 1),
    "Olive canvas": (.27,.32,.17,1), "Canvas binding": (.12,.15,.07,1),
    "Lashing": (.63, .45, .23, 1), "Anchor": (.47,.49,.46,1),
}


def save_model(name, triangles):
    vertices, normals, uvs = [], [], []
    for corners in triangles:
        for point, normal, uv, material in reversed(corners):
            x, y, z = point
            nx, ny, nz = normal
            vertices.append((x, z, y))
            normals.append((nx, nz, ny))
            index = materials.setdefault(material, len(materials))
            u = (min(1, max(0, uv[0]))*(tile-4)+2+index%atlas_cols*tile)/(atlas_cols*tile)
            v = (min(1, max(0, uv[1]))*(tile-4)+2+index//atlas_cols*tile)/(atlas_rows*tile)
            uvs.append((u, 1-v))
    count = len(vertices)//3

    def vectors(rows):
        for i, row in enumerate(rows):
            yield ";".join(f"{value:.6f}" for value in row) + (";;" if i+1 == len(rows) else ";,")

    faces = [f"3;{i*3},{i*3+1},{i*3+2};" + (";" if i+1 == count else ",") for i in range(count)]
    lines = ["xof 0303txt 0032", f"Mesh {name} {{",f"{len(vertices)};",*vectors(vertices),
             f"{count};",*faces,"MeshNormals {",f"{len(normals)};",*vectors(normals),
             f"{count};",*faces,"}","MeshTextureCoords {",f"{len(uvs)};",*vectors(uvs),"}","}"]
    (media/"models_X"/(name+".x")).write_text("\n".join(lines)+"\n",encoding="ascii",newline="\n")
    print(name, count, "triangles")


def object_triangles(obj, transform, label=None):
    data = obj.data
    data.calc_loop_triangles()
    uv = data.uv_layers.active
    points = [transform @ v.co for v in data.vertices]
    normal_transform = transform.to_3x3().inverted().transposed()
    normals = [(normal_transform @ n.vector).normalized() for n in data.corner_normals]
    for face in data.loop_triangles:
        material = label or data.materials[face.material_index].name
        if material in {"Exposed wing root", "Exposed attachment"}:
            material = "Root"
        yield [(points[data.loops[i].vertex_index], normals[i],
                uv.data[i].uv if uv else (.5,.5), material) for i in face.loops]


def group(name):
    return [obj for obj in bpy.data.collections[name].all_objects if obj.type == "MESH"]


def transformed(objects, transform):
    return [tri for obj in objects for tri in object_triangles(obj, transform @ obj.matrix_world)]


def bounds(objects, transform):
    coordinates = [transform @ obj.matrix_world @ vertex.co for obj in objects for vertex in obj.data.vertices]
    return [(min(v[i] for v in coordinates), max(v[i] for v in coordinates)) for i in range(3)]


def packed(objects, rotation, y, z):
    (x0,x1), (y0,y1), (z0,_) = bounds(objects, rotation)
    assert x1-x0 <= 4.25
    assert y-(y1-y0)/2 > -6.65 and y+(y1-y0)/2 < 8.01
    transform = Matrix.Translation((-(x0+x1)/2, y-(y0+y1)/2, z-z0)) @ rotation
    return transformed(objects, transform)


def step(center, size, label, rotation=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    transform = Matrix.Translation(center)
    if rotation is not None:
        transform @= rotation
    transform @= Matrix.Diagonal((*size, 1))
    result = list(object_triangles(obj, transform, label))
    bpy.data.objects.remove(obj, do_unlink=True)
    return result


def crossbar(start, end):
    a,b = Vector(start),Vector(end)
    along = b-a
    return step((a+b)/2, (.034,.034,along.length+.018), "Lashing", along.to_track_quat("Z","Y").to_matrix().to_4x4())


def tie_down_eye(x, station, z):
    bpy.ops.mesh.primitive_torus_add(major_segments=12, minor_segments=6,
                                     major_radius=.065, minor_radius=.015)
    obj = bpy.context.object
    transform = Matrix.Translation((x,station,z)) @ Matrix.Rotation(radians(90),4,"X")
    result = list(object_triangles(obj, transform, "Anchor"))
    bpy.data.objects.remove(obj, do_unlink=True)
    return result


def lashing(triangles, station, span, anchor_z=.465):
    # Trace the upper envelope from one deck anchor to the other.
    section = [(-span,anchor_z), (span,anchor_z)]
    for tri in triangles:
        for a,b in zip(tri, tri[1:]+tri[:1]):
            p,q = a[0],b[0]
            if (p.y-station)*(q.y-station)<0:
                point = p.lerp(q,(station-p.y)/(q.y-p.y))
                section.append((point.x,point.z+.035))
    assert len(section) > 2 and max(abs(x) for x,_ in section) <= span
    upper = []
    for point in sorted(set(section)):
        while len(upper) >= 2:
            a,b = upper[-2:]
            turn = (b[0]-a[0])*(point[1]-a[1])-(b[1]-a[1])*(point[0]-a[0])
            if turn < -.0005:
                break
            upper.pop()
        upper.append(point)
    return [triangle for a,b in zip(upper,upper[1:]) for triangle in
            crossbar((a[0],station,a[1]),(b[0],station,b[1]))]


def bvh(triangles):
    points = [p for row in triangles for p,_,_,_ in row]
    return BVHTree.FromPolygons(points, [(i,i+1,i+2) for i in range(0,len(points),3)], all_triangles=True)


def rack_lashing(package, station, span):
    fittings = step((0,station,.463),(2*span+.18,.19,.10),"Frame")
    for x in (-span,span):
        fittings += step((x,station,.535),(.19,.14,.06),"Frame")
        fittings += tie_down_eye(x,station,.595)
    return fittings + lashing(package, station, span, .65)


def side_lashing(package, station, span):
    fittings = []
    for x in (-span,span):
        fittings += step((x,station,.384),(.245,.32,.09),"Frame")
        fittings += step((x,station,.504),(.16,.18,.23),"Frame")
        fittings += tie_down_eye(x,station,.656)
    return fittings + lashing(package, station, span, .712)


def save_atlas(texture_name):
    assert len(materials) <= atlas_cols*atlas_rows
    width,height = atlas_cols*tile,atlas_rows*tile
    pixels = array("f", [0]) * (width*height*4)
    for name,index in materials.items():
        if name in swatches:
            patch = array("f",swatches[name])*(tile*tile)
        else:
            material = bpy.data.materials[name]
            image = next(node.image for node in material.node_tree.nodes if node.type == "TEX_IMAGE")
            image.scale(tile,tile)
            patch = array("f",[0])*(tile*tile*4)
            image.pixels.foreach_get(patch)
        for row in range(tile):
            destination = ((index//atlas_cols*tile+row)*width + index%atlas_cols*tile)*4
            pixels[destination:destination+tile*4] = patch[row*tile*4:(row+1)*tile*4]
    atlas = bpy.data.images.new(texture_name,width,height,alpha=False)
    atlas.pixels.foreach_set(pixels)
    atlas.filepath_raw = str(media/"textures/Vehicles"/(texture_name+".png"))
    atlas.file_format = "PNG"
    atlas.save()


def wheel_supports(fore):
    supports = []
    # Contact points of the three wheels in the transport source.
    for x, station, radius, width in ((-1.221,-.512,.304,.38), (1.233,-.512,.304,.38), (-.034,3.074,.23,.25)):
        y = station + fore
        supports += step((x,y,.456),(width+.12,2*radius+.16,.108),"Wood")
        for direction in (-1,1):
            pitch = Matrix.Rotation(direction*radians(25),4,"X")
            supports += step((x,y+direction*(radius-.037),.559),(width,.11,.11),"Wood",pitch)
    return supports


def build_assembled():
    transform = Matrix.Translation((0,-.88,.51))
    body = transformed(group("Aircraft"), transform)
    assemblies = ("Left wing assembly", "Right wing assembly",
                  "Left stabilizer assembly", "Right stabilizer assembly", "Vertical tail assembly")
    cargo = body + [tri for name in assemblies for tri in transformed(group(name), transform)]
    for rail in (-1.06,1.06):
        cargo += step((rail,.31,.451),(.20,5.95,.102),"Wood")
    for station in (-2.62,1.94,2.91):
        cargo += step((0,station,.478),(2.81,.41,.052),"Wood")
    cargo += wheel_supports(-.88)
    for station in (4.25,-3.95):
        cargo += lashing(body,station,1.61,.49)
        for x in (-1.61,1.61):
            cargo += tie_down_eye(x,station,.45)
    save_model("AcesW900AssembledF16", cargo)


def build_f16(extended):
    fore = 0 if extended else -.88
    wing = 5.66 if extended else 4.86
    tail = -4.88 if extended else -4.72
    deck_span = 2.01 if extended else 1.69
    body = transformed(group("Aircraft"), Matrix.Translation((0,fore,.51)))
    wing_angle = 0 if extended else radians(36)
    parts = [
        packed(group("Left wing assembly"), Matrix.Rotation(wing_angle,4,"Y"), wing, .53),
        packed(group("Right wing assembly"), Matrix.Rotation(wing_angle,4,"Y") @ Matrix.Rotation(radians(180),4,"Z"), wing+.01, .92),
        packed(group("Left stabilizer assembly"), Matrix.Rotation(radians(90),4,"Z"), tail, .49),
        packed(group("Right stabilizer assembly"), Matrix.Rotation(radians(-90),4,"Z"), tail, .70),
        packed(group("Vertical tail assembly"), Matrix.Rotation(radians(90),4,"Y"), tail, .91),
    ]
    airframe = bvh(body)
    for part in parts:
        assert not airframe.overlap(bvh(part)), "Stowed assembly intersects the fuselage or landing gear"
    cargo = body + [tri for part in parts for tri in part]
    cargo += wheel_supports(fore)
    for rail in (-1.07,1.07):
        cargo += step((rail,.85+fore,.453), (.20,3.45,.106), "Wood")
        cargo += step((rail,wing,.455), (.19,4.10 if extended else 3.70,.11), "Frame")
        cargo += step((rail,tail,.443), (.19,3.3,.086), "Frame")
    for y in (-.52,3.08):
        cargo += step((0,y+fore,.482),(2.91,.51,.057),"Wood")
    for y in (wing-1.45,wing+1.44):
        cargo += step((0,y,.492),(2*deck_span-.12,.16,.08),"Wood")
    for y in (tail-1.12,tail+1.18):
        cargo += step((0,y,.462),(2.90,.15,.095),"Wood")
    for y in (1.42,-2.92):
        cargo += lashing(body, y+fore, deck_span-.09)
        for x in (-deck_span+.09,deck_span-.09):
            cargo += step((x,y+fore,.442),(.21,.17,.084),"Frame")
    wings = parts[0]+parts[1]
    tail = parts[2]+parts[3]+parts[4]
    # Each package has one strap tied to its rack and one to the side rails.
    wing_fittings = rack_lashing(wings, wing-1.31, deck_span-.08) + side_lashing(wings, wing+1.31, deck_span)
    assert not airframe.overlap(bvh(wing_fittings)), "Wing tie-downs intersect the fuselage or landing gear"
    cargo += wing_fittings
    cargo += rack_lashing(tail, -4.72, 1.53) + side_lashing(tail, -5.46, deck_span)
    save_model("AcesW900PackedF16" if extended else "AcesW900PackedF16Standard", cargo)


if __name__ == "__main__":
    build_assembled()
    build_f16(True)
    build_f16(False)
    save_atlas("AcesW900PackedCargo")
