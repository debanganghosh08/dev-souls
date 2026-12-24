extends RefCounted
## A casement for a hole in a wall: an oak frame, a mullion and a transom, leaded glass, and a pair of plank shutters
## folded back against the wall outside. From the street the panes show the sky by day and the fire within once it gets
## dark; from the room they show the day. Set at the middle of the sill, +Z out of the house. The glass is solid: nobody dives
## through a window.

const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const FRAME := 0.07


static func casement(w: float, h: float, t: float, p: Dictionary, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("casement" + name)
	var out: KitSkin = Forms.skin("casementout")
	var room: KitSkin = Forms.skin("casementin")
	var z: float = t * 0.12
	var half: float = w * 0.5
	b.add_box(Forms.at(0.0, h * 0.5, z), Vector3(w, h, 0.08))
	for side: float in [-1.0, 1.0]:
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * (half - FRAME * 0.5), h * 0.5, z)), Vector3(h, FRAME, 0.1), 0.008, 0.42)
	for y: float in [FRAME * 0.5, h - FRAME * 0.5]:
		s.beam(Forms.at(0.0, y, z), Vector3(w, FRAME, 0.1), 0.008, 0.42)
	s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, h * 0.5, z)), Vector3(h, 0.05, 0.075), 0.006, 0.4)
	if h > 1.05:
		s.beam(Forms.at(0.0, h * 0.62, z), Vector3(w, 0.045, 0.07), 0.006, 0.4)
	# The sill board, proud of the wall and sloped to throw the rain off.
	s.beam(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 0.0, t * 0.5 + 0.03)), Vector3(w + 0.16, 0.05, 0.2), 0.008, 0.5)
	var i: float = half - FRAME * 0.8
	out.quad(Vector3(-i, 0.04, z + 0.012), Vector3(i, 0.04, z + 0.012), Vector3(i, h - 0.04, z + 0.012), Vector3(-i, h - 0.04, z + 0.012))
	room.quad(Vector3(i, 0.04, z - 0.012), Vector3(-i, 0.04, z - 0.012), Vector3(-i, h - 0.04, z - 0.012), Vector3(i, h - 0.04, z - 0.012))
	if bool(p.get("shutters", true)):
		for side: float in [-1.0, 1.0]:
			var ajar: float = s.rng.randf_range(0.05, 0.22)
			var hinge := Vector3(side * (half + 0.02), 0.0, t * 0.5 + 0.075)
			var turn := Transform3D(Basis(Vector3.UP, -side * ajar), hinge)
			var wide: float = half - 0.01
			var boards: int = maxi(2, roundi(wide / 0.17))
			var each: float = wide / float(boards)
			for k: int in boards:
				var drop: float = s.rng.randf_range(-0.012, 0.012)
				s.beam(turn * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * each * (float(k) + 0.5), h * 0.5 + drop, 0.0)),
						Vector3(h - 0.02, each - 0.008, 0.028), 0.005, s.rng.randf_range(0.35, 0.6))
			for y: float in [h * 0.2, h * 0.8]:
				s.beam(turn * Forms.at(side * wide * 0.5, y, 0.026), Vector3(wide - 0.04, 0.09, 0.024), 0.005, 0.3)
	return Forms.piece("casement", b, [[s, "planks"], [out, "pane" if bool(p.get("dark", false)) else "glow"], [room, "daypane"]])
