from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import math

SIZE = 1024
OUTPUT = Path("assets/tshirt_art_logo.png")
OUTPUT.parent.mkdir(parents=True, exist_ok=True)

image = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
pixels = image.load()
for y in range(SIZE):
    for x in range(SIZE):
        t = (x + y) / (2 * SIZE)
        glow = max(0.0, 1.0 - math.sqrt(((x - 300) / 900) ** 2 + ((y - 220) / 900) ** 2))
        start, end = (255, 224, 139), (224, 157, 48)
        pixels[x, y] = tuple(
            int((start[i] * (1 - t) + end[i] * t) * (0.92 + 0.08 * glow))
            for i in range(3)
        ) + (255,)

mask = Image.new("L", (SIZE, SIZE), 0)
ImageDraw.Draw(mask).rounded_rectangle((18, 18, SIZE - 18, SIZE - 18), radius=180, fill=255)
image.putalpha(mask)
draw = ImageDraw.Draw(image)

draw.ellipse((262, 82, 762, 582), fill=(255, 247, 222, 220), outline=(255, 255, 255, 235), width=12)
shirt = [
    (380, 190), (300, 245), (350, 335), (397, 306), (397, 520),
    (627, 520), (627, 306), (674, 335), (724, 245), (644, 190),
    (575, 160), (540, 205), (484, 205), (449, 160),
]
draw.polygon(shirt, fill=(70, 54, 145, 255))
draw.arc((438, 164, 586, 280), start=5, end=175, fill=(255, 224, 139, 255), width=22)
draw.rounded_rectangle((438, 330, 584, 370), radius=20, fill=(239, 77, 132, 255))
draw.rounded_rectangle((422, 390, 600, 430), radius=20, fill=(54, 181, 159, 255))
draw.rounded_rectangle((454, 452, 568, 490), radius=20, fill=(255, 194, 71, 255))

def star(cx, cy, radius, color):
    points = []
    for index in range(8):
        angle = -math.pi / 2 + index * math.pi / 4
        r = radius if index % 2 == 0 else radius * 0.25
        points.append((cx + math.cos(angle) * r, cy + math.sin(angle) * r))
    draw.polygon(points, fill=color)

star(250, 185, 36, (255, 255, 255, 245))
star(770, 290, 28, (255, 255, 255, 245))
star(720, 130, 18, (255, 255, 255, 235))

font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
try:
    title_font = ImageFont.truetype(font_path, 100)
    art_font = ImageFont.truetype(font_path, 116)
except OSError:
    title_font = ImageFont.load_default()
    art_font = ImageFont.load_default()

def centered_text(text, y, font, color):
    bounds = draw.textbbox((0, 0), text, font=font, stroke_width=2)
    x = (SIZE - (bounds[2] - bounds[0])) // 2
    draw.text(
        (x, y), text, font=font, fill=color,
        stroke_width=2, stroke_fill=(255, 248, 224, 230),
    )

centered_text("T-SHIRT", 625, title_font, (54, 43, 112, 255))
centered_text("ART", 735, art_font, (222, 66, 117, 255))
draw.rounded_rectangle((285, 878, 339, 891), radius=7, fill=(255, 255, 255, 230))
draw.rounded_rectangle((685, 878, 739, 891), radius=7, fill=(255, 255, 255, 230))

image.save(OUTPUT, format="PNG", optimize=True)
splash_dir = Path("android/app/src/main/res/drawable-nodpi")
splash_dir.mkdir(parents=True, exist_ok=True)
image.save(splash_dir / "tshirt_art_logo.png", format="PNG", optimize=True)
print(f"Generated crisp 1024x1024 T-Shirt Art logo at {OUTPUT}")
