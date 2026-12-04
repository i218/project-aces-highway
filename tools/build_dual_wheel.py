"""Build Highway's standalone dual-wheel model and diffuse atlas."""

from math import atan2, cos, hypot, pi, sin, tau
from pathlib import Path

from PIL import Image


MEDIA = Path(__file__).resolve().parents[1] / "Contents/mods/AcesW900/42/media"
NAME = "AcesHighwayDualWheel"
SEGMENTS = 32
SIZE = 256
FACE_CENTER = (80, 80)
FACE_RADIUS = 75


def build_texture():
    atlas = Image.new("RGB", (SIZE, SIZE), (34, 34, 34))
    pixels = atlas.load()
    for y in range(160):
        for x in range(160):
            dx, dy = x - FACE_CENTER[0], y - FACE_CENTER[1]
            radius = hypot(dx, dy) / FACE_RADIUS
            angle = atan2(dy, dx)
            fine = ((x * 19 ^ y * 31 ^ x * y * 7) % 13 - 6) * 0.8
            if radius < .55:
                lug_angle = (angle + pi / 10) % (tau / 10) - pi / 10
                lug = hypot(radius - .325, lug_angle * .325)
                if lug < .034:
                    color = (146, 144, 135)
                elif lug < .053:
                    color = (42, 42, 39)
                elif radius < .18:
                    color = (96, 94, 85)
                elif .405 < radius < .495 and cos(angle * 10) > .23:
                    color = (43, 42, 40)
                else:
                    color = (126, 124, 113)
            else:
                ridge = (int(radius * 74) % 4 == 0) and (.57 < radius < .75)
                shade = 6 if ridge else 0
                color = (32 + shade, 31 + shade, 29 + shade)
            pixels[x, y] = tuple(int(channel + fine) for channel in color)
    for y in range(166, 253):
        for x in range(SIZE):
            lateral = (y - 169) / 79
            groove = min(abs(lateral - lane) for lane in (.17, .39, .61, .83)) < .013
            sipes = (x + int(abs(lateral - .5) * 10)) % 8 == 0
            shade = 22 if groove else 34 if sipes else 44
            shade += (x * 13 ^ y * 31 ^ x * y * 7) % 9 - 4
            pixels[x, y] = (shade, shade - 1, shade - 3)
    atlas.save(MEDIA / "textures/Vehicles" / f"{NAME}.png", optimize=True)


def build_model():
    # Axle coordinates in model units, before the trailer wheel scale is applied.
    # Run from the outer hub, over the tread, to the back of each tire.
    profile = [
        (-.10, 0), (-.10, .076), (-.076, .105), (-.076, .185),
        (-.102, .208), (-.096, .237), (-.105, .339), (-.092, .390),
        (-.071, .406), (.071, .406), (.092, .390), (.105, .339),
        (.096, .237), (.102, .208), (.076, .185), (.076, .105),
        (.10, .076), (.10, 0),
    ]
    vertices, triangles, normals, uvs = [], [], [], []
    for center in (-.114, .114):
        for band, ((x0, r0), (x1, r1)) in enumerate(zip(profile, profile[1:])):
            start = len(vertices)
            dx, dr = x1 - x0, r1 - r0
            length = hypot(dx, dr)
            for end, (axle, radius) in enumerate(((x0, r0), (x1, r1))):
                for step in range(SEGMENTS + 1):
                    angle = tau * step / SEGMENTS
                    c, s = cos(angle), sin(angle)
                    vertices.append((center + axle, radius * c, radius * s))
                    normals.append((-dr / length, dx * c / length, dx * s / length))
                    if 7 <= band <= 9:
                        uvs.append((step / SEGMENTS, (169 + 79 * (band - 7 + end) / 3) / SIZE))
                    else:
                        uvs.append(tuple((pixel + FACE_RADIUS * axis * radius / .406) / SIZE
                                         for pixel, axis in zip(FACE_CENTER, (c, s))))
            for step in range(SEGMENTS):
                a = start + step
                b = a + SEGMENTS + 1
                if r0:
                    triangles.append((a, a + 1, b + 1))
                if r1:
                    triangles.append((a, b + 1, b))

    def block(rows, convert):
        return f"{len(rows)};\n" + ",\n".join(convert(row) for row in rows) + ";\n"

    def vector(row):
        return ";".join(f"{value:.6f}" for value in row) + ";"

    def triangle(row):
        return "3;" + ",".join(map(str, row)) + ";"

    model = [f"xof 0303txt 0032\nMesh {NAME} {{\n",
             block(vertices, vector), block(triangles, triangle),
             "MeshNormals {\n", block(normals, vector), block(triangles, triangle), "}\n",
             "MeshTextureCoords {\n", block(uvs, vector), "}\n}\n"]
    (MEDIA / "models_X" / f"{NAME}.x").write_text("".join(model), encoding="ascii", newline="\n")


if __name__ == "__main__":
    build_texture()
    build_model()
