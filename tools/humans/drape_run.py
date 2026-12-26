"""Runs drape_sim.py in Blender for one hanging and keeps the result under a key of all that went in (W28)."""
import hashlib
import json
import os
import subprocess

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BLENDER = os.path.join(ROOT, ".cache", "tools", "blender-4.5.18-windows-x64", "blender.exe")
CACHE = os.path.join(ROOT, ".cache", "drape")


def hang(name, v, quads, rest, pin, body, body_t, pins, pin_ids, frames=(0, 1, 45), floor=(), keep=(), **say):
    """-> (frames kept, points, 3); the last is the cloth come to rest."""
    os.makedirs(CACHE, exist_ok=True)
    a = {"v": v, "quads": quads, "rest": rest, "pin": pin, "body": np.asarray(body), "body_t": body_t, "pins": np.asarray(pins), "pin_ids": pin_ids, "frames": np.array(frames), "floor": np.array(floor, float), "keep": np.array(keep, int),
         "set": np.array(json.dumps(say, sort_keys=True))}
    h = hashlib.sha1(open(os.path.join(HERE, "drape_sim.py"), "rb").read())
    for k in sorted(a):
        h.update(np.round(a[k], 5).tobytes() if a[k].dtype.kind == "f" else a[k].tobytes())
    out = os.path.join(CACHE, f"hung_{name}_{h.hexdigest()[:14]}.npz")
    if not os.path.exists(out):
        job = out.replace("hung_", "job_")
        np.savez(job, **a)
        r = subprocess.run([BLENDER, "-b", "--factory-startup", "-t", "10", "--python-exit-code", "3", "--python", os.path.join(HERE, "drape_sim.py"), "--", job, out], capture_output=True, text=True,
                           creationflags=getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0))
        said = [q for q in r.stdout.splitlines() if q.startswith("draped") or "Error" in q]
        print("  ", name, *said, flush=True)
        os.remove(job)
        if r.returncode or not os.path.exists(out):
            raise SystemExit(f"Blender could not hang {name}: {(r.stdout + r.stderr)[-1500:]}")
    got = np.load(out)["seen"].astype(float)
    if not np.isfinite(got).all() or np.linalg.norm(got[-1] - got[-1].mean(0), axis=1).max() > 1.5:
        raise SystemExit(f"{name}: the cloth flew apart")
    return got
