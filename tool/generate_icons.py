"""Generates KnowHub's launcher icons.

Run from the project root:

    python tool/generate_icons.py

The master is an indigo gradient tile with a white "K" monogram. Keep this
script around so the icons can be regenerated after visual tweaks.
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
MASTER_SIZE = 1024


def gradient(size: int) -> Image.Image:
    small = Image.new("RGB", (64, 64))
    pixels = small.load()
    start = (0x3D, 0x5A, 0xD8)
    end = (0x7C, 0x93, 0xFF)
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126
            pixels[x, y] = tuple(
                round(start[i] + (end[i] - start[i]) * t) for i in range(3)
            )
    return small.resize((size, size), Image.Resampling.BICUBIC)


def build_master() -> Image.Image:
    size = MASTER_SIZE
    image = gradient(size).convert("RGBA")

    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    draw.rounded_rectangle(
        (64, 64, size - 64, size - 64),
        radius=190,
        outline=(255, 255, 255, 46),
        width=7,
    )

    font = ImageFont.truetype(r"C:\Windows\Fonts\msyhbd.ttc", 470, index=0)
    text = "K"
    left, top, right, bottom = draw.textbbox((0, 0), text, font=font)
    x = (size - (right - left)) / 2 - left
    y = (size - (bottom - top)) / 2 - top - 10
    draw.text((x, y), text, font=font, fill=(255, 255, 255, 255))

    # A small warmth accent: amber underline below the monogram.
    draw.rounded_rectangle(
        (size / 2 - 74, 760, size / 2 + 74, 782),
        radius=11,
        fill=(0xF2, 0xB8, 0x4B, 255),
    )

    combined = Image.alpha_composite(image, overlay)

    # Rounded tile shape for desktop icons and stores that don't mask.
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size, size), radius=232, fill=255
    )
    combined.putalpha(mask)
    return combined


def main() -> None:
    master = build_master()

    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in android_sizes.items():
        target = ROOT / "android/app/src/main/res" / folder / "ic_launcher.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        resized = master.resize((px, px), Image.Resampling.LANCZOS)
        resized.save(target, "PNG")

    ico_target = ROOT / "windows/runner/resources/app_icon.ico"
    ico_target.parent.mkdir(parents=True, exist_ok=True)
    master.save(
        ico_target,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    brand_dir = ROOT / "assets/branding"
    brand_dir.mkdir(parents=True, exist_ok=True)
    master.save(brand_dir / "app_icon.png", "PNG")

    print("icons written")


if __name__ == "__main__":
    main()
