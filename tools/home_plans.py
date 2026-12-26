"""The plans build_homes.py draws from: who lives where, room by room. A plan is a function of taste, so that nine
homes share three carcasses and no two look alike inside."""
import json

WAY_W, WAY_H = 1.2, 2.3


def dump_sites(data, _raw):
    return json.dumps(data, indent="\t", ensure_ascii=False) + ("\n" if _raw.endswith("\n") else "")


def part(home, name, a, b, ways=(), storey=0, cloth=None, wash=None):
    """A partition with doorways at `ways` metres from a; `cloth` hangs a curtain in them, seen from that room."""
    home.wall(name, a, b, storey, [(w, WAY_W, WAY_H, 0.0) for w in ways], wash=wash)
    along = a[1] == b[1]
    if not hasattr(home, "ways_on"):
        home.ways_on = {}
    for w in ways:
        x, z = (a[0] + w, a[1]) if along else (a[0], a[1] + w)
        home.ways_on.setdefault(storey, []).append((x, z, along))
        if cloth:
            room = home.rooms[cloth]
            room["items"].append({"k": "screen", "at": [x, 2.2, z], "yaw": 0 if along else 90, "w": WAY_W, "h": 2.05, "open": .5})


def table(room, x, z, w=1.7, yaw=0, chairs=True, benches=False):
    room.put("table", x, z, yaw, w=w)
    turned = abs(yaw) == 90
    for side in (-1, 1):
        for dx in ([0] if benches else ([-.4, .4] if w > 1.3 else [0])):
            px, pz = (x + side * .72, z + dx) if turned else (x + dx, z + side * .72)
            back = {(-1, False): 0, (1, False): 180, (-1, True): 90, (1, True): -90}[(side, turned)]
            if benches:
                room.put("bench", px, pz, back, w=w - .2)
            elif chairs:
                room.put("chair", px, pz, back, alt=side > 0)


def plan_long(Home, name, scheme, x=(-5.5, 5.5), z=(-5.0, 4.0), work="loom", tub="copper", canopy=False, pet="cat", rug="border", bed=1.5, own=False, **kw):
    """One storey: living room and kitchen to the street, bedroom, bathroom and privy behind."""
    h = Home(name, x[0], x[1], z[0], z[1], h=2.9, scheme=scheme, storeys=1, **kw)
    il, ir, ib, it = x[0] + .4, x[1] - .4, z[0] + .4, z[1] - .4   # inner faces
    split = .9                                                     # living | kitchen
    mid = -.45                                                     # front | back rooms
    bx = -1.0                                                      # bedroom | bath
    px = 2.7                                                       # bath | privy
    live = h.room("living", il, split - .08, mid + .08, it)
    cook = h.room("kitchen", split + .08, ir, mid + .08, it)
    bedr = h.room("bed", il, bx - .08, ib, mid - .08)
    bath = h.room("bath", bx + .08, px - .08, ib, mid - .08)
    priv = h.room("privy", px + .08, ir, ib, mid - .08)
    h.shell(-1.2, {"f": [-3.6, 3.3], "b": [-3.2, .85], "l": [-2.7], "r": [1.5]})
    part(h, "part_kitchen", (split, mid), (split, it), [1.3])
    part(h, "part_back", (il, mid), (ir, mid), [-1.9 - il, .1 - il, 3.55 - il])
    part(h, "part_bed", (bx, ib), (bx, mid))
    part(h, "part_privy", (px, ib), (px, mid))
    h.rooms["bath"]["items"].append({"k": "screen", "at": [.1, 2.2, mid], "yaw": 0, "w": WAY_W, "h": 2.05, "open": .5})
    h.rooms["privy"]["items"].append({"k": "screen", "at": [3.55, 2.2, mid], "yaw": 0, "w": WAY_W, "h": 2.05, "open": .4})
    h.start = {0: (-1.2, it - .5)}

    live.against("l", 1.65, "fireplace", w=1.1, h=2.7, mat="stone", energy=2.2)
    h.extra.append({"name": "chimney", "kind": "block", "at": [il + .3, 2.9, 1.65], "params": {"w": .9, "h": h.rise + 1.0, "d": 1.1, "mat": "stone"}})
    live.put("settle", -3.1, mid + .1, 0)
    live.put("rug", -3.2, 1.75, 0, w=2.6, d=1.9, style=rug)
    live.put("armchair", -3.9, it - .1, 180 - 24)
    live.put("side_table", -4.75, mid + .5)
    live.put("basket", -4.55, 2.95, 40, who=pet)
    live.against("r", 3.0, "sideboard", w=1.0)
    live.put("pegs", -.2, it - .02, 180)
    live.put("footstool", -3.0, 1.35, 20)

    cook.against("r", -.05 + .85, "cooker", w=1.6, h=2.78)
    cook.against("b", 1.95, "larder", w=1.2)
    cook.put("worktable", 2.75, 1.55, 90, w=1.4) if ir < 4.9 else table(cook, 2.95, 1.75, w=1.4, yaw=90)
    cook.against("f", 3.3 if ir > 4.9 else 2.9, "sink", w=1.3)
    cook.put("herbs", 3.1, .4, 0, y=2.72, w=1.5)
    if ir > 4.9:
        cook.against("r", 2.9, "larder", w=1.1)

    bedr.against("l", -2.7, "bed", w=bed, canopy=canopy)
    bedr.put("rug", -3.0, -2.7, 90, w=1.9, d=1.1, style="fleece")
    bedr.against("b", -2.0, "wardrobe", w=1.3)
    bedr.against("b", il + .75, "dressing_table")
    bedr.put("side_table", il + .3, -1.55)
    if own:
        bedr.put("weapon_rack", bx - .36, -2.75, -90, w=1.3, h=1.5, spears=3)
    else:
        bedr.against("r", -2.6, "tapestry", y=2.25, w=1.3, h=1.5)
    bedr.against("f", -3.8, {"loom": "loom", "wheel": "clothes_rail", "books": "shelves", "desk": "desk"}[work])

    bath.against("b", -.0, "washstand")
    bath.put("tub", 1.35, -3.0 if tub == "copper" else -3.05, 90, mat=tub)
    bath.put("rug", .15, -2.6, 90, w=1.5, d=.8, style="stripe")
    bath.against("l", -1.6, "towel_rail")
    bath.put("side_table", 2.25, -1.35)
    bath.put("plant", 2.3, ib + .3)
    priv.against("b", (px + ir) / 2, "privy", w=min(1.6, ir - px - .3))
    if ir > 4.9:
        priv.against("l", -2.3, "washstand")
        priv.against("r", -1.9, "clothes_rail", w=1.2)
    else:
        priv.put("rug", (px + ir) / 2, -2.4, 0, w=1.0, d=.8, style="braid")
    return h


def plan_tall(Home, name, scheme, work="desk", tub="oak", canopy=True, pet="dog", rug="braid", bed=1.6, **kw):
    """Two storeys: living room with the stair, kitchen and privy below; bedroom, bathroom and a landing above."""
    h = Home(name, -4.2, 4.2, -5.0, 4.0, h=3.0, scheme=scheme, storeys=2, rise=kw.pop("rise", 2.3), **kw)
    il, ir, ib, it = -3.8, 3.8, -4.6, 3.6
    mid, sx = -1.25, 2.55
    live = h.room("living", il, ir, mid + .08, it)
    cook = h.room("kitchen", il, 1.12, ib, mid - .08)
    priv = h.room("privy", 1.28, ir, ib, mid - .08)
    bedr = h.room("bed", il, sx - .08, -.85, it, 1)
    bath = h.room("bath", il, .62, ib, -1.01, 1)
    land = h.room("landing", .78, ir, ib, -1.01, 1)
    h.shell(-1.2, {"f": [.6], "b": [-1.6], "l": [-2.9], "r": [-3.2]}, {"f": [-1.2], "b": [-1.6, 2.2], "l": [1.6], "r": [-2.6]})
    part(h, "part_back", (il, mid), (ir, mid), [-1.6 - il])
    part(h, "part_privy", (1.2, ib), (1.2, mid), [1.2], cloth="privy")
    part(h, "part_bed", (il, -.93), (sx, -.93), [1.6 - il], 1)
    part(h, "part_bath", (.7, ib), (.7, -1.01), [1.9], 1, cloth="bath")
    part(h, "part_stair", (sx, -.93), (sx, it), (), 1)
    h.extra.append({"name": "stair", "kind": "house_stair", "at": [3.2, .12, 2.5], "params": {"w": 1.16, "rise": 3.0, "riser": .25, "tread": .3}})
    h.extra.append({"name": "stair_rail", "kind": "block", "at": [2.58, .12, .05], "params": {"w": .06, "h": .95, "d": 2.2, "mat": "planks"}})
    for i, (a, b, c, d) in enumerate([(il, sx + .07, ib, it), (sx + .07, ir, 2.5, it), (sx + .07, ir, ib, -1.1)]):
        h.extra.append({"name": "upper_floor_%d" % i, "kind": "boards", "at": [(a + b) / 2, 3.0, (c + d) / 2], "params": {"w": round(b - a, 3), "d": round(d - c, 3), "t": .12}})
    h.start = {0: (-1.2, it - .5), 1: (3.2, -1.5)}
    h.blocks = {0: [(2.55, ir, -1.1, 2.5)]}

    live.against("l", 1.3, "fireplace", w=1.2, h=2.88, mat="stone", energy=2.4)
    h.extra.append({"name": "chimney", "kind": "block", "at": [il + .3, 6.0, 1.3], "params": {"w": .9, "h": h.rise + .9, "d": 1.1, "mat": "stone"}})
    live.put("settle", .55, mid + .1, 0)
    live.put("rug", -.9, 1.1, 0, w=2.7, d=1.9, style=rug)
    live.put("armchair", -3.05, it - .12, 180 - 30)
    live.put("armchair", -2.9, mid + .2, 28)
    live.put("side_table", 1.85, mid + .45)
    live.put("basket", 1.5, it - .45, 200, who=pet)
    live.put("footstool", -1.1, .75, 10)

    cook.against("b", .1, "cooker", w=1.7, h=2.88)
    cook.against("b", -2.95, "sink", w=1.3)
    table(cook, -2.6, -2.55, w=1.2, yaw=90, chairs=True)
    cook.put("herbs", -.6, -3.2, 0, y=2.8, w=1.5)
    cook.against("r", -1.95, "larder", w=.95)

    priv.against("b", 2.95, "privy", w=1.4)
    priv.against("r", -2.0, "washstand")
    priv.put("rug", 2.4, -2.9, 0, w=1.1, d=.8, style="stripe")

    bedr.against("l", 1.6, "bed", off=.05, w=bed, canopy=canopy) if canopy else bedr.against("l", 1.6, "bed", w=bed)
    bedr.put("rug", -.35, 1.7, 90, w=2.2, d=1.5, style="border")
    bedr.against("b", -2.9, "wardrobe", w=1.4)
    bedr.against("r", 2.75, "dressing_table")
    bedr.put("side_table", il + .35, .45)
    bedr.against("f", .75, {"desk": "desk", "books": "shelves", "wheel": "clothes_rail", "loom": "loom"}[work])
    bedr.against("r", 1.0, "tapestry", y=2.3, w=1.2, h=1.4)

    bath.put("tub", -2.75, -3.0, 90, mat=tub)
    bath.against("b", -.35, "washstand")
    bath.put("rug", -1.2, -2.7, 90, w=1.6, d=.9, style="stripe")
    bath.against("f", -2.2, "towel_rail")
    bath.put("side_table", -3.4, -1.4)
    bath.put("plant", -3.45, ib + .3)
    land.against("b", 3.2, "shelves", w=1.0) if work != "books" else land.against("b", 3.2, "clothes_rail", w=1.0)
    land.put("rug", 2.2, -2.5, 90, w=1.9, d=1.1, style="border")
    land.put("candelabra", 3.55, -3.55)
    if work in ("desk", "loom"):
        land.put("spinning_wheel", 1.4, -4.0, 0)
    return h


def plan_manor(Home):
    """The women's hall of the Sisterhood: a great living hall, a library, a kitchen, a bath house and a washroom below,
    four bedrooms, a sewing room and a second bath above."""
    h = Home("sisters_hall", -9.0, 9.0, -6.5, 5.5, h=3.3, scheme="wine", low="blocks", high="plaster", storeys=2, rise=3.4, seed=41,
             says="The women's hall of the Sisterhood, two storeys: hall, library, dining kitchen, bath house, washroom; four bedrooms, sewing room, bath.")
    il, ir, ib, it = -8.6, 8.6, -6.1, 5.1
    a, b, mid = -3.4, 3.9, -1.6
    hall = h.room("hall", a + .08, b - .08, mid + .08, it)
    libr = h.room("library", il, a - .08, mid + .08, it, scheme="moss")
    dine = h.room("dining", b + .08, ir, mid + .08, it, scheme="honey")
    bath = h.room("bath", il, a - .08, ib, mid - .08, scheme="sea")
    cook = h.room("kitchen", b + .08, ir, ib, mid - .08, scheme="honey")
    wash = h.room("washroom", .6, b - .08, ib, mid - .08, scheme="lilac")
    back = h.room("backhall", a + .08, .44, ib, mid - .08)
    h.shell(-1.2, {"f": [-6.0, 1.8, 6.2], "b": [-6.0, 2.2, 6.2], "l": [2.4, -3.8], "r": [2.0, -3.6]},
            {"f": [-6.0, -.9, 6.2], "b": [-6.0, 6.2], "l": [2.4, -3.8], "r": [2.0, -3.8]}, foot=3.0)
    part(h, "part_lib", (a, mid), (a, it), [3.2])
    part(h, "part_dine", (b, mid), (b, it), [.72])
    part(h, "part_back", (il, mid), (ir, mid), [-.9 - il, 6.2 - il])
    part(h, "part_bath", (a, ib), (a, mid), [2.0], cloth="bath")
    part(h, "part_wash", (.52, ib), (.52, mid), [3.6], cloth="washroom")
    part(h, "part_kitchen", (b, ib), (b, mid))
    # the stair climbs the back hall's right side, toward the back wall, and comes out on the gallery
    h.extra.append({"name": "stair", "kind": "house_stair", "at": [2.9, .12, 3.8], "params": {"w": 1.5, "rise": 3.3, "riser": .25, "tread": .3}})
    h.extra.append({"name": "stair_rail", "kind": "block", "at": [2.1, .12, 1.4], "params": {"w": .07, "h": .95, "d": 2.4, "mat": "planks"}})
    top = 3.8 - 14 * .3
    for i, (p, q, r, s) in enumerate([(il, 2.05, ib, it), (2.05, ir, ib, top), (3.75, ir, top, it), (2.05, 3.75, 3.8, it)]):
        h.extra.append({"name": "upper_floor_%d" % i, "kind": "boards", "at": [round((p + q) / 2, 3), 3.3, round((r + s) / 2, 3)],
                        "params": {"w": round(q - p, 3), "d": round(s - r, 3), "t": .12}})
    h.blocks = {0: [(2.05, 3.75, top, 3.8)], 1: [(2.0, 3.8, top, 3.85)]}
    h.start = {0: (-1.2, it - .5), 1: (2.9, top - .8)}
    # above: a gallery across the house, bedrooms at the four corners, the sewing room to the street
    g0, g1 = -2.4, -.3
    gal = h.room("gallery", il, ir, g0 + .08, g1 - .08, 1)
    b1 = h.room("bed_rose", il, a - .08, g1 + .08, it, 1, "rose")
    sew = h.room("sewing", a + .08, 1.9, g1 + .08, it, 1, "lilac")
    b2 = h.room("bed_teal", b + .08, ir, g1 + .08, it, 1, "teal")
    b3 = h.room("bed_plum", il, a - .08, ib, g0 - .08, 1, "plum")
    ub = h.room("bath_up", a + .08, b - .08, ib, g0 - .08, 1, "teal")
    b4 = h.room("bed_meadow", b + .08, ir, ib, g0 - .08, 1, "meadow")
    part(h, "up_front_l", (il, g1), (1.98, g1), [-6.0 - il, -.9 - il], 1)
    part(h, "up_front_r", (b, g1), (ir, g1), [6.2 - b], 1)
    part(h, "up_back", (il, g0), (ir, g0), [-6.0 - il, .2 - il, 6.2 - il], 1)
    part(h, "up_rose", (a, g1), (a, it), (), 1)
    part(h, "up_stair", (1.98, g1), (1.98, it), (), 1)
    part(h, "up_teal", (b, g1), (b, it), (), 1)
    part(h, "up_plum", (a, ib), (a, g0), (), 1)
    part(h, "up_meadow", (b, ib), (b, g0), (), 1)
    h.rooms["bath_up"]["items"].append({"k": "screen", "at": [.2, 2.2, g0], "yaw": 0, "w": WAY_W, "h": 2.05, "open": .5})

    hall.against("l", -.2, "fireplace", w=1.4, h=3.18, mat="blocks", energy=2.8)
    h.extra.append({"name": "chimney", "kind": "block", "at": [a + .3, 6.6, -.2], "params": {"w": .9, "h": 4.2, "d": 1.2, "mat": "stone"}})
    hall.put("settle", 1.5, 1.25, -90, w=2.1)
    hall.put("rug", -.6, .2, 0, w=3.2, d=2.4, style="border")
    hall.put("armchair", -2.2, 1.75, 150)
    hall.put("footstool", -.6, .2, 0)
    hall.put("side_table", 1.2, 2.65)
    hall.put("candelabra", -2.95, 4.65)
    hall.put("plant", 1.45, it - .35, r=.2)
    hall.put("pegs", .35, it - .02, 180)
    libr.against("l", .3, "shelves", w=1.6, h=2.2)
    libr.against("l", 4.2, "shelves", w=1.4, h=2.2)
    libr.against("b", -6.8, "desk")
    libr.put("chair", -6.8, mid + 1.1, 180)
    libr.against("b", -5.0, "shelves", w=1.6, h=2.2)
    libr.put("armchair", -5.9, it - .5, 200)
    libr.put("rug", -5.9, 2.0, 0, w=3.0, d=2.2, style="border")
    libr.put("side_table", -4.7, 4.4)
    libr.put("basket", -7.3, 2.6, 30, who="cat")
    table(dine, 6.3, 2.0, w=2.6, yaw=0, benches=True)
    dine.against("l", 3.7, "sideboard", w=1.3)
    dine.put("rug", 6.3, 2.0, 0, w=3.3, d=2.2, style="stripe")
    dine.against("l", 1.4, "tapestry", y=2.6, w=1.3, h=1.6)
    dine.put("candelabra", 8.2, 4.7)
    dine.put("plant", 8.25, -1.1, r=.2)
    cook.against("b", 5.1, "cooker", w=2.0, h=3.18)
    cook.against("b", 7.3, "sink", w=1.4)
    cook.put("worktable", 6.2, -3.4, 0, w=1.7)
    cook.against("l", -3.0, "larder", w=1.4)
    cook.put("herbs", 6.2, -3.4, 0, y=3.05, w=1.7)
    bath.put("tub", -7.3, -4.4, 0, mat="copper")
    bath.put("tub", -7.3, -2.6, 0, mat="oak")
    bath.against("b", -4.6, "washstand")
    bath.against("f", -4.2, "towel_rail")
    bath.put("rug", -5.6, -3.7, 90, w=2.2, d=1.0, style="stripe")
    bath.put("side_table", -8.25, -3.5)
    bath.put("plant", -8.2, ib + .3)
    wash.against("b", 1.45, "privy", w=1.4)
    wash.against("r", -2.7, "washstand")
    wash.put("rug", 2.0, -3.4, 0, w=1.2, d=.9, style="braid")
    back.against("b", -1.4, "clothes_rail", w=1.6)
    back.put("rug", -1.4, -3.6, 90, w=2.6, d=1.2, style="stripe")

    gal.put("rug", -5.0, -1.35, 0, w=4.6, d=1.1, style="border")
    gal.against("l", -1.35, "tapestry", y=2.5, w=1.3, h=1.6)
    gal.against("r", -1.35, "tapestry", y=2.5, w=1.3, h=1.6)
    gal.put("candelabra", 5.0, g0 + .4)
    gal.put("candelabra", -3.4, g0 + .4)
    for room, x0, x1, side, canopy in [(b1, il, a, "l", True), (b2, b, ir, "r", True), (b3, il, a, "l", False), (b4, b, ir, "r", False)]:
        front = room in (b1, b2)
        z = 2.4 if front else -4.35
        s = 1 if side == "l" else -1
        wall = x0 if side == "l" else x1
        room.against(side, z, "bed", off=.05, w=1.6 if front else 1.4, canopy=canopy)
        room.put("rug", wall + s * 3.2, z, 90, w=1.9, d=1.2, style="fleece" if front else "braid")
        room.put("side_table", wall + s * .4, z + (1.2 if front else 1.05))
        if front:
            room.against("r" if side == "l" else "l", 4.0, "dressing_table")
            room.against("r" if side == "l" else "l", 1.6, "wardrobe", w=1.4)
        else:
            room.against("r" if side == "l" else "l", -4.6, "wardrobe", w=1.2)
    sew.against("r", 2.6, "loom")
    sew.against("l", 3.6, "clothes_rail", w=1.4)
    sew.against("l", 1.2, "desk")
    sew.put("spinning_wheel", -.9, 3.3, 20)
    sew.put("chair", -.9, 2.4, 0)
    sew.put("candelabra", 1.55, 1.1)
    sew.put("rug", -.8, 2.2, 0, w=2.4, d=1.7, style="braid")
    ub.put("tub", 2.3, -4.4, 90, mat="copper")
    ub.against("b", -.6, "washstand")
    ub.against("l", -4.6, "privy", w=1.3)
    ub.put("rug", .7, -4.0, 0, w=1.5, d=.9, style="stripe")
    ub.against("l", -3.2, "towel_rail")
    ub.put("side_table", 3.45, -3.2)
    return h


def build(Home):
    """Every home, and the sites that wear it: `move` finds who lives there and what lies there a free place."""
    out = []

    def add(home, site, folk=None, pickup=None, **kw):
        move = {k: ([-v[0] if home.mirror else v[0], v[1], v[2]]) for k, v in {"villager": folk, "pickup": pickup}.items() if v}
        out.append((home, [{"id": site, "move": move, **kw}]))

    folk, lies = [1.75, 0.0, 1.7], [-3.35, .14, -1.75]
    own = plan_long(Home, "home_wanderer", "sea", work="desk", tub="copper", pet="cat", rug="border", bed=1.6, low="stone", seed=11, own=True,
                    says="The player's own cottage: living room, kitchen, bedroom, bathroom, washroom.")
    own.yard(("washing_line", -1.6, -7.6, 4), ("bench", 2.6, -5.55, 180), ("plant", 1.55, -5.4, 0), ("plant", 3.65, -5.4, 0))
    add(own, "home_wanderer", own=True, at=[68, 116], yaw=180)
    add(plan_tall(Home, "home_smith", "rust", work="books", tub="oak", pet="dog", rug="braid", low="blocks", seed=21,
                  says="The smith's house: soot-dark wood, rust cloth, a wall of books upstairs."), "hollowmere_townhouse_01", folk, lies, whose="Rhosyn Pell")
    add(plan_tall(Home, "home_miller", "honey", work="wheel", tub="copper", canopy=False, pet="cat", rug="stripe", mirror=True, seed=22, rise=2.6,
                  says="The miller's house: honey and cream, flour on everything, a bright copper tub."), "hollowmere_townhouse_02", folk, lies, whose="Sunniva Hale", at=[-132, 262])
    add(plan_tall(Home, "home_widow", "plum", work="loom", tub="oak", pet="cat", rug="border", mirror=True, low="blocks", seed=23,
                  says="The widow's house: plum and old gold, the loom by the window."), "hollowmere_townhouse_04", folk, lies, whose="Ysolt Venn")
    add(plan_tall(Home, "home_joiner", "meadow", work="desk", tub="copper", pet="dog", rug="fleece", seed=24, rise=2.0,
                  says="The joiner's house: green paint and pale oak, everything made at home."), "hollowmere_townhouse_06", folk, lies, whose="Gytha Stone")
    add(plan_tall(Home, "home_carter", "teal", work="desk", tub="oak", canopy=False, pet="dog", rug="stripe", mirror=True, seed=25, high="planks",
                  says="The carter's house: teal and terracotta under boards."), "hollowmere_townhouse_07", folk, lies, whose="Willa Tarn")
    add(plan_tall(Home, "home_rosewood", "rose", work="wheel", tub="copper", canopy=True, pet="cat", rug="border", seed=31, low="blocks",
                  says="Rose and linen: a canopied bed, a rail of dresses."), "hollowmere_cottage_core_02", folk, at=[-92, 249], yaw=0, whose="Dorcas Finch")
    add(plan_tall(Home, "home_weaver", "lilac", work="loom", tub="oak", pet="cat", rug="stripe", seed=32, mirror=True, low="plaster",
                  says="The weaver's cottage: lilac and grey-green, a loom in the bedroom."), "hollowmere_cottage_mid_01", folk, at=[-76, 249], yaw=0, whose="Ines Calloway")
    add(plan_long(Home, "home_shepherd", "ash", work="books", tub="oak", pet="dog", rug="fleece", seed=33, low="stone", high="planks",
                  says="The shepherd's cottage: wool white and ash grey, fleeces on the floor."), "hollowmere_cottage_mid_02", at=[-65, 261], whose="Meilin Ashdown")
    add(plan_long(Home, "home_herbwife", "moss", work="desk", tub="copper", pet="cat", rug="braid", seed=34, mirror=True, low="blocks",
                  says="The herbwife's cottage: moss and rust, bundles drying from every beam."), "hollowmere_cottage_mid_03", at=[-163, 230], yaw=70, whose="Leoma Vance")
    add(plan_manor(Home), "sisters_hall", at=[84, 142], yaw=180, whose="the Sisters")
    return out
