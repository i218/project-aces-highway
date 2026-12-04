"""Draw the two trailer part maps used by vanilla mechanics and NeatUI."""

from pathlib import Path

from PIL import Image, ImageDraw


WIDTH, HEIGHT = 263, 600
OUTPUT = (Path(__file__).resolve().parents[1] /
          "Contents/mods/AcesW900/42/media/ui/vehicles/mechanic overlay")


def blank():
    return Image.new("RGBA", (WIDTH, HEIGHT))


def draw_trailer(prefix, wheel_inset, toolbox_inset, axles, toolbox_y, right_span, deck):
    def save_part(name, x, y, width, height, radius):
        part = blank()
        ImageDraw.Draw(part).rounded_rectangle(
            (x, y, x + width - 1, y + height - 1), radius=radius,
            fill=(220, 225, 222, 255), outline=(116, 128, 123, 255), width=2,
        )
        part.save(OUTPUT / (prefix + name + ".png"))

    image = blank()
    draw = ImageDraw.Draw(image)
    left, top, right, bottom = deck
    draw.rectangle((108, top - 13, 154, top), fill="#485957", outline="#899993", width=2)
    draw.rounded_rectangle(deck, radius=4, fill="#354642", outline="#a2aaa3", width=2)
    for x in range(left + 7, right - 6, 9):
        draw.rectangle((x, top + 7, min(x + 7, right - 6), bottom - 7), fill="#665a49")
    for y in range(top + 14, bottom - 8, 30):
        draw.line((left + 4, y, right - 4, y), fill="#3c4943", width=3)
    for y in axles:
        draw.line((wheel_inset, y, WIDTH - wheel_inset, y), fill="#88958c", width=3)
    draw.line((left, bottom + 4, right, bottom + 4), fill="#899993", width=3)
    image.save(OUTPUT / (prefix + "base.png"))

    for side in ("left", "right"):
        left_side = side == "left"
        wheel_x = wheel_inset if left_side else WIDTH - wheel_inset - 16
        suspension_x = wheel_x - 27 if left_side else wheel_x + 22
        toolbox_x = toolbox_inset if left_side else WIDTH - toolbox_inset - 18
        for axle, y in zip(("front", "rear"), axles):
            save_part(f"wheel_{axle}_{side}", wheel_x, y - 12, 16, 24, 4)
            save_part(f"suspension_{axle}_{side}", suspension_x, y - 7, 21, 14, 3)
        top, bottom = (toolbox_y - 17, toolbox_y + 17) if left_side else right_span
        save_part(f"toolbox_{side}", toolbox_x, top, 18, bottom - top, 3)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    # Part locations match the click regions in AcesW900Mechanics.lua.
    draw_trailer("acesw900_short_", 79, 64, (402, 439), 201, (179, 378), (70, 68, 192, 506))
    draw_trailer("acesw900_extended_", 73, 58, (418, 450), 227, (204, 396), (64, 43, 198, 531))
