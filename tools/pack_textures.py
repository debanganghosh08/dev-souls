"""Import settings for the ground, wall and prop textures: compressed for the graphics card, with mipmaps.

Godot's headless import leaves a picture raw and without mipmaps (only an open editor corrects that when it sees the
picture used in 3D): a 2k map then takes 16 MB instead of 3, and shimmers in the distance. assets/ and its .import files
are not in git, so run this after fetching, then run Godot once with --import.

    python tools/pack_textures.py            # from the project root; --check only counts what is still raw
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# folder under assets/ -> longest side
FOLDERS = {
    "textures/shared": 2048, "textures/vale": 2048, "textures/wood": 2048, "textures/barrens": 2048,
    "models/props": 1024, "models/foliage": 1024, "models/rocks": 1024,
}
PICTURES = (".jpg.import", ".png.import", ".webp.import")


def options(name: str, limit: int) -> dict:
    # A normal map keeps two channels (BC5); shaders that read one themselves work the third out (terrain.gdshader).
    normal = re.search(r"_nor(_|mal|\.)|_nrm", name.lower()) is not None
    return {
        "compress/mode": "2",
        "compress/normal_map": "1" if normal else "2",
        "mipmaps/generate": "true",
        "process/size_limit": str(limit),
    }


def main() -> int:
    check = "--check" in sys.argv[1:]
    seen = changed = 0
    for folder, limit in FOLDERS.items():
        for where, _dirs, files in os.walk(os.path.join(ROOT, "assets", *folder.split("/"))):
            for name in files:
                if not name.endswith(PICTURES):
                    continue
                path = os.path.join(where, name)
                with open(path, encoding="utf-8") as f:
                    text = f.read()
                if "compress/mode=2" in text and "mipmaps/generate=true" in text:
                    continue  # set by its own tool
                seen += 1
                if check:
                    print("raw:", os.path.relpath(path, ROOT))
                    continue
                fresh = text
                for key, value in options(name, limit).items():
                    fresh = re.sub(r"(?m)^%s=.*$" % re.escape(key), "%s=%s" % (key, value), fresh)
                if fresh != text:
                    with open(path, "w", encoding="utf-8", newline="\n") as f:
                        f.write(fresh)
                    changed += 1
    print("%d raw textures, %d import files changed" % (seen, changed))
    return 1 if check and seen else 0


if __name__ == "__main__":
    sys.exit(main())
