from base64 import b64decode
from pathlib import Path
import re

source = Path("lib/brand_logo.dart").read_text(encoding="utf-8")
match = re.search(r"base64Decode\(\s*'([^']+)'\s*\)", source, re.S)
if not match:
    raise SystemExit("Could not find embedded T-Shirt Art logo data")
data = b64decode(match.group(1), validate=True)
if not data.startswith(bytes.fromhex("ffd8ff")):
    raise SystemExit("Embedded logo is not a valid JPEG stream")
output = Path("assets/tshirt_art_logo.jpg")
output.parent.mkdir(parents=True, exist_ok=True)
output.write_bytes(data)

splash_dir = Path("android/app/src/main/res/drawable-nodpi")
splash_dir.mkdir(parents=True, exist_ok=True)
(splash_dir / "tshirt_art_logo.jpg").write_bytes(data)

print(f"Extracted T-Shirt Art logo: {output} ({len(data)} bytes)")
