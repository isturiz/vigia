#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow>=11"]
# ///
"""Generates desktop/resources/AppIcon.icns: a pixel-art lookout's eye on
a near-black tile.

To change the icon edit ART or INKS and run the script again. The .icns is committed,
so installing the app does not need this script. Requires uv and iconutil (macOS).

Usage: scripts/make-icon.py [preview.png]
"""

import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

OUTPUT = (
    Path(__file__).resolve().parent.parent
    / "desktop/resources/AppIcon.icns"
)

SIZE = 1024
SUPERSAMPLING = 4  # smooths the rounded corners

# macOS icon grid: an 824 px tile with a 100 px margin.
MARGIN = 100
RADIUS = 185
TILE = (11, 11, 11)
BORDER = (41, 41, 41)

PITCH = 38  # distance between cells
CELL = 34  # side of a cell; the rest is the gap

INKS = {
    "L": (237, 237, 237),  # light: upper lid
    "M": (140, 140, 146),  # mid gray: lower lid
    "A": (255, 184, 77),  # accent: iris
}

ART = [
    ".....LLLLLLL.....",
    "...LL.......LL...",
    "..L....AAA....L..",
    ".L....AAAAA....L.",
    "L.....AA.AA.....L",
    ".M....AAAAA....M.",
    "..M....AAA....M..",
    "...MM.......MM...",
    ".....MMMMMMM.....",
]

# No 16 or 32 px images: at those sizes macOS 26+ does not recognize the tile's shape
# and puts the icon on a gray plate. Without them it scales the 128 px one down.
ICONSET = [(128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]


def draw() -> Image.Image:
    scale = SUPERSAMPLING
    image = Image.new("RGBA", (SIZE * scale, SIZE * scale), (0, 0, 0, 0))
    canvas = ImageDraw.Draw(image)
    far = (SIZE - MARGIN) * scale - 1
    canvas.rounded_rectangle(
        (MARGIN * scale, MARGIN * scale, far, far),
        radius=RADIUS * scale,
        fill=TILE,
        outline=BORDER,
        width=6 * scale,
    )
    left = (SIZE - PITCH * (len(ART[0]) - 1) - CELL) // 2
    top = (SIZE - PITCH * (len(ART) - 1) - CELL) // 2
    side = CELL * scale - 1
    for row, line in enumerate(ART):
        for column, char in enumerate(line):
            if char == ".":
                continue
            x, y = (left + column * PITCH) * scale, (top + row * PITCH) * scale
            canvas.rectangle((x, y, x + side, y + side), fill=INKS[char])
    return image.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def write_icns(master: Image.Image, output: Path) -> None:
    output.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        iconset = Path(tmp) / "AppIcon.iconset"
        iconset.mkdir()
        for points, scale in ICONSET:
            pixels = points * scale
            suffix = "@2x" if scale == 2 else ""
            master.resize((pixels, pixels), Image.Resampling.LANCZOS).save(
                iconset / f"icon_{points}x{points}{suffix}.png"
            )
        subprocess.run(
            ["iconutil", "-c", "icns", str(iconset), "-o", str(output)], check=True
        )


def main() -> None:
    master = draw()
    if len(sys.argv) > 1:
        master.save(sys.argv[1])
        return
    write_icns(master, OUTPUT)
    print(f"Wrote {OUTPUT}")


if __name__ == "__main__":
    main()
