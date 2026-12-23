import base64
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter

source = Path("lib/brand_logo.dart").read_text(encoding="utf-8")
prefix = "static const String sourceBase64 = '"
start = source.find(prefix)
if start < 0:
    raise SystemExit("Could not find original T-Shirt Art brand artwork")
start += len(prefix)
end = source.find("';", start)
if end < 0:
    raise SystemExit("Original T-Shirt Art logo data is incomplete")

raw = base64.b64decode(source[start:end], validate=True)
with Image.open(BytesIO(raw)) as original:
    original.load()
    # Preserve the supplied artwork and upscale it with high-quality resampling.
    # The app, splash screen, and adaptive launcher all consume this same asset.
    image = original.convert("RGB")
    # The supplied mark is square; resize the entire original artwork to the
    # full output canvas rather than thumbnailing it inside a large blank area.
    canvas = image.resize((1024, 1024), Image.Resampling.LANCZOS)
    canvas = canvas.filter(ImageFilter.UnsharpMask(radius=1.2, percent=115, threshold=3))
    canvas = ImageEnhance.Contrast(canvas).enhance(1.04)

output = Path("assets/tshirt_art_logo.png")
output.parent.mkdir(parents=True, exist_ok=True)
canvas.save(output, format="PNG", optimize=True)

splash_dir = Path("android/app/src/main/res/drawable-nodpi")
splash_dir.mkdir(parents=True, exist_ok=True)
canvas.save(splash_dir / "tshirt_art_logo.png", format="PNG", optimize=True)
print(f"Prepared original T-Shirt Art logo as 1024x1024 PNG: {output}")
