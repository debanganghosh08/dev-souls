extends "res://tests/test_case.gd"
## C-CAST: every kind and every person loads and is dressed, the brain walks its states, blows open their
## window when the numbers say and never before, damage runs both ways, bosses change phase once and stay
## down, and whatever data/spawns/vale.json places stands on dry, level, open ground out of harm's way.

const DT := 1.0 / 60.0
const SPAWNS := "res://data/spawns/vale.json"
const VILLAGES: Array = [[-120, 250], [221, 166], [-208, -202]]

class Dummy:
	extends Node3D
	var taken: float = 0.0
	var safe: bool = false

	func take_damage(amount: float, _from: Node) -> float:
		if safe:
			return 0.0
		taken += amount
		return amount

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _enemy(kind: String) -> Enemy:
	var enemy := Enemy.new()
	enemy.setup(kind, 7)
	_nodes.append(enemy)
	return enemy


func _dummy(at: Vector3) -> Dummy:
	var out := Dummy.new()
	out.position = at
	_nodes.append(out)
	return out


func _brain(kind: String, seed_value: int = 11) -> EnemyBrain:
	var brain := EnemyBrain.new()
	brain.setup(EnemyTable.kind(kind), EnemyTable.moves(kind), seed_value)
	return brain


func _run(brain: EnemyBrain, seconds: float) -> int:
	var events: int = 0
	for i: int in ceili(seconds / DT):
		events |= brain.step(DT)
	return events


# --- data

func test_every_kind_is_whole() -> void:
	var kinds: Array = EnemyTable.kinds()
	assert_true(kinds.size() >= 13, "ten kinds and four bosses")
	var bosses: int = 0
	for id: String in kinds:
		var kind: Dictionary = EnemyTable.kind(id)
		bosses += 1 if kind.has("boss") else 0
		assert_true(float(kind.get("hp", 0.0)) > 0.0, "%s has health" % id)
		assert_true(float(kind.get("chase", 0.0)) < 7.0, "%s can be outrun by a sprint" % id)
		var moves: Array[EnemyMove] = EnemyTable.moves(id)
		assert_true(moves.size() >= 1, "%s has a move" % id)
		for move: EnemyMove in moves:
			var tag: String = "%s/%s" % [id, move.id]
			assert_true(move.hold < move.hit and move.hit < 1.0, tag + " is drawn back before it lands")
			assert_true(move.active <= 0.25, tag + " can be rolled through (0.27 s of safety)")
			assert_true(move.recovery >= 0.4, tag + " leaves an opening")
			assert_true(move.damage < 45.0, tag + " never takes half a life at once")
			assert_true(move.windup >= (0.45 if move.weight > 0.0 else 0.35), tag + " can be seen coming")
			assert_true(move.next == "" or move.next_index >= 0, tag + " leads to a move that exists")
	assert_eq(bosses, 4, "four bosses")


func test_every_kind_stands_up_dressed() -> void:
	for id: String in EnemyTable.kinds():
		var look: Dictionary = EnemyTable.kind(id)["look"]
		if not ResourceLoader.exists(CastLook.MODELS + str(look["model"])):
			assert_true(true, "assets are not on this machine")
			continue
		var model: Node3D = CastLook.build(look, id, EnemyTable.gear())
		assert_not_null(model, "%s has a body" % id)
		_nodes.append(model)
		var parts: Array[GeometryInstance3D] = []
		CastLook.parts_of(model, parts)
		assert_true(parts.size() > 0 and parts.size() <= 14, "%s is a handful of draws (%d)" % [id, parts.size()])
		for slot: String in ["right", "left"]:
			if look.has(slot):
				assert_not_null(model.find_child("Held_" + slot, true, false), "%s holds its %s" % [id, look[slot]])
		var anim: CastAnim = CastAnim.of(model, str(look["model"]))
		assert_not_null(anim, "%s can move" % id)
		var clips: Dictionary = EnemyTable.kind(id)["clips"]
		for role: String in ["idle", "walk", "run", "death"]:
			assert_ne(anim.resolve(str(clips.get(role, ""))), &"", "%s has a clip for %s" % [id, role])
		for move: EnemyMove in EnemyTable.moves(id):
			assert_ne(anim.resolve(move.clip), &"", "%s/%s has a clip" % [id, move.id])


func test_a_clip_missing_from_the_library_falls_back_to_the_models_own() -> void:
	var clips: Dictionary = EnemyTable.data()["clips"]
	for name: String in clips:
		var native: String = str((clips[name] as Dictionary).get("native", ""))
		if native != "" and (clips[name] as Dictionary).has("hit"):
			assert_true(EnemyTable.clip(native).has("hit"), "%s stands in for %s and says where it lands" % [native, name])


# --- the brain

func test_it_notices_chases_circles_and_strikes() -> void:
	var brain: EnemyBrain = _brain("ruined_soldier")
	_run(brain, 1.0)
	assert_true(brain.state == EnemyBrain.State.IDLE, "nobody there: at ease")
	brain.sees = true
	brain.target_up = true
	brain.distance = 10.0
	assert_true(brain.step(DT) & EnemyBrain.EV_NOTICE != 0, "sees the player")
	_run(brain, EnemyBrain.NOTICE_SEC + 0.1)
	assert_eq(brain.state, EnemyBrain.State.CHASE, "comes after them")
	assert_eq(brain.go, EnemyBrain.Go.TO_TARGET, "straight at them")
	brain.distance = 2.2
	var events: int = _run(brain, 6.0)
	assert_true(events & EnemyBrain.EV_WINDUP != 0, "winds up in reach")
	assert_true(events & EnemyBrain.EV_STRIKE != 0, "and strikes")
	assert_true(events & EnemyBrain.EV_RECOVER != 0, "and has to recover")


func test_it_waits_its_turn() -> void:
	var brain: EnemyBrain = _brain("ruined_soldier")
	brain.sees = true
	brain.target_up = true
	brain.distance = 2.2
	brain.may_attack = false
	assert_eq(_run(brain, 8.0) & EnemyBrain.EV_WINDUP, 0, "no blow while two others are at it")


func test_a_blow_opens_exactly_after_its_windup() -> void:
	for id: String in EnemyTable.kinds():
		for move: EnemyMove in EnemyTable.moves(id):
			var brain: EnemyBrain = _brain(id)
			brain.distance = 50.0
			brain.force_move(move.id)
			var t: float = 0.0
			while brain.step(DT) & EnemyBrain.EV_STRIKE == 0 and t < 4.0:
				t += DT
			assert_true(absf(t + DT - move.windup) < 0.04, "%s/%s lands at %.2f s, said %.2f" % [id, move.id, t + DT, move.windup])
			assert_false(brain.may_turn(), "%s/%s goes where it was aimed" % [id, move.id])
			t = 0.0
			while brain.part == EnemyBrain.Part.ACTIVE and t < 1.0:
				brain.step(DT)
				t += DT
			assert_true(absf(t - move.active) < 0.04, "%s/%s stays open %.2f s" % [id, move.id, t])


func test_it_aims_until_the_last_moment_only() -> void:
	var brain: EnemyBrain = _brain("boss_keel")
	brain.force_move("fell")
	_run(brain, 0.5)
	assert_true(brain.may_turn(), "still following")
	_run(brain, 0.62)
	assert_eq(brain.part, EnemyBrain.Part.WINDUP, "not down yet")
	assert_false(brain.may_turn(), "but no longer following")


func test_it_gives_up_and_goes_home() -> void:
	var brain: EnemyBrain = _brain("hunter")
	brain.sees = true
	brain.target_up = true
	brain.distance = 8.0
	_run(brain, 1.0)
	brain.sees = false
	brain.distance = 30.0
	brain.from_home = 20.0
	assert_true(_run(brain, EnemyBrain.LOSE_SEC + 0.5) & EnemyBrain.EV_LOST != 0, "lost them")
	assert_eq(brain.state, EnemyBrain.State.RETURN, "walks back")
	brain.from_home = 0.5
	assert_true(brain.step(DT) & EnemyBrain.EV_HOME != 0, "is home")
	brain.sees = true
	brain.distance = 6.0
	_run(brain, 1.0)
	brain.from_home = 200.0
	assert_true(_run(brain, 0.5) & EnemyBrain.EV_LOST != 0, "never past its leash")


func test_shield_dodge_and_poise() -> void:
	var guard: EnemyBrain = _brain("castle_guard")
	guard.state = EnemyBrain.State.CIRCLE
	var raised: int = 0
	var stepped: int = 0
	for i: int in 200:
		guard.state = EnemyBrain.State.CIRCLE
		guard.see_swing()
		raised += 1 if guard.is_guarding() else 0
	assert_true(raised > 120 and raised < 180, "the shield comes up three times in four (%d of 200)" % raised)
	var hunter: EnemyBrain = _brain("hunter")
	for i: int in 200:
		hunter.state = EnemyBrain.State.CIRCLE
		if hunter.see_swing() & EnemyBrain.EV_EVADE != 0:
			stepped += 1
			assert_true(hunter.is_untouchable(), "gone for a moment")
		_run(hunter, 0.5)
	assert_true(stepped > 10 and stepped < 60, "steps back now and then, not every time (%d of 200)" % stepped)
	var soldier: EnemyBrain = _brain("ruined_soldier")
	soldier.state = EnemyBrain.State.CHASE
	assert_eq(soldier.shake(10.0), 0, "a light blow does not stop it")
	assert_true(soldier.shake(20.0) & EnemyBrain.EV_BROKEN != 0, "two do")
	assert_eq(soldier.state, EnemyBrain.State.STAGGER, "and it reels")
	_run(soldier, EnemyBrain.BROKEN_SEC + 0.1)
	assert_ne(soldier.state, EnemyBrain.State.STAGGER, "for a moment")


# --- damage both ways

func test_the_player_can_kill_it() -> void:
	for id: String in EnemyTable.kinds():
		var enemy: Enemy = _enemy(id)
		var fell: Array = []
		enemy.died.connect(func(_from: Node) -> void: fell.append(true))
		var blows: int = 0
		while not enemy.is_dead() and blows < 200:
			enemy.brain.state = EnemyBrain.State.CHASE
			enemy.take_damage(18.0, null)
			blows += 1
		assert_true(enemy.is_dead() and fell.size() == 1, "%s falls once, after %d light blows" % [id, blows])
		assert_true(blows <= 45, "%s is a fight, not a chore (%d)" % [id, blows])
		assert_eq(enemy.collision_layer, 0, "%s is out of the way" % id)
		assert_eq(enemy.take_damage(18.0, null), 0.0, "%s cannot be hit again" % id)


func test_a_raised_shield_eats_the_blow() -> void:
	var guard: Enemy = _enemy("castle_guard")
	guard.brain.state = EnemyBrain.State.CHASE
	var open: float = guard.take_damage(20.0, null)
	guard.brain.state = EnemyBrain.State.GUARD
	var shut: float = guard.take_damage(20.0, null)
	assert_true(shut < open * 0.3, "%.1f through the shield, %.1f without" % [shut, open])


func test_a_blow_hits_in_front_and_in_reach_only() -> void:
	var soldier: Enemy = _enemy("ruined_soldier")
	soldier.brain.force_move("slash")
	assert_true(soldier.strike_at(_dummy(Vector3(0.0, 0.0, -1.6))), "in front")
	assert_false(soldier.strike_at(_dummy(Vector3(0.0, 0.0, 1.6))), "not behind")
	assert_false(soldier.strike_at(_dummy(Vector3(0.0, 0.0, -3.2))), "not out of reach")
	assert_false(soldier.strike_at(_dummy(Vector3(0.0, 4.0, -1.0))), "not a storey up")
	var rolling: Dummy = _dummy(Vector3(0.0, 0.0, -1.6))
	rolling.safe = true
	assert_false(soldier.strike_at(rolling), "not through a dodge")
	var hit: Dummy = _dummy(Vector3(0.0, 0.0, -1.6))
	soldier.strike_at(hit)
	assert_eq(hit.taken, soldier.brain.move.damage, "for what the table says")


func test_bare_hands_reach_every_kind() -> void:
	var melee := Melee.new()
	_nodes.append(melee)
	for id: String in EnemyTable.kinds():
		var enemy: Enemy = _enemy(id)
		# as near as two bodies can stand, and a hand's breadth more
		enemy.position = Vector3(0.0, 0.0, -(0.35 + float(EnemyTable.kind(id)["radius"]) + 0.15))
		melee._hit_this_swing.clear()
		assert_eq(melee.apply_hits([enemy], Vector3.ZERO, Vector3.FORWARD), 1, "%s can be hit without a weapon" % id)


func test_an_arrow_falls_on_what_it_was_aimed_at() -> void:
	var from := Vector3(0.0, 1.5, 0.0)
	var at := Vector3(3.0, 1.0, -15.0)
	var v: Vector3 = EnemyProjectile.velocity_for(from, at, 19.0, 3.0)
	var p: Vector3 = from
	for i: int in 240:
		v.y -= 3.0 * DT
		p += v * DT
		if p.z <= at.z:
			break
	assert_true(p.distance_to(at) < 0.4, "%.2f m off" % p.distance_to(at))


# --- bosses

func test_a_boss_turns_once_at_half() -> void:
	for id: String in EnemyTable.kinds():
		if not EnemyTable.kind(id).has("boss"):
			continue
		var boss: Enemy = _enemy(id)
		var turns: Array = []
		boss.phase_changed.connect(func(_b: Enemy) -> void: turns.append(true))
		boss.take_damage(boss.max_health * 0.4, null)
		assert_eq(turns.size(), 0, "%s: not yet" % id)
		boss.take_damage(boss.max_health * 0.15, null)
		assert_eq(turns.size(), 1, "%s: at half" % id)
		assert_eq(boss.brain.state, EnemyBrain.State.ROAR, "%s: draws itself up" % id)
		_run(boss.brain, 3.0)
		boss.take_damage(boss.max_health * 0.1, null)
		assert_eq(turns.size(), 1, "%s: only once" % id)
		var known: Array = []
		for phase: int in [1, 2]:
			var set_now: Dictionary = {}
			boss.brain.phase = phase
			for metres: float in [2.0, 4.0, 6.0, 9.0]:
				boss.brain.distance = metres
				for i: int in 60:
					var index: int = boss.brain.pick()
					if index >= 0:
						set_now[EnemyTable.moves(id)[index].id] = true
			known.append(set_now)
		assert_true(known[1].size() > known[0].size(), "%s knows more in the second half" % id)
		assert_true(known[0].size() >= 3, "%s has choices in the first" % id)
		boss.make_whole()
		assert_eq(boss.brain.phase, 1, "%s starts over when the player falls" % id)
		assert_eq(boss.health_fraction(), 1.0, "%s whole again" % id)


func test_a_beaten_boss_is_saved_and_stays_down() -> void:
	var flags: Node = (load("res://scripts/autoloads/flags.gd") as GDScript).new()
	_nodes.append(flags)
	var director := CastDirector.new()
	_nodes.append(director)
	director._flags = flags
	var data: Dictionary = {"enemies": [{"id": "b", "kind": "boss_keel", "x": 0, "z": 0, "arena": 10}, {"id": "s", "kind": "ruined_soldier", "x": 0, "z": 0}]}
	director._posts = CastDirector.read_posts(data, {})
	var boss_post: CastDirector.Post = director._posts[0]
	var small_post: CastDirector.Post = director._posts[1]
	assert_eq(boss_post.boss, &"boss_keel_down", "the flag has a name")
	assert_false(director._is_gone(boss_post), "alive in a new game")
	director._on_enemy_died(null, boss_post, _enemy("boss_keel"))
	director._on_enemy_died(null, small_post, _enemy("ruined_soldier"))
	assert_true(flags.has(&"boss_keel_down"), "written down")
	assert_true(small_post.down, "the small one lies there too")
	director._everyone_back()
	assert_false(small_post.down, "until the player rests")
	assert_true(boss_post.down and director._is_gone(boss_post), "the boss does not get up")


func test_a_boss_left_behind_takes_its_bar_along() -> void:
	var director := CastDirector.new()
	_nodes.append(director)
	director._posts = CastDirector.read_posts({"enemies": [{"id": "b", "kind": "boss_keel", "x": 0, "z": 0, "arena": 10}]}, {})
	var boss: Enemy = _enemy("boss_keel")
	var over: Array = []
	boss.disengaged.connect(func(_b: Enemy) -> void: over.append(true))
	boss._engage(true)
	director._posts[0].node = boss
	director._look_round(Vector3(900.0, 0.0, 0.0))
	assert_eq(over.size(), 1, "the fight is called off when a gate carries the player away")
	assert_true(director._posts[0].node == null, "and the body let go")


func test_a_rest_is_told_from_the_passing_of_time() -> void:
	assert_true(CastDirector.is_rest(8.0, 12.0), "slept till noon")
	assert_true(CastDirector.is_rest(22.0, 6.0), "slept over midnight")
	assert_false(CastDirector.is_rest(8.0, 8.002), "a frame")
	assert_false(CastDirector.is_rest(23.999, 0.001), "a frame at midnight")
	assert_false(CastDirector.is_rest(8.0, 7.9), "a clock set back a little")


# --- people

func test_the_thirteen_have_something_to_say() -> void:
	var people: Dictionary = EnemyTable.read(CastDirector.PEOPLE)["people"]
	for who: String in ["maren", "aldous", "bell_ringer", "pell", "oduya", "bram", "bog_fisher", "deer_speaker", "salt_merchant", "vesna", "prophet", "tam", "pilgrim"]:
		assert_true(people.has(who), "%s exists" % who)
		var lines: Array = (people.get(who, {}) as Dictionary).get("lines", [])
		assert_true(lines.size() >= 3, "%s has a few lines" % who)
		for line: String in lines:
			assert_true(line.length() > 0 and line.length() < 190, "%s keeps it short" % who)
	assert_true(people.size() >= 23, "and ten more besides")
	var talk := NpcTalk.new()
	_nodes.append(talk)
	talk.speaker = "Pell"
	talk.lines = ["one", "two"]
	var heard: Array = []
	talk.reading_requested.connect(func(title: String, body: String) -> void: heard.append(title + ":" + body))
	for i: int in 3:
		talk._on_interact(null)
	assert_eq(heard, ["Pell:one", "Pell:two", "Pell:one"], "the next thing each time")


func test_every_person_stands_up_dressed() -> void:
	var people: Dictionary = EnemyTable.read(CastDirector.PEOPLE)["people"]
	for who: String in people:
		var look: Dictionary = people[who]["look"]
		if not ResourceLoader.exists(CastLook.MODELS + str(look["model"])):
			assert_true(true, "assets are not on this machine")
			continue
		var model: Node3D = CastLook.build(look, "npc_" + who, EnemyTable.gear())
		_nodes.append(model)
		var anim: CastAnim = CastAnim.of(model, str(look["model"]))
		assert_not_null(anim, "%s can move" % who)
		for clip: String in people[who]["idle"]:
			assert_true(anim.resolve(clip) != &"" or not ResourceLoader.exists(CastAnim.LIBRARY % "a"), "%s knows '%s'" % [who, clip])


# --- where they stand

func test_the_spawns_stand_on_dry_open_ground() -> void:
	var data: Dictionary = EnemyTable.read(SPAWNS)
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var keep_out: KeepOutMask = SiteRegistry.keep_out("vale", 0.3)
	var holes: Array[Rect2] = hf.holes()
	var start: Vector3 = hf.spawn_point()
	var ids: Dictionary = {}
	var bosses: int = 0
	for row: Dictionary in data["enemies"]:
		var at := Vector2(float(row["x"]), float(row["z"]))
		var tag: String = "%s (%.0f, %.0f)" % [row["id"], at.x, at.y]
		assert_false(ids.has(row["id"]), tag + " has its own name")
		ids[row["id"]] = true
		assert_true(EnemyTable.has_kind(str(row["kind"])), tag + " is of a known kind")
		var boss: bool = EnemyTable.kind(str(row["kind"])).has("boss")
		bosses += 1 if boss else 0
		assert_true(not boss or float(row.get("arena", 0.0)) >= 10.0 or row.has("room"), tag + " has a ring to wake in")
		assert_true(at.distance_to(Vector2(start.x, start.z)) >= 40.0, tag + " leaves the player's first steps alone")
		for village: Array in VILLAGES:
			assert_true(at.distance_to(Vector2(village[0], village[1])) > 48.0, tag + " is not in a village")
		if row.has("y"):
			continue
		assert_false(hf.is_underwater(at.x, at.y) or hf.in_river(at.x, at.y), tag + " is dry")
		assert_true(hf.slope_at(at.x, at.y) <= 30.0, tag + " is level enough")
		assert_false(keep_out.blocks(at.x, at.y) or Heightfield.point_in_holes(holes, at.x, at.y), tag + " is not in a wall")
	assert_true(ids.size() >= 60 + bosses, "at least sixty (%d)" % ids.size())
	assert_true(bosses >= 3, "three bosses")
	var people: Dictionary = EnemyTable.read(CastDirector.PEOPLE)["people"]
	var stood: Dictionary = {}
	for row: Dictionary in data["people"]:
		stood[row["who"]] = true
		if not row.has("y"):
			assert_false(hf.is_underwater(float(row["x"]), float(row["z"])), "%s is dry" % row["who"])
	for who: String in people:
		assert_true(stood.has(who), "%s has a place" % who)
	for one: Dictionary in data["people"]:
		for foe: Dictionary in data["enemies"]:
			var apart: float = Vector2(float(one["x"]), float(one["z"])).distance_to(Vector2(float(foe["x"]), float(foe["z"])))
			assert_true(apart > float(EnemyTable.kind(str(foe["kind"]))["sight"]), "%s can be spoken to in peace (%s at %.0f m)" % [one["who"], foe["id"], apart])
