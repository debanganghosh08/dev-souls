"""Fetches the MakeHuman data (all CC0) that tools/build_humans.py, build_folk.py and build_women.py read, into .cache/dl/mh-*. About 500 MB.

    python -I tools/fetch_humans.py [--into .cache/dl] [--no-packs]

Everything is pinned and checked: files of the mpfb2 repository by commit and git blob hash, packs by sha256. What is
there already and right is left alone; what does not match is refused. Data only: nothing here is unpacked or run.

The realistic heads (build_heroes.py, build_women.py, build_men.py) come from Blender's Human Base Meshes v1.4.1 (CC0), fetched by hand
from https://www.blender.org/download/demo-files/ and unpacked into .cache/dl/blender-human-base/x. This script only checks that
its .blend is the right one; tools/humans/read_base_mesh.py and read_base_men.py read the numbers out of it, inside Blender.
"""
import concurrent.futures
import hashlib
import json
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMIT = "30c159e4632ce72a6c0c6ec9650987cf432608cc"
REPO = "makehumancommunity/mpfb2"
RAW = f"https://raw.githubusercontent.com/{REPO}/{COMMIT}/"
TREE = f"https://api.github.com/repos/{REPO}/git/trees/{COMMIT}?recursive=1"
DATA = "src/mpfb/data/"
BASE = ["3dobjs/base.obj", "rigs/standard/rig.game_engine.json", "rigs/standard/weights.game_engine.json"]
PACKS = "https://files.makehumancommunity.org/asset_packs/%s/%s_cc0.zip"
# folder, file, pack, sha256
WANTED = [
    ("mh-system", "sys.zip", "makehuman_system_assets", "b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107"),
    ("mh-suits02", "suits02_cc0.zip", "suits02", "437f4d7ab92b698c1fb1047e7d62b22c11f195b2473e936118661dc8e6b7eb7a"),
    ("mh-pants01", "pants01_cc0.zip", "pants01", "e4e0ec60db34f279be291a83cfd7b342a7c5cf09bb7676682a5f39f4f6ac4ad9"),
    ("mh-shirts01", "shirts01_cc0.zip", "shirts01", "a5a723b0e84a109bb190fcfeac7f1de4138d875da3e30fe5b3340eac9f38bcd3"),
    ("mh-skirts01", "skirts01_cc0.zip", "skirts01", "293fa0c15e28e8dcea8dfff20cae31aa4b0d1268a6e6ba0a53a92ebb0f36c882"),
]

BUNDLE = ("blender-human-base/x/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend", "3c121505651140ceb4d69fd1d8923f7788ffadd81672f5be14845a5f2c75c137")


def ask(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"}), timeout=120)


def blob_hash(path):
    with open(path, "rb") as f:
        b = f.read()
    return hashlib.sha1(b"blob %d\0" % len(b) + b).hexdigest()


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while part := f.read(1 << 20):
            h.update(part)
    return h.hexdigest()


def fetch(url, path, right, check):
    """-> True if it had to be downloaded."""
    if os.path.exists(path) and check(path) == right:
        return False
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with ask(url) as said, open(path + ".part", "wb") as f:
        while part := said.read(1 << 20):
            f.write(part)
    if check(path + ".part") != right:
        os.remove(path + ".part")
        raise SystemExit(f"{url} is not the file this recipe was made with; refused")
    os.replace(path + ".part", path)
    return True


def main():
    into = os.path.abspath(sys.argv[sys.argv.index("--into") + 1]) if "--into" in sys.argv else os.path.join(ROOT, ".cache", "dl")
    faces = set()
    for book in ("folk.json", "women.json"):
        with open(os.path.join(ROOT, "tools", "humans", book), encoding="utf8") as f:
            said = json.load(f)
            for detail in [b["shape"].get("detail", {}) for b in said["bodies"].values()] + [said.get("model", {}), *said.get("faces", {}).values()]:
                for t in detail:  # "@eyes/eye-..." is the left and the right one
                    faces |= {t.replace("@", "").replace("/", f"/{side}-", 1) for side in "lr"} if t.startswith("@") else {t}
    faces = {DATA + "targets/" + t + ".target.gz" for t in faces}
    jobs = []
    for f in json.load(ask(TREE))["tree"]:
        name = f["path"]
        if name in [DATA + b for b in BASE]:
            dest = os.path.join(into, "mh-base", name.rsplit("/", 1)[1])
        elif name in faces or (name.startswith(DATA + "targets/breast/female-") and name.endswith(".gz") and "-baby" not in name and "-child" not in name) or (name.startswith(DATA + "targets/macrodetails/") and name.endswith(".gz") and "-baby" not in name):
            dest = os.path.join(into, "mh-targets", *name[len(DATA + "targets/"):].split("/"))
        else:
            continue
        jobs.append((RAW + name, dest, f["sha"], blob_hash))
    lost = faces - {DATA + "targets/" + os.path.relpath(j[1], os.path.join(into, "mh-targets")).replace("\\", "/") for j in jobs}
    if lost:
        raise SystemExit(f"no such shapes in the repository: {sorted(lost)}")
    if "--no-packs" not in sys.argv:
        jobs += [(PACKS % (pack, pack), os.path.join(into, folder, file), right, sha256) for folder, file, pack, right in WANTED]
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        got = list(pool.map(lambda job: fetch(*job), jobs))
    blend = os.path.join(into, *BUNDLE[0].split("/"))
    print("Human Base Meshes:", "not there, see above" if not os.path.exists(blend) else "right" if sha256(blend) == BUNDLE[1] else "NOT the file these recipes were made with")
    print(f"{len(jobs)} files right, {sum(got)} of them downloaded now")


if __name__ == "__main__":
    main()
