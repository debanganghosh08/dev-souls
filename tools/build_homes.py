"""Homes people live in (W23-C): plans -> data/structures/homes/*.json, and their seats, beds, baths and lamps ->
the `props` of the sites that wear them (data/sites/vale_village.json).

A plan is a box of outer walls, a few partitions with doorways, and rooms full of things that kit_home_rooms.gd draws.
Everything is in the home's own space: the front door looks out along +Z, the floor's top is y = FLOOR. A thing with
its back to a wall is put `against()` it and faces the room. Partitions, windows, curtains, daylight and what one can
do with a bed or a tub all follow from the plan, so moving a wall moves everything with it.

    python tools/build_homes.py            write what changed
    python tools/build_homes.py --check    only say what is in whose way
"""
import json
import math
import os
import sys

import home_plans

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
OUT = os.path.join(ROOT, "structures", "homes")
SITES = os.path.join(ROOT, "sites", "vale_village.json")
FLOOR = 0.12
T, P = 0.4, 0.16        # outer walls, partitions
DOOR_W, DOOR_H = 1.4, 2.4
WAY_W, WAY_H = 1.2, 2.3
WIN = (1.0, 1.2, 1.0)   # width, height, sill over the storey's base
FAR = 24.0
SCENES = "res://scenes/props/home/"

# thing -> (width, depth, its back stands on z = 0, a body bumps into it)
SIZE = {
    "settle": (1.95, .86, 1, 1), "armchair": (.86, .78, 1, 1), "footstool": (.48, .37, 0, 1), "chair": (.46, .46, 0, 1), "bench": (1.4, .34, 0, 1),
    "table": (1.7, .9, 0, 1), "sideboard": (1.5, .5, 1, 1), "desk": (1.25, .62, 1, 1), "shelves": (1.2, .34, 1, 1), "rug": (2, 1.4, 0, 0),
    "tapestry": (1.3, .08, 1, 0), "curtains": (1.7, .16, 1, 0), "candelabra": (.4, .3, 0, 1), "plant": (.36, .36, 0, 1), "basket": (.62, .5, 0, 0),
    "side_table": (.5, .5, 0, 1), "bed": (1.5, 2.1, 1, 1), "wardrobe": (1.3, .56, 1, 1), "clothes_rail": (1.4, .46, 1, 1),
    "dressing_table": (1.05, .48, 1, 1), "tub": (1.76, .98, 0, 1), "washstand": (.95, .5, 1, 1), "towel_rail": (.76, .32, 1, 1), "privy": (1.1, .58, 1, 1),
    "screen": (1.1, .1, 0, 0), "cooker": (1.7, .8, 1, 1), "worktable": (1.6, .75, 0, 1), "sink": (1.3, .6, 1, 1), "larder": (1.3, .42, 1, 1),
    "herbs": (1.3, .1, 0, 0), "spinning_wheel": (.95, .3, 0, 1), "yarn": (.4, .4, 0, 0), "loom": (1.5, .6, 1, 1), "pegs": (1.1, .3, 1, 0), "vase": (.2, .2, 0, 0),
    "fireplace": (1.8, .9, 1, 1), "chest": (.95, .48, 0, 1), "barrel": (.6, .6, 0, 1), "weapon_rack": (1.3, .5, 0, 1), "stool": (.34, .34, 0, 1), "washing_line": (4, .1, 0, 0),
}
FACING = {"b": 0.0, "f": 180.0, "l": 90.0, "r": -90.0}


def r3(v):
    return round(v + 0.0, 3)


class Home:
    def __init__(self, name, x0, x1, z0, z1, h=3.0, scheme="rust", low="stone", high="plaster", mirror=False, storeys=1, seed=1, rise=2.4, says=""):
        self.name, self.x0, self.x1, self.z0, self.z1, self.h = name, x0, x1, z0, z1, h
        self.scheme, self.low, self.high, self.mirror, self.storeys, self.seed, self.rise, self.says = scheme, low, high, mirror, storeys, seed, rise, says
        self.walls, self.panes, self.rooms, self.extra, self.props, self.days, self.ways = [], [], {}, [], [], [], []
        self.slabs, self.front, self.count = [], None, {}

    # -- the shell ---------------------------------------------------------------------------------------------
    def wall(self, name, a, b, storey=0, openings=(), mat=None, t=P, wash=None):
        """A straight wall from a to b (both (x, z)), cut into modules so that each has one opening at most.
        openings: (metres from a, width, height, sill)."""
        dx, dz = b[0] - a[0], b[1] - a[1]
        long = math.hypot(dx, dz)
        ux, uz = dx / long, dz / long
        cuts = sorted(openings)
        edges = [0.0] + [(cuts[i][0] + cuts[i + 1][0]) / 2 for i in range(len(cuts) - 1)] + [long]
        y = storey * self.h
        for i in range(len(edges) - 1):
            lo, hi = edges[i], edges[i + 1]
            mid = (lo + hi) / 2
            inner = mat is None
            p = {"w": r3(hi - lo), "h": self.h, "t": t, **({"wash": wash or self.scheme} if inner else {"mat": mat})}
            if cuts:
                at, w, h, sill = cuts[i]
                p["opening"] = {"width": w, "height": h, "sill": sill, "offset": r3(at - mid)}
            # local +X of a wall turned by yaw is (cos, -sin)
            yaw = r3(math.degrees(math.atan2(-uz, ux)))
            self.walls.append({"name": "%s_%d" % (name, i), "kind": "partition" if inner else "wall", "at": [r3(a[0] + ux * mid), y, r3(a[1] + uz * mid)], "yaw": yaw, "params": p})

    def shell(self, door, windows, upper=(), foot=2.6):
        """door: x of the front door. windows/upper: {"f"|"b"|"l"|"r": [where along the wall, ...]} by storey."""
        x0, x1, z0, z1 = self.x0, self.x1, self.z0, self.z1
        w, d, cx, cz = x1 - x0, z1 - z0, (x0 + x1) / 2, (z0 + z1) / 2
        self.front = door
        e = self.extra
        e.append({"name": "foundation", "kind": "block", "at": [cx, -foot, cz], "params": {"w": r3(w + .3), "h": foot, "d": r3(d + .3), "mat": "stone"}})
        e.append({"name": "ground_floor", "kind": "boards", "at": [cx, 0, cz], "params": {"w": r3(w), "d": r3(d), "t": FLOOR}})
        for s in range(self.storeys):
            mat = self.low if s == 0 else self.high
            wins = windows if s == 0 else upper
            def holes(side, start, sign):
                out = [(abs(at - start), WIN[0], WIN[1], WIN[2]) for at in wins.get(side, [])]
                if side == "f" and s == 0:
                    out.append((abs(door - start), DOOR_W, DOOR_H, 0.0))
                return out
            self.wall("front%d" % s, (x0, z1 - T / 2), (x1, z1 - T / 2), s, holes("f", x0, 1), mat, T)
            self.wall("back%d" % s, (x0, z0 + T / 2), (x1, z0 + T / 2), s, holes("b", x0, 1), mat, T)
            self.wall("left%d" % s, (x0 + T / 2, z0), (x0 + T / 2, z1), s, holes("l", z0, 1), mat, T)
            self.wall("right%d" % s, (x1 - T / 2, z0), (x1 - T / 2, z1), s, holes("r", z0, 1), mat, T)
            if mat == "plaster":
                self.line(s, w, d, cx, cz)
            y = s * self.h + WIN[2]
            for side, ats in wins.items():
                for at in ats:
                    x, z, yaw = {"f": (at, z1 - T / 2, 0), "b": (at, z0 + T / 2, 180), "l": (x0 + T / 2, at, 270), "r": (x1 - T / 2, at, 90)}[side]
                    self.panes.append([r3(x), y, r3(z), yaw])
                    ix, iz = {"f": (0, -1), "b": (0, 1), "l": (1, 0), "r": (-1, 0)}[side]
                    self.days += [r3(x + ix * 1.0), r3(y + .75), r3(z + iz * 1.0)]
                    self.curtain(s, side, at)
        top = self.storeys * self.h
        # the ridge runs front to back, so the street sees gables
        e.append({"name": "gables", "kind": "gable", "repeat": [[cx, top, r3(z1 - T / 2)], [cx, top, r3(z0 + T / 2)]], "params": {"w": r3(w), "rise": self.rise, "t": T, "mat": self.high}})
        e.append({"name": "roof", "kind": "pitched_roof", "at": [cx, top, cz], "yaw": 90, "params": {"w": r3(d + .7), "d": r3(w + .5), "rise": self.rise, "t": .12, "overhang": .35, "mat": "roof"}})
        e.append({"name": "ceiling", "kind": "floor_slab", "at": [cx, r3(top - .1), cz], "params": {"w": r3(w - T * 2), "d": r3(d - T * 2), "t": .1, "mat": "planks"}})
        e.append({"name": "doorstep", "kind": "stairs", "at": [door, -1.6, r3(z1 + 2.1)], "params": {"w": 1.8, "rise": 1.72, "riser": .3, "tread": .35, "mat": "stone"}})
        e.append({"name": "leaf_0", "kind": "door", "at": [door, FLOOR + .02, r3(z1 - T / 2)], "params": {"w": DOOR_W, "h": DOOR_H - FLOOR - .02, "t": T, "side": 1, "swing": 152, "seed": self.seed}})

    def line(self, s, w, d, cx, cz):
        """Fresh limewash inside the plaster walls of storey s, cut like the modules they cover."""
        panels = []
        for p in self.walls:
            side = p["name"][:-1].rstrip("_0123456789")
            if not p["name"].startswith(("front%d" % s, "back%d" % s, "left%d" % s, "right%d" % s)):
                continue
            yaw, (nx, nz) = {"front": (180, (0, -1)), "back": (0, (0, 1)), "left": (90, (1, 0)), "right": (-90, (-1, 0))}[side]
            off = T / 2 + .012
            q = [r3(p["at"][0] + nx * off), r3(p["at"][2] + nz * off), yaw, p["params"]["w"], self.h]
            o = p["params"].get("opening")
            if o:
                # the module's own +X, seen from inside, runs the other way for a wall one looks at from behind
                same = abs(((p["yaw"] - yaw) % 360)) < 1
                q += [o["offset"] if same else r3(-o["offset"]), o["sill"], o["width"], o["height"]]
            panels.append(q)
        self.extra.append({"name": "lining_%d" % s, "kind": "lining", "at": [0, s * self.h, 0], "far": FAR, "params": {"wash": self.scheme, "panels": panels}})

    def curtain(self, storey, side, at):
        """Hung in whichever room lies behind that window."""
        x, z = {"f": (at, self.z1 - T), "b": (at, self.z0 + T), "l": (self.x0 + T, at), "r": (self.x1 - T, at)}[side]
        self.panes_in = getattr(self, "panes_in", [])
        self.panes_in.append((storey, x, z, FACING[side]))

    def way(self, x, z, along_x):
        self.ways.append((x, z, along_x))

    # -- rooms -------------------------------------------------------------------------------------------------
    def room(self, name, x0, x1, z0, z1, storey=0, scheme=None):
        self.rooms[name] = {"box": (x0, x1, z0, z1), "s": storey, "scheme": scheme or self.scheme, "items": []}
        return Room(self, name)

    def base(self, storey):
        return storey * self.h + FLOOR

    def prop(self, scene, at, yaw, what=None, **values):
        self.count[scene] = self.count.get(scene, 0) + 1
        self.props.append({"scene": SCENES + scene + ".tscn", "at": [r3(at[0]), r3(at[1]), r3(at[2])], "yaw": r3(yaw),
                           "set": {"id": "%s_%d" % (what or scene, self.count[scene]), **values}})

    def yard(self, *things):
        """Things out of doors, (k, x, z, yaw): their feet reach well under the turf."""
        self.outside = [{"k": k, "at": [x, 0, z], "yaw": yaw} for k, x, z, yaw in things]

    # -- out ---------------------------------------------------------------------------------------------------
    def layout(self):
        for storey, x, z, yaw in getattr(self, "panes_in", []):
            for room in self.rooms.values():
                a, b, c, d = room["box"]
                if room["s"] == storey and a - .3 < x < b + .3 and c - .3 < z < d + .3:
                    room["items"].append({"k": "curtains", "at": [x, WIN[2] + WIN[1] + .08 - FLOOR, z], "yaw": yaw, "w": WIN[0], "h": 1.5})
                    break
        pieces = list(self.extra) + self.walls
        pieces.append({"name": "pane_0", "kind": "casement", "repeat": self.panes, "params": {"w": WIN[0], "h": WIN[1], "t": T}})
        for i, (name, room) in enumerate(self.rooms.items()):
            items = [dict(it, at=[r3(v) for v in it["at"]], yaw=r3(it.get("yaw", 0))) for it in room["items"]]
            pieces.append({"name": "room_" + name, "kind": "room", "at": [0, r3(self.base(room["s"])), 0], "far": FAR,
                           "params": {"scheme": room["scheme"], "seed": self.seed * 10 + i, "items": items}})
        if getattr(self, "outside", None):
            pieces.append({"name": "yard", "kind": "room", "at": [0, 0, 0], "far": 60.0, "params": {"scheme": self.scheme, "seed": self.seed, "yard": 1, "items": self.outside}})
        if self.mirror:
            pieces = [flip(p) for p in pieces]
        hx0, hx1 = (-self.x1, -self.x0) if self.mirror else (self.x0, self.x1)
        door = -self.front if self.mirror else self.front
        return {"_comment": self.says + " Written by tools/build_homes.py.", "name": self.name,
                "keep_out": [[r3(hx0 - .2), r3(self.z0 - .2), r3(hx1 - hx0 + .4), r3(self.z1 - self.z0 + .4)], [r3(door - 1), self.z1, 2.0, 2.4]], "pieces": pieces}

    def site_props(self, site, own, whose):
        out = []
        for p in self.props:
            p = json.loads(json.dumps(p))
            if self.mirror:
                p["at"][0], p["yaw"] = r3(-p["at"][0]), r3(-p["yaw"])
            p["set"]["id"] = "%s_%s" % (site, p["set"]["id"])
            if p["scene"].endswith("sleep_bed.tscn"):
                p["set"].update({"home": site, "own": own, "whose": whose})
            out.append(p)
        days = [(-v if self.mirror and i % 3 == 0 else v) for i, v in enumerate(self.days)]
        out.append({"scene": SCENES + "home_light.tscn", "at": [0, 0, 0], "set": {"windows": days}})
        return out


def flip(p):
    p = json.loads(json.dumps(p))
    if "at" in p:
        p["at"][0] = r3(-p["at"][0])
    if "yaw" in p:
        p["yaw"] = r3(-p["yaw"])
    if "repeat" in p:
        p["repeat"] = [[r3(-q[0]), q[1], q[2]] + ([r3(-q[3])] if len(q) > 3 else []) for q in p["repeat"]]
    if p["kind"] in ("wall", "partition") and "opening" in p["params"]:
        p["params"]["opening"]["offset"] = r3(-p["params"]["opening"]["offset"])
    if p["kind"] == "lining":
        for q in p["params"]["panels"]:
            q[0], q[2] = r3(-q[0]), r3(-q[2])
            if len(q) > 5:
                q[5] = r3(-q[5])
    if p["kind"] == "room":
        for it in p["params"]["items"]:
            it["at"][0], it["yaw"] = r3(-it["at"][0]), r3(-it["yaw"])
    if p["kind"] == "door":
        p["params"]["side"] = -p["params"].get("side", 1)
    return p


class Room:
    def __init__(self, home, name):
        self.h, self.name, self.d = home, name, home.rooms[name]
        self.x0, self.x1, self.z0, self.z1 = self.d["box"]

    def put(self, k, x, z, yaw=0.0, y=0.0, **kw):
        """A thing at x, z. Furniture of the older kits (a hearth, a chest) stays a piece of its own."""
        s = self.d["s"]
        if k in ("fireplace", "chest", "barrel", "weapon_rack", "stool"):
            self.h.extra.append({"name": "hearth_%s" % self.name if k == "fireplace" else "%s_%s_%d" % (k, self.name, len(self.h.extra)), "kind": k,
                                 "at": [r3(x), r3(self.h.base(s) + y), r3(z)], "yaw": r3(yaw), **({} if k == "fireplace" else {"far": FAR}), "params": {"seed": len(self.h.extra), **kw}})
            self.d.setdefault("solid", []).append((k, x, z, yaw, kw))
        else:
            self.d["items"].append({"k": k, "at": [x, y, z], "yaw": yaw, **kw})
        self.uses(k, x, self.h.base(s) + y, z, yaw, kw)
        return self

    def against(self, side, at, k, off=0.02, **kw):
        x, z = {"b": (at, self.z0 + off), "f": (at, self.z1 - off), "l": (self.x0 + off, at), "r": (self.x1 - off, at)}[side]
        return self.put(k, x, z, FACING[side], **kw)

    def uses(self, k, x, y, z, yaw, kw):
        """What one can do with the thing."""
        a = math.radians(yaw)
        def spot(dx, dz, dy=0.0):
            return [x + dx * math.cos(a) + dz * math.sin(a), y + dy, z - dx * math.sin(a) + dz * math.cos(a)]
        p = self.h.prop
        if k == "settle":
            p("seat", spot(-.3, .5), yaw, "couch", prompt="Sit on the couch")
        elif k == "armchair":
            p("seat", spot(0, .5), yaw, "armchair")
        elif k in ("chair", "bench"):
            p("seat", spot(0, 0), yaw, k)
        elif k == "bed":
            p("sleep_bed", spot(0, 1.15), yaw, "bed")
        elif k == "tub":
            p("bath", spot(0, 0), yaw)
        elif k == "cooker":
            p("cook", spot(0, .5), yaw)
        elif k == "wardrobe":
            p("wardrobe", spot(0, .5), yaw)
        elif k == "side_table":
            p("candles", spot(0, 0, .605), yaw)


def check(home):
    """What stands in what, and whether somebody 0.35 m round can get from the door to everything there is to do."""
    wrong = []
    step = .1
    for storey in range(home.storeys):
        solid = []
        for name, room in home.rooms.items():
            if room["s"] != storey:
                continue
            x0, x1, z0, z1 = room["box"]
            mine = []
            for k, x, z, yaw, kw in [(i["k"], i["at"][0], i["at"][2], i["yaw"], i) for i in room["items"]] + room.get("solid", []):
                w, d, wall, body = SIZE[k]
                w, d = float(kw.get("w", w)) + (.7 if k == "fireplace" else 0), float(kw.get("d", d))
                a = math.radians(yaw)
                c = (x + (d / 2 if wall else 0) * math.sin(a), z + (d / 2 if wall else 0) * math.cos(a))
                hw, hd = (w / 2, d / 2) if abs(math.cos(a)) > .7 else (d / 2, w / 2)
                box = (c[0] - hw, c[0] + hw, c[1] - hd, c[1] + hd)
                if k not in ("curtains", "screen") and (box[0] < x0 - .06 or box[1] > x1 + .06 or box[2] < z0 - .06 or box[3] > z1 + .06):
                    wrong.append("%s: %s sticks out of the room %s" % (name, k, [r3(v) for v in box]))
                if body:
                    for other, o in mine:
                        if min(box[1], o[1]) - max(box[0], o[0]) > .04 and min(box[3], o[3]) - max(box[2], o[2]) > .04 and {k, other} != {"chair", "table"} and {k, other} != {"bench", "table"}:
                            wrong.append("%s: %s stands in %s" % (name, k, other))
                    mine.append((k, box))
            solid += [b for _, b in mine]
        solid += home.blocks.get(storey, []) if hasattr(home, "blocks") else []
        # flood from the door (or the head of the stairs)
        free = lambda x, z: any(r["s"] == storey and r["box"][0] + .35 < x < r["box"][1] - .35 and r["box"][2] + .35 < z < r["box"][3] - .35 for r in home.rooms.values()) \
            or any(abs(x - wx) < (WAY_W / 2 - .35 if along else .75) and abs(z - wz) < (.75 if along else WAY_W / 2 - .35) for wx, wz, along in home.ways_on.get(storey, []))
        clear = lambda x, z: free(x, z) and all(not (b[0] - .33 < x < b[1] + .33 and b[2] - .33 < z < b[3] + .33) for b in solid)
        start = home.start[storey]
        seen, todo = set(), [(round(start[0] / step), round(start[1] / step))]
        while todo:
            q = todo.pop()
            if q in seen or not clear(q[0] * step, q[1] * step):
                continue
            seen.add(q)
            todo += [(q[0] + 1, q[1]), (q[0] - 1, q[1]), (q[0], q[1] + 1), (q[0], q[1] - 1)]
        for name, room in home.rooms.items():
            if room["s"] == storey:
                x0, x1, z0, z1 = room["box"]
                n = sum(1 for q in seen if x0 < q[0] * step < x1 and z0 < q[1] * step < z1)
                if n * step * step < 1.2:
                    wrong.append("%s: only %.1f m2 of it can be walked" % (name, n * step * step))
        for p in home.props:
            if not (home.base(storey) - .1 < p["at"][1] < home.base(storey) + 1.5):
                continue
            near = min([math.hypot(q[0] * step - p["at"][0], q[1] * step - p["at"][2]) for q in seen] or [99])
            if near > 2.3:
                wrong.append("%s cannot be reached (%.1f m)" % (p["set"]["id"], near))
    return wrong


def write(path, text):
    old = open(path, encoding="utf8").read() if os.path.exists(path) else None
    if old != text:
        with open(path, "w", encoding="utf8", newline="\n") as f:
            f.write(text)
        print("wrote", os.path.relpath(path, ROOT))


def dump(layout):
    head = ",\n".join('  %s: %s' % (json.dumps(k), json.dumps(v)) for k, v in layout.items() if k != "pieces")
    return "{\n" + head + ',\n  "pieces": [\n' + ",\n".join("    " + json.dumps(p) for p in layout["pieces"]) + "\n  ]\n}\n"


def main():
    homes = home_plans.build(Home)
    bad = 0
    for home, _wearers in homes:
        for line in check(home):
            bad += 1
            print("  %-18s %s" % (home.name, line))
    if bad or "--check" in sys.argv:
        print("%d things in the way" % bad)
        if bad and "--force" not in sys.argv:
            return
    os.makedirs(OUT, exist_ok=True)
    for home, _wearers in homes:
        write(os.path.join(OUT, home.name + ".json"), dump(home.layout()))
    raw = open(SITES, encoding="utf8").read()
    data = json.loads(raw)
    by_id = {s["id"]: s for s in data["sites"]}
    for home, wearers in homes:
        for wearer in wearers:
            site = by_id.get(wearer["id"])
            if site is None:
                site = {"id": wearer["id"]}
                data["sites"].append(site)
            site["layout"] = "res://data/structures/homes/%s.json" % home.name
            for key in ("at", "yaw"):
                if key in wearer:
                    site[key] = wearer[key]
            keep = [p for p in site.get("props", []) if not p["scene"].startswith(SCENES)]
            for p in keep: # who lives there and what lies there keep their ids and find a free place
                what = p["scene"].rsplit("/", 1)[1].split(".")[0]
                if what in wearer.get("move", {}):
                    p["at"] = wearer["move"][what]
            site["props"] = keep + home.site_props(wearer["id"], wearer.get("own", False), wearer.get("whose", ""))
    write(SITES, home_plans.dump_sites(data, raw))


if __name__ == "__main__":
    main()
