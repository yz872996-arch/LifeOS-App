"""Generate LifeOS platform icons from the rendered SVG master.

The canonical source is ``assets/branding/app_icon.svg``. Render it to
``assets/branding/app_icon_1024.png`` at 1024x1024 with a transparent
background, then run from the Flutter app directory:

    python tool/gen_icons.py

Outputs:
    assets/branding/app_icon_platform_1024.png
    windows/runner/resources/app_icon.ico
    android/app/src/main/res/mipmap-*/ic_launcher.png
    android/app/src/main/res/mipmap-*/ic_launcher_foreground.png
    ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png

iOS and Android adaptive icons use a platform-safe square crop. The crop
removes the illustration's presentation margin so the OS can apply its own
mask without producing a rounded tile inside another rounded mask.
"""

from __future__ import annotations

import json
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MASTER_PATH = os.path.join(ROOT, "assets", "branding", "app_icon_1024.png")
MASTER_SIZE = 1024
ARTWORK_INSET = 64
PLATFORM_BACKGROUND = (252, 252, 253)
ANDROID_SYMBOL_BOX = (140, 260, 900, 760)


def _load_master() -> Image.Image:
    try:
        image = Image.open(MASTER_PATH)
    except FileNotFoundError as exc:
        raise SystemExit(
            f"Missing {os.path.relpath(MASTER_PATH, ROOT)}. "
            "Render assets/branding/app_icon.svg first."
        ) from exc

    image.load()
    if image.size != (MASTER_SIZE, MASTER_SIZE):
        raise SystemExit(
            f"{os.path.relpath(MASTER_PATH, ROOT)} must be "
            f"{MASTER_SIZE}x{MASTER_SIZE}, got {image.width}x{image.height}."
        )
    return image.convert("RGBA")


def _plate_image(master: Image.Image, size: int) -> Image.Image:
    """Rounded presentation tile used by Windows and legacy launchers."""
    return master.resize((size, size), Image.Resampling.LANCZOS)


def _platform_image(master: Image.Image, size: int) -> Image.Image:
    """Square artwork for masks applied by iOS and Android launchers."""
    right = MASTER_SIZE - ARTWORK_INSET
    cropped = master.crop((ARTWORK_INSET, ARTWORK_INSET, right, right))
    square = Image.new("RGBA", (MASTER_SIZE, MASTER_SIZE), (*PLATFORM_BACKGROUND, 255))
    square.alpha_composite(
        cropped.resize((MASTER_SIZE, MASTER_SIZE), Image.Resampling.LANCZOS)
    )
    return square.resize((size, size), Image.Resampling.LANCZOS)


def _adaptive_foreground(master: Image.Image, size: int) -> Image.Image:
    """Center the ribbon mark inside Android's 72/108 safe zone."""
    artwork_size = round(size * 0.88)
    platform = _platform_image(master, MASTER_SIZE)
    symbol = platform.crop(ANDROID_SYMBOL_BOX)
    artwork = Image.new("RGBA", (MASTER_SIZE, MASTER_SIZE), (*PLATFORM_BACKGROUND, 255))
    offset = (
        (MASTER_SIZE - symbol.width) // 2,
        (MASTER_SIZE - symbol.height) // 2,
    )
    artwork.alpha_composite(symbol, offset)
    artwork = artwork.resize((artwork_size, artwork_size), Image.Resampling.LANCZOS)
    offset = (size - artwork_size) // 2
    foreground = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    foreground.alpha_composite(artwork, (offset, offset))
    return foreground


def _save(image: Image.Image, path: str, **save_kwargs: object) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path, **save_kwargs)
    print(f"wrote {os.path.relpath(path, ROOT)}")


def windows_icon(master: Image.Image) -> None:
    icon = _plate_image(master, 256)
    path = os.path.join(ROOT, "windows", "runner", "resources", "app_icon.ico")
    icon.save(
        path,
        sizes=[
            (16, 16),
            (24, 24),
            (32, 32),
            (48, 48),
            (64, 64),
            (128, 128),
            (256, 256),
        ],
    )
    print(f"wrote {os.path.relpath(path, ROOT)}")


def android_icons(master: Image.Image) -> None:
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    legacy = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    foreground = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, px in legacy.items():
        _save(
            _plate_image(master, px),
            os.path.join(res, folder, "ic_launcher.png"),
        )
    for folder, px in foreground.items():
        _save(
            _adaptive_foreground(master, px),
            os.path.join(res, folder, "ic_launcher_foreground.png"),
        )


def ios_icons(master: Image.Image) -> None:
    folder = os.path.join(
        ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset"
    )
    manifest = os.path.join(folder, "Contents.json")
    with open(manifest, "r", encoding="utf-8") as fh:
        spec = json.load(fh)
    for entry in spec["images"]:
        base = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].rstrip("x"))
        px = round(base * scale)
        # Store icons must be opaque; iOS applies the rounded mask itself.
        image = _platform_image(master, px).convert("RGB")
        _save(image, os.path.join(folder, entry["filename"]))


def main() -> None:
    master = _load_master()
    _save(
        _platform_image(master, MASTER_SIZE),
        os.path.join(ROOT, "assets", "branding", "app_icon_platform_1024.png"),
    )
    windows_icon(master)
    android_icons(master)
    ios_icons(master)


if __name__ == "__main__":
    main()
