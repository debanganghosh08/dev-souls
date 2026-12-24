"""Mesh work for tools/build_humans.py: smooth normals, uv splitting and a quadric half-edge collapse."""
import heapq

import numpy as np


def smooth_normals(verts, tris):
    n = np.zeros_like(verts)
    f = np.cross(verts[tris[:, 1]] - verts[tris[:, 0]], verts[tris[:, 2]] - verts[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def split(tris, tri_uvs):
    """One vertex per (position, uv) pair -> pos index, uv index, triangles over the pairs."""
    pairs, inv = np.unique(np.stack([tris.ravel(), tri_uvs.ravel()], 1), axis=0, return_inverse=True)
    return pairs[:, 0], pairs[:, 1], inv.reshape(-1, 3)


def compact(tris, count):
    used = np.zeros(count, bool)
    used[tris.ravel()] = True
    renum = np.cumsum(used) - 1
    return np.nonzero(used)[0], renum[tris]


def decimate(verts, normals, tris, target, place=None, guard=None):
    """Collapses edges onto one of their own ends, cheapest first, so every survivor keeps its uv, weights and
    normal. `place` maps split vertices to positions: a vertex that shares its place with another (a uv seam) or
    lies on an open edge never moves. `guard` (0..1 per vertex) makes a vertex dearer: faces, knuckles."""
    n = len(verts)
    tris = [tuple(int(i) for i in t) for t in tris]
    if len(tris) <= target:
        return np.array(tris)
    place = np.arange(n) if place is None else place
    locked = np.bincount(place, minlength=place.max() + 1)[place] > 1
    edges = {}
    for t in tris:
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            k = (min(a, b), max(a, b))
            edges[k] = edges.get(k, 0) + 1
    for (a, b), c in edges.items():
        if c != 2:
            locked[a] = locked[b] = True
    guard = np.zeros(n) if guard is None else guard
    q = np.zeros((n, 4, 4))
    around = [set() for _ in range(n)]
    for i, t in enumerate(tris):
        p = verts[list(t)]
        c = np.cross(p[1] - p[0], p[2] - p[0])
        area = np.linalg.norm(c)
        if area > 1e-14:
            pl = np.append(c / area, -(c / area) @ p[0])
            k = np.outer(pl, pl) * area
            for v in t:
                q[v] += k
        for v in t:
            around[v].add(i)
    alive = [True] * len(tris)
    stamp = [0] * n
    heap = []

    def cost(a, b):
        p = np.append(verts[b], 1.0)
        bend = 1.0 - float(normals[a] @ normals[b])
        d2 = float(((verts[a] - verts[b]) ** 2).sum())
        return (float(p @ (q[a] + q[b]) @ p) + 1e-3 * d2 * d2 + 0.02 * bend * d2 * d2) * (1.0 + 60.0 * max(guard[a], guard[b])) + 1e-16 * d2

    def push(a):
        if locked[a]:
            return
        near = {v for i in around[a] for v in tris[i]} - {a}
        if near:
            c, b = min((cost(a, b), b) for b in near)
            heapq.heappush(heap, (c, a, b, stamp[a]))

    for a in range(n):
        push(a)
    left = len(tris)
    while left > target and heap:
        _c, a, b, s = heapq.heappop(heap)
        if s != stamp[a] or not around[a]:
            continue
        ring_a = {v for i in around[a] for v in tris[i]} - {a}
        if b not in ring_a:
            stamp[a] += 1
            push(a)
            continue
        ring_b = {v for i in around[b] for v in tris[i]} - {b}
        shared = around[a] & around[b]
        ok = len(ring_a & ring_b) == len(shared)
        if ok:
            for i in around[a] - shared:
                t = tris[i]
                old = np.cross(verts[t[1]] - verts[t[0]], verts[t[2]] - verts[t[0]])
                m = [b if v == a else v for v in t]
                new = np.cross(verts[m[1]] - verts[m[0]], verts[m[2]] - verts[m[0]])
                if old @ new < 0.35 * np.linalg.norm(old) * np.linalg.norm(new) or np.linalg.norm(new) < 1e-12:
                    ok = False
                    break
        stamp[a] += 1
        if not ok:
            continue
        q[b] += q[a]
        for i in list(around[a]):
            t = tris[i]
            if i in shared:
                alive[i] = False
                left -= 1
                for v in t:
                    around[v].discard(i)
            else:
                tris[i] = tuple(b if v == a else v for v in t)
                around[b].add(i)
        around[a] = set()
        for v in {v for i in around[b] for v in tris[i]}:
            stamp[v] += 1
            push(v)
    return np.array([t for t, k in zip(tris, alive) if k])
