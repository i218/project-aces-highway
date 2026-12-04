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
    atlas = Image.new("RGBA", (SIZE, SIZE), (34, 34, 34, 255))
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
                    color = (160, 156, 146)
                elif lug < .053:
                    color = (42, 42, 39)
                elif radius < .18:
                    color = (119, 116, 105)
                elif .405 < radius < .495 and cos(angle * 10) > .23:
                    color = (43, 42, 40)
                else:
                    rim_light = 22 if .495 <= radius < .533 else -20 if .35 < radius < .40 else 0
                    color = (124 + rim_light, 121 + rim_light, 111 + rim_light)
            else:
                ridge = (int(radius * 74) % 4 == 0) and (.57 < radius < .75)
                shade = 9 if ridge else 0
                shade += int(9 * sin((radius-.55) / .45 * pi))
                color = (38 + shade, 36 + shade, 33 + shade)
            pixels[x, y] = (*(int(channel + fine) for channel in color), 255)
    for y in range(166, 253):
        for x in range(SIZE):
            lateral = (y - 169) / 79
            groove = min(abs(lateral - lane) for lane in (.17, .39, .61, .83)) < .013
            sipes = (x + int(abs(lateral - .5) * 10)) % 8 == 0
            shade = 22 if groove else 34 if sipes else 44
            shade += (x * 13 ^ y * 31 ^ x * y * 7) % 9 - 4
            pixels[x, y] = (shade, shade - 1, shade - 3, 255)
    atlas.save(MEDIA / "textures/Vehicles" / f"{NAME}.png", optimize=True)


def build_model():
    # Axle coordinates in model units, before the trailer wheel scale is applied.
    # Run from the outer hub, over the tread, to the back of each tire.
    profile = [
        (-.134, 0), (-.134, .059), (-.124, .073), (-.062, .105), (-.064, .169),
        (-.107, .203), (-.099, .221), (-.105, .339), (-.092, .390),
        (-.071, .406), (.071, .406), (.092, .390), (.105, .339),
        (.099, .221), (.107, .203), (.064, .169), (.062, .105),
        (.124, .073), (.134, .059), (.134, 0),
    ]
    vertices, triangles, normals, uvs = [], [], [], []
    def revolve(profile, center, offset_y=0, offset_z=0, segments=SEGMENTS, tread=False):
        for (x0, r0), (x1, r1) in zip(profile, profile[1:]):
            start = len(vertices)
            dx, dr = x1 - x0, r1 - r0
            length = hypot(dx, dr)
            for axle, radius in ((x0, r0), (x1, r1)):
                for step in range(segments + 1):
                    angle = tau * step / segments
                    c, s = cos(angle), sin(angle)
                    y, z = offset_y + radius*c, offset_z + radius*s
                    vertices.append((center + axle, y, z))
                    normals.append((-dr / length, dx * c / length, dx * s / length))
                    if tread and min(r0, r1) >= .390:
                        uvs.append((step / segments, (169 + 79 * (axle + .092) / .184) / SIZE))
                    else:
                        uvs.append(tuple((pixel + FACE_RADIUS * distance / .406) / SIZE
                                         for pixel, distance in zip(FACE_CENTER, (y, z))))
            for step in range(segments):
                a = start + step
                b = a + segments + 1
                if r0:
                    triangles.append((a, a + 1, b + 1))
                if r1:
                    triangles.append((a, b + 1, b))

    for side in (-1, 1):
        center = side*.114
        # Keep the inner hubs shallow so the two tires have a clear gap.
        tire = [(axle*.76 if axle*side < 0 and radius < .105 else axle, radius)
                for axle, radius in profile]
        revolve(tire, center, tread=True)
        for index in range(10):
            angle = tau * index / 10
            studs = [(-.102, 0),(-.102,.009),(-.098,.012),(-.063,.012)]
            if side > 0:
                studs = [(-x, radius) for x, radius in reversed(studs)]
            revolve(studs, center, .132*cos(angle), .132*sin(angle), segments=6)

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
