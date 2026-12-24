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


def thin_out(verts, normals, uvs, tris, target, place, guard=None):
    """decimate() for the crowd, which has to come down further: it also closes up uv seams and open edges, along
    themselves only. A place (all the vertices at one point) goes over to a neighbouring place when every one of its
    vertices has a partner there across a shared edge; nothing new is made, so uvs and weights stay true."""
    n = len(verts)
    tris = [tuple(int(i) for i in t) for t in tris]
    place = [int(p) for p in np.unique(place, return_inverse=True)[1]]
    m = max(place) + 1
    copies = [[] for _ in range(m)]
    for v, p in enumerate(place):
        copies[p].append(v)
    pos = [None] * m
    for v, p in enumerate(place):
        pos[p] = tuple(float(x) for x in verts[v])
    tight = [0.0] * m
    if guard is not None:
        for v, p in enumerate(place):
            tight[p] = max(tight[p], float(guard[v]))
    q = [[0.0] * 10 for _ in range(m)]

    def add(p, a, b, c, d, w):
        s = q[p]
        for k, x in enumerate((a * a, a * b, a * c, a * d, b * b, b * c, b * d, c * c, c * d, d * d)):
            s[k] += x * w

    around = [set() for _ in range(m)]
    alive = [True] * len(tris)
    sides = {}
    for i, t in enumerate(tris):
        a, b, c = (place[v] for v in t)
        if a == b or b == c or c == a:
            alive[i] = False
            continue
        x, y, z = _cross(pos[a], pos[b], pos[c])
        area = (x * x + y * y + z * z) ** 0.5
        for p, r in ((a, b), (b, c), (c, a)):
            around[p].add(i)
            k = (min(p, r), max(p, r))
            sides.setdefault(k, []).append((x, y, z, area))
        if area > 1e-14:
            x, y, z = x / area, y / area, z / area
            d = -(x * pos[a][0] + y * pos[a][1] + z * pos[a][2])
            for p in (a, b, c):
                add(p, x, y, z, d, area)
    rim = [False] * m
    for (a, b), f in sides.items():  # an open edge holds its line
        if len(f) == 1:
            rim[a] = rim[b] = True
            e = [pos[b][k] - pos[a][k] for k in range(3)]
            x, y, z = e[1] * f[0][2] - e[2] * f[0][1], e[2] * f[0][0] - e[0] * f[0][2], e[0] * f[0][1] - e[1] * f[0][0]
            ln = (x * x + y * y + z * z) ** 0.5
            if ln > 1e-14:
                x, y, z = x / ln, y / ln, z / ln
                w = 2.0 * (e[0] ** 2 + e[1] ** 2 + e[2] ** 2)
                for p in (a, b):
                    add(p, x, y, z, -(x * pos[a][0] + y * pos[a][1] + z * pos[a][2]), w)
        elif len(f) > 2:
            tight[a] = tight[b] = 1e9  # sheets sewn together: leave
    nor = [tuple(float(x) for x in v) for v in normals]
    tex = [tuple(float(x) for x in v) for v in uvs]
    stamp, heap = [0] * m, []

    def cost(a, b):
        x, y, z = pos[b]
        s = [u + v for u, v in zip(q[a], q[b])]
        e = s[0] * x * x + 2 * s[1] * x * y + 2 * s[2] * x * z + 2 * s[3] * x + s[4] * y * y + 2 * s[5] * y * z + 2 * s[6] * y + s[7] * z * z + 2 * s[8] * z + s[9]
        d2 = sum((pos[a][k] - pos[b][k]) ** 2 for k in range(3))
        na, nb = nor[copies[a][0]], nor[copies[b][0]]
        bend = 1.0 - (na[0] * nb[0] + na[1] * nb[1] + na[2] * nb[2])
        return (max(e, 0.0) + 1e-3 * d2 * d2 + 0.02 * bend * d2 * d2) * (1.0 + 60.0 * max(tight[a], tight[b])) + 1e-16 * d2

    def near(a):
        return {place[v] for i in around[a] for v in tris[i]} - {a}

    def push(a):
        if tight[a] > 1e8:
            return
        best = min(((cost(a, b), b) for b in near(a)), default=None)
        if best:
            heapq.heappush(heap, (best[0], a, best[1], stamp[a]))

    def partners(a, b):
        """vertex of a -> the vertex of b it may become, or None if some vertex of a has none"""
        used = {}
        for i in around[a]:
            t = tris[i]
            mine = next(v for v in t if place[v] == a)
            theirs = next((v for v in t if place[v] == b), None)
            used.setdefault(mine, set())
            if theirs is not None:
                used[mine].add(theirs)
        if any(len(s) != 1 for s in used.values()):
            return None
        return {k: next(iter(s)) for k, s in used.items()}

    for a in range(m):
        push(a)
    left = sum(alive)
    tried = {}
    while left > target and heap:
        _c, a, b, s = heapq.heappop(heap)
        if s != stamp[a] or not around[a]:
            continue
        ring = near(a)
        ok = b in ring
        shared = around[a] & around[b]
        if ok:
            open_edge = len(shared) == 1
            ok = not (rim[a] and not open_edge) and len(ring & near(b)) == len(shared)
        to = partners(a, b) if ok else None
        if to:
            for i in around[a] - shared:
                t = tris[i]
                old = _cross(*(pos[place[v]] for v in t))
                new = _cross(*(pos[b] if place[v] == a else pos[place[v]] for v in t))
                lo, ln = sum(x * x for x in old) ** 0.5, sum(x * x for x in new) ** 0.5
                if sum(x * y for x, y in zip(old, new)) < 0.35 * lo * ln or ln < 1e-12:
                    to = None
                    break
                u, w = [tex[v] for v in t], [tex[to.get(v, v)] for v in t]
                fold = _turn(*u) * _turn(*w)
                if fold < 0:
                    to = None
                    break
        stamp[a] += 1
        if not to:
            bad = tried.setdefault(a, set())
            bad.add(b)
            rest = min(((cost(a, r), r) for r in ring - bad), default=None)
            if rest:
                heapq.heappush(heap, (rest[0], a, rest[1], stamp[a]))
            continue
        for k in range(10):
            q[b][k] += q[a][k]
        for i in list(around[a]):
            if i in shared:
                alive[i] = False
                left -= 1
                for v in tris[i]:
                    around[place[v]].discard(i)
            else:
                tris[i] = tuple(to.get(v, v) for v in tris[i])
                around[b].add(i)
        around[a] = set()
        for v in near(b) | {b}:
            stamp[v] += 1
            tried.pop(v, None)
            push(v)
    return np.array([t for t, k in zip(tris, alive) if k])


def _cross(a, b, c):
    x, y, z, u, v, w = b[0] - a[0], b[1] - a[1], b[2] - a[2], c[0] - a[0], c[1] - a[1], c[2] - a[2]
    return y * w - z * v, z * u - x * w, x * v - y * u


def _turn(a, b, c):
    return (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
