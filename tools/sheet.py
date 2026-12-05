#!/usr/bin/env python3
"""Contact sheet: python3 tools/sheet.py out.png a.png b.png c.png d.png (2x2, half size)."""
import sys
from PIL import Image
out, files = sys.argv[1], sys.argv[2:]
sheet = Image.new("RGB", (1280, 720 * ((len(files) + 1) // 2) // 2 * 1))
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB").resize((640, 360))
    sheet.paste(im, ((i % 2) * 640, (i // 2) * 360))
sheet.save(out)
