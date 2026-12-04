"""Bake the trailer's box-built geometry into a painted, padded diffuse atlas."""

import math
import numpy as np
from PIL import Image

WIDTH = 2048
PADDING = 6
TEXELS_PER_UNIT = 42
OCCLUSION_REACH = .36
METAL = {0, 3, 4, 8, 9, 10}


def _layout(faces):
    sizes = [
        (max(4, min(560, math.ceil(np.linalg.norm(p[1] - p[0]) * TEXELS_PER_UNIT))),
         max(4, min(560, math.ceil(np.linalg.norm(p[3] - p[0]) * TEXELS_PER_UNIT))))
        for p, _, _ in faces
    ]
    slots = [None] * len(faces)
    skyline = np.zeros(WIDTH, dtype=np.int32)
    for i in sorted(range(len(sizes)), key=lambda index: -max(sizes[index])):
        width, height = sizes[i]
        cell_width, cell_height = width + 2 * PADDING, height + 2 * PADDING
        heights = np.lib.stride_tricks.sliding_window_view(skyline, cell_width).max(axis=1)
        x = int(heights.argmin())
        y = int(heights[x])
        slots[i] = (x, y, width, height)
        skyline[x:x+cell_width] = y + cell_height
    required = int(skyline.max())
    return slots, 1 << (required - 1).bit_length()


def _occlusion(points, normal, tangent, bitangent, nearby):
    if not len(nearby):
        return np.zeros(points.shape[:2])
    azimuth = np.arange(12) * (math.pi * (3 - math.sqrt(5)))
    radius = np.sqrt((np.arange(12) + .5) / 12)
    rays = (radius[:, None] * (np.cos(azimuth)[:, None] * tangent + np.sin(azimuth)[:, None] * bitangent)
            + np.sqrt(1 - radius[:, None] ** 2) * normal)
    inverse = 1 / np.where(np.abs(rays) > 1e-8, rays, 1e-8)
    origins = points[None, :, :, :] + normal * .0015
    distance = np.full((len(rays), *points.shape[:2]), OCCLUSION_REACH)
    for low, high in nearby:
        entry = (low - origins) * inverse[:, None, None, :]
        exit = (high - origins) * inverse[:, None, None, :]
        near = np.minimum(entry, exit).max(axis=-1)
        far = np.maximum(entry, exit).min(axis=-1)
        hit = np.maximum(near, 0)
        distance = np.where(far > hit, np.minimum(distance, hit), distance)
    return (1 - distance / OCCLUSION_REACH).mean(axis=0)


def _noise(points, scale):
    coords = points * scale
    cell = np.floor(coords)
    frac = coords - cell
    frac = frac * frac * (3 - 2*frac)
    result = np.zeros(coords.shape[:2])
    for corner in np.ndindex(2, 2, 2):
        anchor = cell + corner
        seed = np.sin(anchor @ (127.1, 311.7, 74.7)) * 43758.5453
        weights = np.where(corner, frac, 1-frac).prod(axis=-1)
        result += weights * (seed - np.floor(seed))
    return result


def _finish(points, u, v, lengths, color, ao, rng):
    x, y, z = points.transpose(2, 0, 1)
    clouds = .8 * _noise(points, 6.5) + .36 * _noise(points, 23) - .58
    grain = rng.normal(0, .032, ao.shape)
    # Keep recesses readable. Contacts are much darker than broad painted surfaces.
    tone = 1.02 - .40 * ao + .17 * clouds + grain
    if color in (1, 2):
        wood = .084 * np.sin(53*z + 1.4*np.sin(x*13) + .45*np.sin(x*37))
        wood += .034 * np.sin(131*z + np.sin(x*5))
        tone += wood
    elif color in METAL:
        distance = np.minimum(np.minimum(u, 1-u)*lengths[0], np.minimum(v, 1-v)*lengths[1])
        edge = np.exp(-distance/.012)
        # Worn paint highlights and a sparse brown tint in sheltered steel joints.
        exposed = np.maximum(0, .52 + clouds) * edge * (1 - ao)
        tone += .29 * exposed
        grime = np.exp(-((z+4.27)/1.35)**2) * np.clip((.23-y)*2, 0, 1)
        tone -= .14 * grime * (.45 + .5 * clouds)
        rust = np.minimum(.21, np.maximum(0, clouds - .19) * (.14 + .60 * ao + .38 * edge))
        return tone, rust
    return tone, 0


def bake_deck_finish(faces, boxes, palette):
    """Return an atlas and the UVs for the original two triangles per face."""
    faces = [(np.asarray(points, dtype=float), color, owner) for points, color, owner in faces]
    boxes = np.asarray(boxes)
    slots, atlas_height = _layout(faces)
    atlas = Image.new("RGB", (WIDTH, atlas_height), (56, 58, 55))
    uv = []
    ids = np.arange(len(boxes))
    for (points, color, owner), (x, y, width, height) in zip(faces, slots):
        tangent, bitangent = points[1] - points[0], points[3] - points[0]
        lengths = np.linalg.norm(tangent), np.linalg.norm(bitangent)
        normal = np.cross(tangent, bitangent) / (lengths[0] * lengths[1])
        # Shade on a coarse grid along long faces and retain sharp texture detail at full resolution.
        hu, hv = min(width,128), min(height,128)
        su, sv = np.meshgrid(np.linspace(0,1,hu), np.linspace(0,1,hv))
        sample = points[0] + su[...,None]*tangent + sv[...,None]*bitangent
        low, high = points.min(axis=0) - OCCLUSION_REACH, points.max(axis=0) + OCCLUSION_REACH
        nearby = boxes[(ids != owner) & (boxes[:,0,:] < high).all(axis=1) & (boxes[:,1,:] > low).all(axis=1)]
        ao = _occlusion(sample, normal, tangent/lengths[0], bitangent/lengths[1], nearby)
        ao = np.asarray(Image.fromarray(ao.astype(np.float32)).resize((width,height), Image.Resampling.BILINEAR))
        u, v = np.meshgrid(np.linspace(0,1,width), np.linspace(0,1,height))
        surface = points[0] + u[...,None]*tangent + v[...,None]*bitangent
        seed = max(owner, 0) * 31 + x + y
        tone, oxidation = _finish(surface, u, v, lengths, color, ao, np.random.default_rng(seed))
        if color in METAL:
            # Slightly lift the painted steel's base value to preserve dark-night readability.
            base = np.asarray(palette[color]) * 1.22
            tint = np.asarray((110, 64, 43)) - base
            rgb = tone[...,None] * base + oxidation[...,None] * tint
        else:
            rgb = tone[...,None] * np.asarray(palette[color])
        tile = np.pad(np.clip(rgb,0,255).astype(np.uint8), ((PADDING,PADDING),(PADDING,PADDING),(0,0)), mode="edge")
        atlas.paste(Image.fromarray(tile), (x, y))
        left, right = (x+PADDING+.5)/WIDTH, (x+PADDING+width-.5)/WIDTH
        top, bottom = (y+PADDING+.5)/atlas_height, (y+PADDING+height-.5)/atlas_height
        uv.extend(((left,top),(right,top),(right,bottom),(left,top),(right,bottom),(left,bottom)))
    return atlas, uv
