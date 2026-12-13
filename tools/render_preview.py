"""Render the packaged Highway deck, with and without its cargo model."""
from pathlib import Path
from math import pi
import re
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
media, w900_media, output = (Path(arg).resolve() for arg in args[:3])
extended = "--extended" in args
with_tractor = "--tractor" in args
crates = "--crates" in args
hardware = "--hardware" in args
tail_detail = "--tail-detail" in args
packed = extended or "--packed" in args
output.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, texture=None):
    paint = bpy.data.materials.new(name)
    paint.diffuse_color = (*color, 1)
    if texture:
        paint.use_nodes = True
        image = paint.node_tree.nodes.new("ShaderNodeTexImage")
        image.image = bpy.data.images.load(str(texture))
        paint.node_tree.nodes.active = image
    return paint


def load_model(name, texture_name=None, mesh_dir=None):
    lines = ((mesh_dir or media / "models_X") / (name + ".x")).read_text(encoding="ascii").splitlines()
    n = int(lines[2].strip(";"))
    coords = [tuple(map(float, line.rstrip(";,").split(";"))) for line in lines[3:3+n]]
    verts = [(px, pz, py) for px, py, pz in coords]
    count = int(lines[n+3].strip(";"))
    faces = [tuple(reversed(tuple(map(int, line.split(";")[1].split(",")))))
             for line in lines[n+4:n+4+count]]
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    uv_start = lines.index("MeshTextureCoords {") + 2
    coords = [tuple(map(float, line.rstrip(";,").split(";"))) for line in lines[uv_start:uv_start+n]]
    uv = data.uv_layers.new()
    for loop in data.loops:
        u, v = coords[loop.vertex_index]
        uv.data[loop.index].uv = (u, 1-v)
    normal_start = lines.index("MeshNormals {") + 2
    normal_count = int(lines[normal_start-1].strip(";"))
    normals = [tuple(map(float, line.rstrip(";,").split(";")))
               for line in lines[normal_start:normal_start+normal_count]]
    normal_faces = lines[normal_start+normal_count+1:normal_start+normal_count+1+count]
    corners = []
    for line in normal_faces:
        for index in reversed(tuple(map(int, line.split(";")[1].split(",")))):
            nx, ny, nz = normals[index]
            corners.append((nx, nz, ny))
    for face in data.polygons:
        face.use_smooth = True
    data.normals_split_custom_set(corners)
    instance = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(instance)
    texture = media / "textures/Vehicles" / ((texture_name or name) + ".png")
    instance.data.materials.append(material(name, (.27,.29,.28), texture))
    return instance


def wheel_mesh(asset, paint):
    wheel_path = w900_media / "models_x/vehicles" / (asset + ".fbx")
    bpy.ops.import_scene.fbx(filepath=str(wheel_path), global_scale=100)
    source, = [obj for obj in bpy.context.selected_objects if obj.type == "MESH"]
    mesh = source.data.copy()
    mesh.transform(source.matrix_world)
    mesh.materials.clear()
    mesh.materials.append(paint)
    bpy.data.objects.remove(source, do_unlink=True)
    return mesh


def load_wheels(empty_offset):
    source = load_model("AcesHighwayDualWheel")
    mesh = source.data
    bpy.data.objects.remove(source, do_unlink=True)
    script = (media / "scripts/AcesW900AircraftTrailer.txt").read_text(encoding="utf-8")
    wells = re.findall(r"wheel (\w+)\s*\{[^}]*offset =\s*([^,]+)", script)
    wells = wells[-4:] if extended else wells[:4]
    wheel_scales = {
        name: float(scale)
        for name, scale in re.findall(
            r"part Tire(FrontLeft|FrontRight|RearLeft|RearRight)\s*\{\s*"
            r"model InflatedTirePlusWheel \{ file = Base\.AcesHighwayDualWheel, scale = ([\d.]+)", script
        )
    }
    assert len(wells) == len(wheel_scales) == 4
    empty_wheels = []
    for name, offset in wells:
        x, y, z = map(float, offset.split())
        scale = wheel_scales[name]
        wheel = bpy.data.objects.new("Highway " + name, mesh)
        wheel.location = (x, z, y)
        wheel.scale = (scale, scale, scale)
        bpy.context.collection.objects.link(wheel)
        copy = wheel.copy()
        copy.location.x += empty_offset
        bpy.context.collection.objects.link(copy)
        empty_wheels.append(copy)
    return empty_wheels


def load_sleeper(wheel_paint):
    script = (w900_media / "scripts/vehicles/vehicles_rSemiTruck.txt").read_text()
    body_scale = float(re.search(r"file = Rotators.SemiTruckBase,\s*scale = ([\d.]+)", script)[1])
    coupling = re.search(r"attachment trailerTruck\s*\{\s*offset = ([^,]+)", script)[1]
    pin = 8.40 if extended else 7.12
    _, _, tractor_pin = map(float, coupling.split())
    frame = Vector((0, pin - tractor_pin*body_scale, .81))

    body_path = w900_media / "models_x/vehicles/vehicles_SemiTruck_Body.fbx"
    tex = w900_media / "textures/vehicles/Trucks/vehicles_rSemiTruck_Black.png"
    black = material("W900 factory black", (.07,.07,.07), tex)
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.fbx(filepath=str(body_path), use_anim=False)
    imported = {obj.name: obj for obj in bpy.context.scene.objects if obj not in before}
    tractor = []
    # Use the FBX's original mesh coordinates for the closed hood and
    # locker doors. Their armature rest transforms put these pieces off the cab.
    body_transform = Matrix.Rotation(pi/2, 4, "X") @ Matrix.Scale(.01*body_scale, 4)
    for name in ("Body", "Hood", "TrunkLeft", "TrunkRight", "GasTank", "Muffler2"):
        mesh = imported[name + "_mesh"].data.copy()
        mesh.transform(body_transform)
        mesh.materials.clear()
        mesh.materials.append(black)
        part = bpy.data.objects.new("W900 sleeper " + name, mesh)
        bpy.context.collection.objects.link(part)
        part.location = frame
        tractor.append(part)
    for obj in imported.values():
        bpy.data.objects.remove(obj, do_unlink=True)

    front = wheel_mesh("vehicles_SemiTruck_Wheel", wheel_paint)
    rear = wheel_mesh("vehicles_SemiTruck_Wheel_Double", wheel_paint)
    for station, mesh in ((2.51, front), (-1.49, rear), (-2.53, rear)):
        for side in (-1,1):
            wheel = bpy.data.objects.new("W900 tractor wheel", mesh)
            bpy.context.collection.objects.link(wheel)
            wheel.location = (side*.76*body_scale, frame.y+station*body_scale, -.272)
            wheel.scale = (side*body_scale,body_scale,body_scale)
            tractor.append(wheel)
    return tractor


def box(name, center, scale, paint):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = scale
    obj.data.materials.append(paint)


deck_name = "AcesW900ExtendedDeck" if extended else "AcesW900AircraftDeck"
deck = load_model(deck_name, "AcesW900DeckBody")
for side in ("L","R"):
    lid = load_model(deck_name+"Lid"+side+"Closed", "AcesW900DeckBody")
    lid.parent = deck
if crates:
    load_model("AcesW900CratedAircraft", "AcesW900AircraftDeck",
               Path(__file__).resolve().parents[1] / "build/cargo-previews/assets")
elif packed:
    load_model("AcesW900PackedF16" if extended else "AcesW900PackedF16Standard", "AcesW900PackedCargo")
else:
    load_model("AcesW900AssembledF16", "AcesW900PackedCargo")
empty = deck.copy()
empty.name = "Empty semitrailer"
bpy.context.collection.objects.link(empty)
empty.location.x = -8.7
empty_wheels = load_wheels(empty.location.x)
for lid in deck.children:
    copy = lid.copy()
    bpy.context.collection.objects.link(copy)
    copy.parent = empty
    empty_wheels.append(copy)
tractor = []
if with_tractor:
    wheel_texture = w900_media / "textures/vehicles/Trucks/vehicles_rSemiTruck_Wheel.png"
    wheel_paint = material("W900 wheels", (.11,.11,.11), wheel_texture)
    tractor = load_sleeper(wheel_paint)
pavement = material("Concrete", (.23,.24,.23))
box("Concrete apron", (0,0,-.89 if hardware else -.778), (200,200,.10), pavement)
ground = bpy.context.object

bpy.ops.object.camera_add()
camera = bpy.context.object
scene = bpy.context.scene
scene.camera = camera
scene.render.engine = "BLENDER_WORKBENCH"
scene.view_settings.view_transform = "Standard"
scene.view_settings.exposure = .75
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
shade = scene.display.shading
shade.light = "STUDIO"
shade.color_type = "TEXTURE"
shade.show_shadows = True
shade.show_cavity = True
shade.cavity_type = "BOTH"
shade.show_object_outline = True
camera.data.type = "ORTHO"
views = (
    ("01-empty-and-loaded", (7,-18,14), (-3.4,0,1.25), 23.0, (1680,1200), True),
    ("02-loaded-detail", (12,10,7.5), (0,0,1.30), 18.5, (1560,1080), False),
    ("03-cover-scene", (10,11,9), (0,0,2.40), 17.5, (960,960), False),
)
if extended:
    views = (
        ("01-empty-and-loaded", (10,-17,15), (-3.8,0,1.1), 25, (1710,1200), True),
        ("02-packed-detail", (13,6,7.5), (0,0,1.4), 19.5, (1710,1090), False),
        ("03-aft-detail", (-12,-16,10), (0,0,1), 19.5, (1550,1050), False),
        ("04-cover-scene", (10,12,14), (0,.35,2.4), 17.0, (960,960), False),
        ("05-icon-scene", (9,10,13), (0,.25,1.1), 16.5, (768,768), False),
        ("06-tail-tie-downs", (6,-13,5.5), (0,-4.93,1.0), 7.2, (1200,900), False),
        ("07-wing-tie-downs", (7,13,5.5), (0,5.63,1.0), 7.6, (1200,900), False),
    )
tractor_views = ()
if tractor:
    tractor_views = (
        ("08-w900-sleeper-rig", (15,18,10), (0,3.7,1.3), 25.5, (1820,1150), False),
        ("09-w900-sleeper-coupling", (11,18,7), (0,8.6,1.15), 12.0, (1440,1000), False),
        ("10-w900-sleeper-rear", (-15,-16,11), (0,3.45,1.25), 25.0, (1820,1150), False),
        ("11-w900-sleeper-profile", (18,3.65,7.0), (0,3.65,1.15), 24.0, (1820,850), False),
        ("12-rig-cover-scene", (13,18,15), (0,3.65,3.05), 22.8, (960,960), False),
        ("13-rig-icon-scene", (12,15,14), (0,3.65,1.45), 23.0, (768,768), False),
    )
if crates:
    views = () if tractor else (("crates-on-platform", (12,10,7.5), (0,0,1.30), 18.5, (1560,1080), False),)
    if tractor:
        tractor_views = (("crates-on-road-train", (15,18,10), (0,3.7,1.3), 25.5, (1820,1150), False),)
if hardware:
    views = (
        ("left-spare-and-fender", (10,-9,2.1), (0,-3.15,-.10), 8.5, (1500,800), False),
        ("right-toolbox-and-fender", (-10,-8,2.2), (0,-1.9,-.1), 10, (1500,800), False),
    )
if tail_detail:
    views = (("nozzle-detail", (2.2,-9.6,2.1), (0,-5.3,2.25), 5.75, (1280,800), False),)
tractor_view_names = {view[0] for view in tractor_views}
for name, position, focus, width, resolution, show_empty in views + tractor_views:
    for part in (empty, *empty_wheels):
        part.hide_render = not show_empty
    for part in tractor:
        part.hide_render = name not in tractor_view_names
    ground.hide_render = name.endswith("-icon-scene")
    scene.render.film_transparent = ground.hide_render
    camera.location = position
    camera.rotation_euler = (Vector(focus)-camera.location).to_track_quat("-Z","Y").to_euler()
    camera.data.ortho_scale = width
    scene.render.resolution_x, scene.render.resolution_y = resolution
    scene.render.filepath = str(output / (name+".png"))
    bpy.ops.render.render(write_still=True)
