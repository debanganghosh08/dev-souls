"""Set the import options of every texture the dressing LOD models use, then re-import.

assets/ is git-ignored, so the .import files Godot writes beside the downloaded textures are not kept. Left at
Godot's headless defaults they are lossless and have no mipmaps: 227 MB decoded at level load (about 3 s) and
shimmering rock in the distance. This rewrites them to VRAM-compressed, mipmapped, at most 2k for cliffs and 1k
for everything else. Run it after tools/blender/make_lods.py, then run Godot once with --import.

    python tools/dressing_texture_imports.py            # from the project root
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIG = {"cliff"}  # classes of tools/lod-manifest.json allowed 2k textures


def options(path: str, limit: int) -> dict:
    normal = "_nor_" in os.path.basename(path)
    return {
        "compress/mode": "2",
        "compress/normal_map": "1" if normal else "2",
        "mipmaps/generate": "true",
        "process/size_limit": str(limit),
    }


def main() -> int:
    manifest = json.load(open(os.path.join(ROOT, "tools", "lod-manifest.json"), encoding="utf-8"))
    kinds = {str(a["id"]): str(a.get("class", "")) for a in manifest["assets"]}
    limits: dict = {}
    for gltf in glob.glob(os.path.join(ROOT, "assets", "models", "lod", "*", "*.gltf")):
        ident = os.path.basename(os.path.dirname(gltf))
        limit = 2048 if kinds.get(ident, "") in BIG else 1024
        folders = set()
        for image in json.load(open(gltf, encoding="utf-8")).get("images", []):
            path = os.path.normpath(os.path.join(os.path.dirname(gltf), image["uri"]))
            limits[path] = max(limit, limits.get(path, 0))
            folders.add(os.path.dirname(path))
        for folder in folders:  # the separate cut-out masks are not named by the glTF
            for mask in glob.glob(os.path.join(folder, "*_alpha_*.png")):
                limits[mask] = max(limit, limits.get(mask, 0))
    changed = 0
    for path, limit in sorted(limits.items()):
        sidecar = path + ".import"
        if not os.path.exists(sidecar):
            print("not imported yet:", os.path.relpath(path, ROOT))
            continue
        text = open(sidecar, encoding="utf-8").read()
        fresh = text
        for key, value in options(path, limit).items():
            fresh = re.sub(r"(?m)^%s=.*$" % re.escape(key), "%s=%s" % (key, value), fresh)
        if fresh != text:
            open(sidecar, "w", encoding="utf-8", newline="\n").write(fresh)
            changed += 1
    print("%d textures, %d import files changed" % (len(limits), changed))
    return 0


if __name__ == "__main__":
    sys.exit(main())
