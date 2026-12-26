"""Proof that the question "does the lining or the shorts stand out before the tiers?" has no blind spot (the build asks it too, drape_verdict.judge).
    python tools/humans/test_drape_verdict.py <a cut skirt, pickled patches>
A patch of the shorts and one of the lining are pushed 5 mm out through the tiers, standing and seated: each must be refused."""
import pickle
import sys
from pathlib import Path

sys.path[:0] = [str(Path(__file__).parent), str(Path(__file__).parent.parent)]
import build_drape
import drape_check as dc
import drape_verdict as verdict

if __name__ == "__main__":
    D = build_drape.figure("aurora")[1]
    poses = dc.poses(D.bones)
    every = [verdict.Cloth(q) for q in pickle.load(open(sys.argv[1], "rb"))]
    missed = verdict.blind(D, Path(sys.argv[1]).stem, every, poses, say=True)
    print("\n".join(missed) or "passed: every patch was refused")
    sys.exit(bool(missed))
