"""Generate the aircraft semitrailer mesh and deck material atlas."""
from pathlib import Path
import math
import sys
from PIL import Image
from bake_deck_finish import bake_deck_finish

root = Path(__file__).resolve().parents[1]
media = Path(sys.argv[sys.argv.index("--media")+1]) if "--media" in sys.argv else root / "Contents/mods/AcesW900/42/media"
extended = "--extended" in sys.argv
crated = "--crated" in sys.argv
name = "AcesW900CratedAircraft" if crated else "AcesW900ExtendedDeck" if extended else "AcesW900AircraftDeck"
vertices = []
triangles = []
uvs = []
body_faces = []
body_boxes = []
lid_triangles = {}
record_body = not crated
tile = 48
palette = [(48, 64, 60), (86, 73, 54), (117, 98, 71), (37, 42, 41),
           (132, 133, 115), (216, 175, 65), (148, 41, 28), (26, 27, 26),
           (72, 85, 78), (110, 111, 103), (31, 34, 32), (199, 112, 34),
           (224, 221, 196)]


def triangle(points, color, uv=None):
    triangles.append(tuple(range(len(vertices), len(vertices) + 3)))
    vertices.extend(points)
    coords = uv or ((.5,.5),)*3
    uvs.extend(((color+.10+.80*u)/len(palette),.10+.80*v) for u,v in coords)


def quad(points, color, mapped=False):
    if mapped:
        uv = ((0,0),(1,0),(1,1),(0,1))
        triangle(points[:3], color, uv[:3])
        triangle((points[0], points[2], points[3]), color, (uv[0],uv[2],uv[3]))
    else:
        triangle(points[:3], color)
        triangle((points[0], points[2], points[3]), color)


def body_quad(face, color, owner=-1):
    if record_body:
        body_faces.append((face, color, owner))
    quad(face, color, color in {0,1,2,8,9,10})


def beam(center, size, color, pitch=0):
    x, y, z = center
    a, b, c = (n / 2 for n in size)
    cos, sin = math.cos(pitch), math.sin(pitch)
    p = [(x+dx*a, y+dy*b*cos-dz*c*sin, z+dy*b*sin+dz*c*cos)
         for dx, dy, dz in ((-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),
                            (-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1))]
    owner = len(body_boxes)
    if record_body:
        small = tuple(map(min, zip(*p)))
        large = tuple(map(max, zip(*p)))
        body_boxes.append((small, large))
    for indices in ((3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)):
        body_quad([p[i] for i in indices], color, owner)


def spare_wheel(x, z):
    # Rolled steel rim with a recessed hub opening and molded tread channels.
    profile = ((-.425,.084,9),(-.426,.128,9),(-.456,.157,3),(-.474,.211,9),
               (-.473,.228,10),(-.473,.348,10),(-.462,.383,10),(-.445,.405,7),
               (-.422,.413,7),(-.400,.413,7),(-.396,.406,7),(-.389,.406,7),
               (-.385,.413,7),(-.363,.413,7),(-.359,.406,7),(-.352,.406,7),
               (-.348,.413,7),(-.322,.413,7),(-.295,.400,10),(-.281,.367,10),
               (-.280,.227,9),(-.307,.196,9),(-.332,.084,3),(-.425,.084,9))
    segments = 36
    for (h0, r0, color), (h1, r1, _) in zip(profile, profile[1:]):
        for segment in range(segments):
            a, b = (math.tau * i / segments for i in (segment, segment+1))
            body_quad([(x+r*math.cos(t), h, z+r*math.sin(t))
                       for h, r, t in ((h0,r0,a),(h1,r1,a),(h1,r1,b),(h0,r0,b))], color)


def cradle_strap(x, points):
    for (y0, z0), (y1, z1) in zip(points, points[1:]):
        dy, dz = y1-y0, z1-z0
        beam((x,(y0+y1)/2,(z0+z1)/2), (.085,.039,math.hypot(dy,dz)+.024), 8,
             pitch=-math.atan2(dy,dz))


# Vehicle coordinates are X across, Y vertical, Z longitudinal.
beam((0,.265,0),(3.48,.24,13.58),0)
for side in (-1,1):
    beam((side*1.67,.19,0),(.15,.39,13.58),0)
    beam((side*1.755,.35,0),(.065,.058,13.45),8)
    beam((side*1.755,.039,0),(.075,.064,13.50),8)
    beam((side*.89,.06,-.02),(.21,.20,13.30),3)
    # Landing legs, jack sleeves and footplates.
    beam((side*.70,-.16,4.45),(.19,.54,.22),8)
    beam((side*.70,-.565,4.45),(.126,.47,.125),9)
    beam((side*.70,-.795,4.45),(.32,.060,.36),3)
    beam((side*1.04,-.02,4.45),(.52,.06,.07),8)
    beam((side*1.31,-.045,4.34),(.045,.11,.23),9)
    # Tool cabinet mounted under the side rail, with a recessed lid and latch.
    rear, front = (-3.04, 2.67) if side == -1 else (1.41, 2.67)
    midpoint, length = (rear+front)/2, front-rear
    # The cabinet has a recessed interior behind its moving outer panels.
    for y in (-.338,.113):
        beam((side*1.39,y,midpoint),(.61,.038,length),0)
    for station in (rear+.025,front-.025):
        beam((side*1.39,-.112,station),(.61,.42,.05),0)
    beam((side*1.105,-.112,midpoint),(.043,.42,length-.10),3)
    doors = 3 if side == -1 else 1
    span = length / doors
    for door in range(doors):
        station = rear + span * (door + .5)
        first = len(triangles)
        beam((side*1.714,-.113,station),(.021,.400,span-.116),8)
        beam((side*1.734,-.142,station),(.024,.118,.192),10)
        beam((side*1.75,-.112,station),(.026,.039,.143),9)
        lid_triangles.setdefault(side, []).extend(range(first, len(triangles)))
        for hinge in (station-span*.31, station+span*.31):
            beam((side*1.732,.085,hinge),(.035,.043,.09),9)
    for panel in range(1, doors):
        beam((side*1.39,-.112,rear+span*panel),(.61,.42,.04),3)
    for station in (rear+.24, front-.24) if side == 1 else (rear+.24,-1.61,-.23,1.12,front-.24):
        beam((side*1.36,.143,station),(.54,.086,.07),3)
    # Frame web reinforcement, side markers and rub-rail fasteners.
    for station in (-6.35,-5.6,-3.2,-1.7,0,1.7,3.3,4.8,6.2):
        beam((side*1.762,.185,station),(.034,.135,.095),8)
        for height in (.136,.236):
            beam((side*1.785,height,station),(.013,.022,.025),9)
    for station in (-6.18,-3.15,.55,4.95,6.25):
        beam((side*1.778,.274,station),(.041,.065,.225),10)
        beam((side*1.802,.274,station),(.012,.037,.146),11 if station > -6 else 6)
    # Reflective conspicuity panels and rear mud flaps.
    for i, joint in enumerate((-6.05,-5.53,-2.6,-1.55,-.5,.55,1.6,2.65,3.7,4.75,5.8)):
        beam((side*1.752,.087,joint),(.017,.046,.28),6 if i%2 == 0 else 12)
    # Tandem fender, end brackets to the frame and a transverse flap mount.
    beam((side*1.37,.125,-4.265),(.54,.05,1.77),3)
    for end in (-1,1):
        station = -4.265+end*.99
        beam((side*1.37,.054,station),(.54,.052,.30),8,pitch=end*.55)
        beam((side*1.13,.08,station),(.54,.065,.085),3)
        beam((side*1.03,.115,station),(.084,.22,.090),8)
    beam((side*1.37,-.103,-5.43),(.55,.071,.095),8)
    beam((side*1.37,-.036,-5.39),(.11,.18,.10),3)
    beam((side*1.37,-.267,-5.46),(.53,.31,.040),10)
    for x in (1.17,1.37,1.57):
        beam((side*x,-.116,-5.486),(.027,.027,.014),9)
    beam((side*1.40,.19,-6.829),(.43,.235,.095),10)
    for x, color in ((1.54,6),(1.33,6),(1.20,12)):
        beam((side*x,.217,-6.883),(.095,.078,.016),color)
    for axle in (-3.74,-4.79):
        beam((side*1.02,-.155,axle),(.22,.32,.42),3)
    for end in (-6.6,6.6):
        beam((side*1.54,.397,end),(.27,.024,.17),5)
# Two bent straps carry the tire close under the side rail. A pinned crossbar
# traps it in the cradle while leaving the outer side accessible.
spare_wheel(1.26, -2.43)
for x in (1.04,1.48):
    cradle_strap(x, ((.045,-2.91),(-.405,-2.91),(-.466,-2.86),(-.494,-2.78),
                    (-.494,-2.08),(-.466,-2.00),(-.405,-1.95),(.045,-1.95)))
    for z in (-2.91,-1.95):
        beam((x,.049,z),(.163,.045,.14),3)
        beam((x,.011,z),(.11,.036,.102),9)
for z in (-2.91,-1.95):
    beam((1.25,.078,z),(1.01,.075,.14),3)
beam((1.30,-.481,-2.43),(.69,.045,.10),3)
beam((1.64,-.48,-2.43),(.07,.105,.11),9)
beam((1.676,-.449,-2.43),(.055,.026,.10),4)
beam((0,.28,-6.82),(3.46,.16,.075),8)
beam((0,-.025,-6.81),(2.54,.105,.085),8)
for x in (-1.17,1.17):
    beam((x,.08,-6.81),(.08,.22,.075),3)
beam((0,.24,6.95),(1.78,.25,.65),0)
beam((0,.368,7.08),(1.66,.055,.45),9)
beam((0,.375,7.12),(.26,.06,.27),4)
for i in range(57):
    z = -6.61+i*.236
    beam((0,.39,z),(3.24,.020,.228),1 if (i*7)%11 < 7 else 2)
    for x in (-1.36,1.36):
        beam((x,.401,z),(.027,.002,.027),9)
for z in (-6.0,-4.79,-3.74,-2.7,-.9,.9,2.7,4.45,6.0,6.61):
    beam((0,.101,z),(3.08,.095,.128),3)
for z in (-4.79,-3.74):
    beam((0,-.44,z),(2.68,.14,.14),3)

record_body = False
if not crated:
    body_atlas, uvs[:] = bake_deck_finish(body_faces, body_boxes, palette)
    body_atlas = body_atlas.convert("RGBA")

if extended:
    vertices[:] = [(x*1.20, y, z*(1.18 if z > 0 else 1)) for x,y,z in vertices]

if crated:
    vertices.clear()
    triangles.clear()
    uvs.clear()
    for z, length, height in ((1.3, 7.4, 2.1), (-4.1, 3.0, .85)):
        bottom = .51
        beam((0, bottom+height/2, z), (2.91, height, length), 1)
        for side in (-1, 1):
            beam((side*.94, .453, z), (.24, .105, length+.08), 0)
            for station in (z-length/2+.08, z, z+length/2-.08):
                beam((side*1.473, bottom+height/2, station), (.06, height+.03, .14), 2)
            for y in (bottom+.06, bottom+height-.06):
                beam((side*1.473, y, z), (.06, .15, length), 2)
        for station in (z-length*.31, z+length*.31):
            beam((0, bottom+height+.014, station), (3.03, .025, .085), 5)
            for side in (-1, 1):
                beam((side*1.516, bottom+height/2, station), (.026, height, .085), 5)
                beam((side*1.608, .416, station), (.19, .025, .10), 4)

def write_mesh(name, model_dir):
    normals = []
    for a, b, c in triangles:
        o, p, q = (vertices[i] for i in (a,b,c))
        u = tuple(p[i]-o[i] for i in range(3))
        v = tuple(q[i]-o[i] for i in range(3))
        n = (u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
        length = math.sqrt(sum(value*value for value in n))
        normals.append(tuple(value/length for value in n))

    out = ["xof 0303txt 0032",f"Mesh {name} {{",f"{len(vertices)};",
           *[f"{x:.5f};{y:.5f};{z:.5f};"+(";" if i == len(vertices)-1 else ",")
             for i,(x,y,z) in enumerate(vertices)],
           f"{len(triangles)};",
           *[f"3;{a},{b},{c};"+(";" if i == len(triangles)-1 else ",")
             for i,(a,b,c) in enumerate(triangles)],
           "MeshNormals {",f"{len(normals)};",
           *[f"{x:.5f};{y:.5f};{z:.5f};"+(";" if i == len(normals)-1 else ",")
             for i,(x,y,z) in enumerate(normals)],
           f"{len(normals)};",
           *[f"3;{i},{i},{i};"+(";" if i == len(normals)-1 else ",")
             for i in range(len(normals))],"}",
           "MeshTextureCoords {", f"{len(vertices)};",
           *[f"{u:.6f};{v:.6f};"+(";" if i == len(uvs)-1 else ",")
             for i,(u,v) in enumerate(uvs)],"}","}"]
    (model_dir/(name + ".x")).write_text("\n".join(out)+"\n",encoding="ascii",newline="\n")

model_dir = root/"build/cargo-previews/assets" if crated else media/"models_X"
model_dir.mkdir(parents=True, exist_ok=True)
if crated:
    write_mesh(name, model_dir)
    sys.exit(0)

deck_vertices, deck_uvs = vertices[:], uvs[:]
deck_triangles = triangles[:]


def write_faces(model, indices, transform):
    vertices[:] = [transform(deck_vertices[i]) for face in indices for i in deck_triangles[face]]
    uvs[:] = [deck_uvs[i] for face in indices for i in deck_triangles[face]]
    triangles[:] = [(i,i+1,i+2) for i in range(0,len(vertices),3)]
    write_mesh(model, model_dir)


def open_lid(point, side):
    pivot = side*1.72*(1.20 if extended else 1)
    x,y,z = point
    x,y = x-pivot,y-.085
    angle = side*math.radians(100)
    return pivot+x*math.cos(angle)-y*math.sin(angle), .085+x*math.sin(angle)+y*math.cos(angle), z


lid_faces = {face for faces in lid_triangles.values() for face in faces}
body = [i for i in range(len(deck_triangles)) if i not in lid_faces]
write_faces(name, body, lambda point: point)
for side, faces in lid_triangles.items():
    suffix = "LidL" if side == 1 else "LidR"
    write_faces(name+suffix+"Closed", faces, lambda point: point)
    write_faces(name+suffix+"Open", faces, lambda point: open_lid(point, side))

for kind in ("Markers", "Stops"):
    vertices.clear()
    triangles.clear()
    uvs.clear()
    for side in (-1,1):
        if kind == "Markers":
            beam((side*1.54,.217,-6.894),(.09,.073,.008),12)
            for station in (-6.18,-3.15,.55,4.95,6.25):
                beam((side*1.811,.274,station),(.011,.032,.136),12 if station < -6 else 11)
            for station in (-4.85,-2.0,1.9,5.7):
                beam((side*1.796,.36,station),(.013,.029,.67),11)
        else:
            beam((side*1.33,.217,-6.894),(.09,.073,.008),6)
    if extended:
        vertices[:] = [(x*1.20,y,z*(1.18 if z>0 else 1)) for x,y,z in vertices]
    write_mesh(name+kind, model_dir)

lamp_colors = {6:(255,64,26,255), 11:(245,156,44,255), 12:(221,48,24,255)}
lamp_texture = Image.new("RGBA", (1024,64))
lamp_texture.putdata([lamp_colors.get(x*len(palette)//1024,(0,0,0,255))
                      for y in range(64) for x in range(1024)])
lamp_texture.save(media/"textures/Vehicles/AcesW900Lamps.png")


def texel(x, y):
    column, u = divmod(x,tile)
    color = palette[column]
    grit = (((u*31+y*17+u*y*13)%101)/100-.5) * .12
    if column in (1,2):
        grain = math.sin((u+.7*math.sin(y*.18))*2.7) + .5*math.sin(u*6.4+y*.06)
        grit += grain*.09
    elif column in (0,8,9):
        grit += (y/tile-.5)*.14
    else:
        grit = 0
    return (*[max(0,min(255,round(c*(1+grit)))) for c in color],255)

texture = Image.new("RGBA",(len(palette)*tile,tile))
texture.putdata([texel(x,y) for y in range(tile) for x in range(texture.width)])
texture.save(media/"textures/Vehicles/AcesW900AircraftDeck.png")
body_atlas.save(media/"textures/Vehicles/AcesW900DeckBody.png")
Image.new("RGBA", (16, 16), (0, 0, 0, 0)).save(media/"textures/Vehicles/AcesW900DeckNeutral.png")
# The stock body shader reserves exact RGB values for removable vehicle panels.
Image.new("RGBA", (16, 16), (43, 67, 91, 255)).save(media/"textures/Vehicles/AcesW900DeckMask.png")
