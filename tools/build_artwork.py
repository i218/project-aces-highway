"""Build Highway's mod icon, in-game poster and square Workshop artwork."""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFont

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("scene", type=Path)
parser.add_argument("--icon-scene", type=Path, required=True)
parser.add_argument("--font", type=Path, required=True)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()

gold = "#dfa757"
cream = "#f3edda"
dark = "#132b2d"
badge = Image.new("RGBA", (512,512))
draw = ImageDraw.Draw(badge)
draw.rounded_rectangle((15,15,497,497),radius=80,fill=dark,outline="#9a6e3d",width=10)
draw.rounded_rectangle((33,33,478,478),radius=63,fill="#526661",outline="#697e72",width=4)
subject = Image.open(args.icon_scene).convert("RGBA")
bounds = subject.getchannel("A").getbbox()
assert (bounds and bounds[0] > 0 and bounds[1] > 0 and bounds[2] < subject.width
        and bounds[3] < subject.height), "The icon render needs a complete cutout"
subject = subject.crop(bounds)
subject.thumbnail((424,388), Image.Resampling.LANCZOS)
badge.alpha_composite(subject, ((512-subject.width)//2,(512-subject.height)//2))
icon = badge.resize((256,256), Image.Resampling.LANCZOS)

scene = ImageEnhance.Contrast(Image.open(args.scene).convert("RGB")).enhance(1.10).convert("RGBA")
assert scene.size == (960,960), "Expected the square cover scene"
overlay = Image.new("RGBA", scene.size)
draw = ImageDraw.Draw(overlay)
for y in range(230):
    alpha = round(246*(1-y/230)**1.35)
    draw.line((0,y,959,y),fill=(15,32,32,alpha))
overlay.alpha_composite(icon.resize((82,82),Image.Resampling.LANCZOS),(39,38))
draw.text((145,55),"AceProject - Highway",font=ImageFont.truetype(str(args.font),55),fill=cream,stroke_width=1)
draw.line((40,149,272,149),fill=gold,width=3)
for start in range(-19,960,92):
    draw.line((start,944,start+42,944),fill=gold,width=3)
cover = Image.alpha_composite(scene,overlay).convert("RGB").resize((512,512),Image.Resampling.LANCZOS)
args.output.mkdir(parents=True,exist_ok=True)
icon.save(args.output/"icon.png",optimize=True)
cover.save(args.output/"workshop.png",optimize=True)
cover.save(root/"preview.png",optimize=True)
for layout in ("42","common"):
    mod = root / "Contents/mods/AcesW900" / layout
    icon.save(mod/"icon.png",optimize=True)
    cover.save(mod/"poster.png",optimize=True)
