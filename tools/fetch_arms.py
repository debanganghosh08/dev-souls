"""Fetches the ambientCG scans (all CC0) that tools/build_arms.py paints with, into .cache/dl/acg-*. About 71 MB.

    python -I tools/fetch_arms.py [--into .cache/dl]

Every archive is pinned by sha256: what is there already and right is left alone, what does not match is refused.
Data only: nothing here is unpacked or run. Licence: https://docs.ambientcg.com/license/ (CC0 1.0 Universal).
"""
import hashlib
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
URL = "https://ambientcg.com/get?file=%s_1K-JPG.zip"
WANTED = {
    "Metal062C": "62db9403b0a8709b92a4aba0a9afa873973086ed530c0dc79706464068c1d5bd",
    "Metal052C": "d8480374be0c4580d111e491221fecedd9d1f6ace36a13bb130279dafd61a74c",
    "Metal046B": "b4fc855a414f7a1e415af6edaef24c0dc114f7802b3879a3db88e6ba1c97cda0",
    "Metal025": "f0a0ae7cd7d38f3bf601eae84e55a1e414c21fcf21aeb6c94b99bbcf07d36e06",
    "Rust007": "e7806d0d33ecd34ae0f3a2ed9f4c72d596b94819ac81e90634ad761c733dbf8e",
    "Leather033C": "812f7c6303dc4776b6714d000cbd2d7dc451f07e925e51cf58affc13bbacf0a8",
    "Wood060": "d24016c47f4c385bb029cd52d616de97da1509cbc033c49b5670a549d194b136",
    "Wood062": "abd8b27b50b3f7e4b41abb15729a6c86736c9a48d69af755bb8772639a57bc28",
    "Wood049": "74ec51bcf5ddfc2e9af6205dc5cbcc90ad51c22117e013ff8b1c7258f8ecbc69",
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while part := f.read(1 << 20):
            h.update(part)
    return h.hexdigest()


def fetch(name, right, into):
    """-> True if it had to be downloaded."""
    path = os.path.join(into, "acg-" + name, name + ".zip")
    if os.path.exists(path) and sha256(path) == right:
        return False
    os.makedirs(os.path.dirname(path), exist_ok=True)
    asked = urllib.request.Request(URL % name, headers={"User-Agent": "asset-fetch/1.0"})
    with urllib.request.urlopen(asked, timeout=120) as said, open(path + ".part", "wb") as f:
        while part := said.read(1 << 20):
            f.write(part)
    if sha256(path + ".part") != right:
        os.remove(path + ".part")
        raise SystemExit(f"{name} is not the file this recipe was made with; refused")
    os.replace(path + ".part", path)
    return True


def main():
    into = os.path.abspath(sys.argv[sys.argv.index("--into") + 1]) if "--into" in sys.argv else os.path.join(ROOT, ".cache", "dl")
    got = [fetch(name, right, into) for name, right in WANTED.items()]
    print(f"{len(got)} scans right, {sum(got)} of them downloaded now")


if __name__ == "__main__":
    main()
