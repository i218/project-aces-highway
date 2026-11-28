"""Bake the authored Rafale transport scene for both Highway deck sizes.

Open Rafale-Transport.blend in background Blender and pass Highway's 42/media
directory as the final argument.
"""

from math import radians
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_packed_cargo import (bvh, bounds, group, lashing, materials, save_atlas,
                               save_model, side_lashing, step, tie_down_eye, transformed)


DECK_TOP = .402
FUSELAGE = 'Fuselage and landing gear'
PACKED_AIRFRAME_Y = -.55
PACKED_WINGS_Y = 4.18


def arrange(objects, rotation, x, y, floor):
    (left, right), (aft, fore), (bottom, _) = bounds(objects, rotation)
    translation = Matrix.Translation((x-(left+right)/2, y-(aft+fore)/2, floor-bottom))
    return transformed(objects, translation @ rotation)


def coordinates(triangles):
    return [point for corners in triangles for point, _, _, _ in corners]


def find_pose(objects, rotations, candidates, limit, obstacles):
    for rotation in rotations:
        (left, right), (aft, fore), _ = bounds(objects, rotation)
        span, length = (right-left)/2, (fore-aft)/2
        for x, y, height in candidates:
            if abs(x)+span > limit or y-length < -6.62 or y+length > 7.81:
                continue
            model = arrange(objects, rotation, x, y, height)
            tree = bvh(model)
            if not any(tree.overlap(obstacle) for obstacle in obstacles):
                print('Pose',objects[0].name,(x,y,height),flush=True)
                return model, tree
    raise RuntimeError(f'No clear transport position for {objects[0].name}')


def support(model, station):
    tree = bvh(model)
    points = coordinates(model)
    left, right = min(p.x for p in points), max(p.x for p in points)
    samples = []
    for index in range(81):
        x = left+(right-left)*index/80
        hit = tree.ray_cast(Vector((x,station,DECK_TOP-.01)), Vector((0,0,1)))[0]
        if hit is not None:
            samples.append(hit)
    if not samples:
        return []
    contact = min(samples, key=lambda point: point.z)
    height = contact.z-DECK_TOP
    return step((contact.x,station,DECK_TOP+height/2),(.15,.27,height), 'Wood')


def fitting(x, station):
    return (step((x,station,.416),(.11,.19,.054),'Frame')
            + tie_down_eye(x,station,.465))


def rack_ties(model, obstacles, stations):
    points = coordinates(model)
    low, high = min(p.y for p in points), max(p.y for p in points)
    hardware = []
    for candidates in stations:
        for station in candidates:
            section = []
            for tri in model:
                for a,b in zip(tri,tri[1:]+tri[:1]):
                    p,q = a[0],b[0]
                    if (p.y-station)*(q.y-station) < 0:
                        section.append(p.lerp(q,(station-p.y)/(q.y-p.y)).x)
            if not section:
                continue
            x = (min(section)+max(section))/2
            span = (max(section)-min(section))/2+.10
            if abs(x)+span > 1.91:
                continue
            move = Vector((x,0,0))
            shifted = [[(p-move,n,uv,material) for p,n,uv,material in tri] for tri in model]
            strap = lashing(shifted,station,span,.49)
            straps = [[(p+move,n,uv,material) for p,n,uv,material in tri] for tri in strap]
            fittings = fitting(x-span,station) + fitting(x+span,station)
            cradle = support(model,station)
            hardware_candidate = straps + fittings + cradle
            shape = bvh(hardware_candidate)
            if any(shape.overlap(obstacle) for obstacle in obstacles):
                continue
            hardware += hardware_candidate
            break
        else:
            raise RuntimeError(f'Missing a tie-down on assembly spanning {low:.2f} to {high:.2f} near {candidates[0]}')
    return hardware


def wing_spacers(lower, upper):
    below, above = bvh(lower),bvh(upper)
    spacers = []
    for target in (4.58,6.13):
        hits = []
        for move in (0,-.19,.19,-.33,.33):
            station = target+move
            for i in range(121):
                x = -1.8+3.6*i/120
                lo = below.ray_cast(Vector((x,station,3)),Vector((0,0,-1)))[0]
                hi = above.ray_cast(Vector((x,station,.2)),Vector((0,0,1)))[0]
                if hi is not None:
                    bottom = lo.z if lo is not None else DECK_TOP
                    if hi.z-bottom > .035:
                        hits.append((hi.z-bottom,hi,bottom))
        if not hits:
            raise RuntimeError('No common contact area for a wing spacer')
        height,hi,bottom = min(hits,key=lambda hit:hit[0])
        spacers += step((hi.x,hi.y,(bottom+hi.z)/2),(.12,.18,height),'Wood')
    return spacers


def overbody_ties(cargo, span, stations, extended=False):
    hardware = []
    for candidates in stations:
        for station in candidates:
            try:
                straps = (side_lashing(cargo,station) if extended
                          else lashing(cargo,station,span,.49) + fitting(-span,station) + fitting(span,station))
            except AssertionError:
                continue
            hardware += straps
            break
        else:
            raise RuntimeError('The aircraft needs both overbody tie-downs')
    return hardware


def export(name, model):
    materials.clear()
    save_model(name,model)
    save_atlas(name)


def build():
    bpy.context.view_layer.update()
    body_pose = Matrix.Translation((0,PACKED_AIRFRAME_Y,DECK_TOP))
    body = transformed(group(FUSELAGE),body_pose)
    airframe = bvh(body)
    # Turn both wings so their cut-away inboard ends form a bay for the nose gear.
    reversed_wings = Matrix.Rotation(radians(180),4,'Z')
    packages = [arrange(group(f'{side} wing'),reversed_wings,0,PACKED_WINGS_Y,height)
                for side,height in (('Left',.52),('Right',.95))]
    lower,upper = map(bvh,packages)
    assert not lower.overlap(upper), 'Wing assemblies intersect'
    assert not any(airframe.overlap(wing) for wing in (lower,upper)), 'Wing stack intersects the fuselage or gear'
    obstructions = [airframe,lower,upper]
    for label,side in (('Left',-1),('Right',1)):
        rotations = [Matrix.Rotation(radians(angle),4,'Z') for angle in (85,-85,0,180)]
        positions = [(side*x,y,z) for z in (.55,.71,1.0) for y in (-5.40,5.40,-4.48,4.55)
                     for x in (1.12,.90,.62,.35)]
        model, shape = find_pose(group(f'{label} canard'),rotations,positions,1.89,obstructions)
        packages.append(model)
        obstructions.append(shape)
    rotations = [Matrix.Rotation(radians(roll),4,'Y') for roll in (90,-90,68,-68,45,-45,30,-30,0)]
    positions = [(x,y,z) for z in (.54,.68,.9) for y in (-3.65,-2.95,-2.3,2.6,3.5)
                 for x in (0,-.43,.43,-.78,.78,-1.05,1.05)]
    tail, _ = find_pose(group('Vertical tail'),rotations,positions,1.89,obstructions)
    packages.append(tail)
    cargo = body + [tri for model in packages for tri in model]

    for model in packages:
        print('Packed assembly extents',[(round(min(p[i] for p in coordinates(model)),3),
                                          round(max(p[i] for p in coordinates(model)),3)) for i in range(3)])
    wings = packages[0]+packages[1]
    hardware = []
    for station in (5.63,6.73):
        hardware += side_lashing(wings,station) + support(wings,station)
    hardware += wing_spacers(*packages[:2])
    assert not airframe.overlap(bvh(hardware)), 'Wing restraints or spacers intersect the fuselage or gear'
    nose_gear = transformed([bpy.data.objects['NoseGear']],body_pose)
    clearance = min(wing.find_nearest(point)[3] for wing in (lower,upper)
                    for point in coordinates(nose_gear))
    print(f'Minimum sampled nose gear to wing clearance: {clearance:.3f}')
    assert clearance >= .025, 'Wing package leaves too little clearance around the nose gear'
    hardware += rack_ties(packages[2]+packages[3],[bvh(body),bvh(tail)],((-5.42,-5.62,-5.83,-4.95,-4.78),))
    hardware += rack_ties(tail,[bvh(body),*(bvh(model) for model in packages[:4])],((-2.4,-3.1,-1.9,-1.2,-.8,.1,-4.4),))
    hardware += overbody_ties(cargo,1.90,((2.55,2.75,3.0,3.55,4.35,4.8),(-1.35,-1.68,-2.0,-2.42,-3.14,-3.55)),extended=True)
    export('AcesW900PackedRafale',cargo+hardware)

    compact = transformed(group('Rafale B Transport'),Matrix.Translation((0,-.30,DECK_TOP)))
    compact += overbody_ties(compact,1.65,((3.25,3.55,3.9,4.25),(5.45,5.8,6.0)))
    export('AcesW900CoveredRafale',compact)


if __name__ == '__main__':
    build()
