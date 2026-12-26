class_name CastDirector
extends Node3D
## Who stands where. Reads data/spawns/<area>.json (enemies, bosses, people) and keeps only those near the
## player alive: one body at most is made per frame, no more than MAX_ENEMIES at once, the nearest first.
## The fallen stay down until the player rests or dies; a boss stays down for good (a flag in the save).
## The women of data/women are posts too (W23-B): each stands where her day has her at this hour, nobody is made
## while she sleeps or walks with the player, and of all the people only the MAX_PEOPLE nearest have a body.

const Turn := preload("res://scripts/systems/frame_turn.gd")
const PEOPLE := "res://data/npcs.json"
const MAX_ENEMIES := 25
## Women of data/women built at once (W23-B). The cast that was there before keeps its own count, as it had:
## a village full of new faces must not crowd out the trader the player came to see.
const MAX_PEOPLE := 14
const MAX_OLD_CAST := 16
const People := preload("res://scripts/systems/people/people.gd")
const Women := preload("res://scripts/systems/people/women.gd")
## People are small and many: they come and go nearer than an enemy does.
const PEOPLE_NEAR := 56.0
const PEOPLE_FAR := 72.0
const SPAWN := 80.0
const DESPAWN := 105.0
const SCAN_SEC := 0.25
## A rest at a fire moves the clock by at least this much in one step.
const REST_HOURS := 0.4
const DAY := 24.0

class Post:
	extends RefCounted
	var id: String = ""
	var kind: String = ""
	var at: Vector3 = Vector3.ZERO
	var fixed: bool = false
	var yaw: float = 0.0
	var patrol: float = 5.0
	var arena: float = 0.0
	var room: Rect2 = Rect2()
	var person: bool = false
	var boss: StringName = &""
	var node: Node3D = null
	var down: bool = false
	## One of the women: her place moves with the hour, and `away` is asleep or on the road with the player.
	var woman: bool = false
	var away: bool = false

@export var area: String = "vale"

var _posts: Array[Post] = []
var _people: Dictionary = {}
var _player: Node3D
var _game: Node
var _flags: Node
var _save: Node
var _bar: BossBar
var _scan: float = 0.0
var _hours: float = -1.0
var _queue: Array[Post] = []
var _adds: Array[Enemy] = []
var _life: People


static func spawns_path(area_name: String) -> String:
	return "res://data/spawns/%s.json" % area_name


## The posts of an area file; what names no known kind is dropped with a warning.
static func read_posts(data: Dictionary, people: Dictionary) -> Array[Post]:
	var out: Array[Post] = []
	for entry: Dictionary in data.get("enemies", []):
		var post: Post = _post(entry, str(entry.get("kind", "")))
		var kind: Dictionary = EnemyTable.kind(post.kind)
		if kind.is_empty():
			push_warning("CastDirector: '%s' has no kind '%s'" % [post.id, post.kind])
			continue
		if kind.has("boss"):
			post.boss = boss_flag(kind)
		out.append(post)
	for entry: Dictionary in data.get("people", []):
		var post: Post = _post(entry, str(entry.get("who", "")))
		post.person = true
		if not people.has(post.kind):
			push_warning("CastDirector: nobody called '%s'" % post.kind)
			continue
		out.append(post)
	return out


static func boss_flag(kind: Dictionary) -> StringName:
	return StringName("boss_%s_down" % str((kind.get("boss", {}) as Dictionary).get("id", "")))


static func _post(entry: Dictionary, kind: String) -> Post:
	var post := Post.new()
	post.kind = kind
	post.id = str(entry.get("id", kind))
	post.fixed = entry.has("y")
	post.at = Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))
	post.yaw = float(entry.get("yaw", 0.0))
	post.patrol = float(entry.get("patrol", 5.0))
	post.arena = float(entry.get("arena", 0.0))
	var room: Variant = entry.get("room", null)
	if room is Array and (room as Array).size() == 4:
		post.room = Rect2(float(room[0]), float(room[1]), float(room[2]), float(room[3]))
	return post


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	_flags = get_node_or_null(^"/root/Flags")
	_save = get_node_or_null(^"/root/SaveGame")
	_people = EnemyTable.read(PEOPLE).get("people", {})
	_posts = read_posts(EnemyTable.read(spawns_path(area)), _people)
	if area == "vale":
		for id: String in Women.all():
			var post := Post.new()
			post.id = id
			post.kind = id
			post.person = true
			post.woman = true
			_posts.append(post)
		_people.merge(Women.all())
	_life = People.new()
	_life.name = "People"
	add_child(_life)
	_warm()
	_bar = BossBar.new()
	_bar.name = "BossBar"
	add_child(_bar)
	if _game != null:
		_game.respawned.connect(_on_respawned)
		_game.time_changed.connect(_on_time_changed)
	# sites stream in after the HUD looked for inscriptions, so their villagers spoke to nobody
	var sites: Node = get_parent().get_node_or_null(^"Settlements")
	if sites != null:
		sites.child_entered_tree.connect(_on_site_built, CONNECT_DEFERRED)


# Folding a kind's meshes takes 5 to 40 ms the first time and is kept: better behind the loading screen than
# in the frame in which the first of them comes over the hill.
func _warm() -> void:
	var done: Dictionary = {}
	for post: Post in _posts:
		if post.person or done.has(post.kind):
			continue
		done[post.kind] = true
		var look: Dictionary = EnemyTable.kind(post.kind).get("look", {})
		var body: Node3D = CastLook.build(look, post.kind, EnemyTable.gear())
		if body != null:
			CastAnim.of(body, str(look.get("model", "")))
			body.free()


func _on_site_built(site: Node) -> void:
	if not is_instance_valid(site) or not is_inside_tree():
		return
	for hud: Node in get_tree().get_nodes_in_group(Hud.GROUP):
		hud.call(&"bind_level", site)
	_life.site_built(site)


func posts() -> Array[Post]:
	return _posts


## What a post's person looks like (data/npcs.json).
func look_of(post: Post) -> Dictionary:
	return (_people.get(post.kind, {}) as Dictionary).get("look", {})


func boss_bar() -> BossBar:
	return _bar


func life() -> People:
	return _life


func person(id: String) -> Dictionary:
	return _people.get(id, {})


func alive_count() -> int:
	var count: int = 0
	for post: Post in _posts:
		if not post.person and post.node != null:
			count += 1
	return count


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		return
	# nothing is placed before the level has put the player down
	if _game != null and _game.state != _game.State.PLAYING and _game.state != _game.State.DEAD:
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = SCAN_SEC
		_look_round(_player.global_position)
	elif not _queue.is_empty() and Turn.take():
		_make(_queue.pop_front())


## Everyone who should be about at `centre` made now: for a loading screen, not for play.
func settle(centre: Vector3) -> void:
	_look_round(centre)
	while not _queue.is_empty():
		_make(_queue.pop_front())


func _look_round(centre: Vector3) -> void:
	_queue.clear()
	var enemies: int = 0
	var folk: int = 0
	var old_cast: int = 0
	var hour: float = float(_game.time_of_day) if _game != null else 12.0
	var farthest: Post = null
	for post: Post in _posts:
		if post.node != null and not is_instance_valid(post.node):
			post.node = null
		if post.woman and post.node == null:
			_life.place(post, _people[post.kind], hour)
		var away: float = _away(post, centre)
		if post.node != null:
			var enemy: Enemy = post.node as Enemy
			if enemy != null and enemy.is_dead():
				continue
			if post.person and (away > PEOPLE_FAR or post.away or (post.node as CastNpc).gone):
				post.node.queue_free()
				post.node = null
				continue
			if post.woman and (farthest == null or away > _away(farthest, centre)):
				farthest = post
			if away > DESPAWN and (enemy == null or not enemy.is_engaged() or away > DESPAWN * 1.3):
				# a waygate can carry the player off in the middle of a fight: end it, or the bar stays up
				if enemy != null:
					enemy.make_whole()
				post.node.queue_free()
				post.node = null
				continue
			if post.woman:
				folk += 1
			elif post.person:
				old_cast += 1
			else:
				enemies += 1
		elif away < (PEOPLE_NEAR if post.person else SPAWN) and not post.down and not post.away and not _is_gone(post):
			_queue.append(post)
	if _queue.is_empty():
		return
	_queue.sort_custom(func(a: Post, b: Post) -> bool: return _away(a, centre) < _away(b, centre))
	# the village is full and somebody nearer is waiting: the one furthest off goes in
	if folk >= MAX_PEOPLE and farthest != null:
		for post: Post in _queue:
			if post.woman and _away(post, centre) + 8.0 < _away(farthest, centre):
				farthest.node.queue_free()
				farthest.node = null
				folk -= 1
				break
	var kept: Array[Post] = []
	for post: Post in _queue:
		if post.woman:
			if folk < MAX_PEOPLE:
				folk += 1
				kept.append(post)
		elif post.person:
			if old_cast < MAX_OLD_CAST:
				old_cast += 1
				kept.append(post)
		elif enemies < MAX_ENEMIES:
			enemies += 1
			kept.append(post)
	_queue = kept


func _away(post: Post, centre: Vector3) -> float:
	var at: Vector3 = post.node.position if post.node != null and is_instance_valid(post.node) else post.at
	return Vector2(at.x - centre.x, at.z - centre.z).length()


func _is_gone(post: Post) -> bool:
	return post.boss != &"" and _flags != null and _flags.has(post.boss)


func _make(post: Post) -> void:
	if post.node != null or post.down:
		return
	var at: Vector3 = post.at
	if not post.fixed:
		at.y = _ground(at)
	if post.person:
		var npc := CastNpc.new()
		npc.setup(post.kind, _people[post.kind])
		npc.stand(at, post.yaw, post.fixed)
		add_child(npc)
		post.node = npc
		return
	var enemy: Enemy = _enemy(post.kind, at, post.yaw)
	enemy.patrol = post.patrol
	enemy.arena = post.arena
	enemy.room = post.room
	post.node = enemy
	enemy.died.connect(_on_enemy_died.bind(post, enemy))
	if post.boss != &"":
		enemy.engaged.connect(_bar.show_boss)
		enemy.disengaged.connect(_bar.hide_boss)
		enemy.disengaged.connect(_dismiss_adds)
		enemy.phase_changed.connect(_on_phase)


func _enemy(kind: String, at: Vector3, yaw: float) -> Enemy:
	var enemy := Enemy.new()
	enemy.setup(kind)
	enemy.position = at
	enemy.rotation.y = deg_to_rad(yaw)
	add_child(enemy)
	return enemy


# The terrain's own height, a little above it: the collision under a body eighty metres off may not be there
# yet, and the body itself settles onto it when it is.
func _ground(at: Vector3) -> float:
	var terrain: Node = get_parent().get_node_or_null(^"Terrain") if get_parent() != null else null
	if terrain != null and terrain.has_method(&"height_at"):
		return float(terrain.call(&"height_at", at.x, at.z)) + 0.1
	return at.y


func _on_enemy_died(_from: Node, post: Post, enemy: Enemy) -> void:
	post.down = true
	if post.boss == &"":
		return
	_dismiss_adds(enemy)
	if _flags != null:
		_flags.set_flag(post.boss)
	if _save != null:
		_save.request_autosave()


func _on_phase(boss: Enemy) -> void:
	var call_up: Dictionary = (boss.kind.get("boss", {}) as Dictionary).get("summon", {})
	var count: int = int(call_up.get("count", 0))
	for i: int in count:
		var a: float = boss.rotation.y + PI * 0.5 + TAU * float(i) / float(maxi(count, 1))
		var add: Enemy = _enemy(str(call_up.get("kind", "")), boss.global_position + Vector3(cos(a), 0.15, sin(a)) * Vector3(4.0, 1.0, 4.0), rad_to_deg(boss.rotation.y))
		add.forget_loot()
		add.alarm()
		_adds.append(add)


func _dismiss_adds(_boss: Enemy) -> void:
	for add: Enemy in _adds:
		if is_instance_valid(add) and not add.is_dead():
			add.take_damage(99999.0, null)
	_adds.clear()


func _on_respawned() -> void:
	_everyone_back()


func _on_time_changed(hours: float) -> void:
	var before: float = _hours
	_hours = hours
	if before >= 0.0 and is_rest(before, hours):
		_everyone_back()


## True when the clock leapt forward the way a rest at a fire moves it, past midnight included.
static func is_rest(before: float, now: float) -> bool:
	var leap: float = fposmod(now - before, DAY)
	return leap >= REST_HOURS and leap < DAY - REST_HOURS


## The player rested or fell: every post but the defeated bosses' is manned again.
func _everyone_back() -> void:
	_dismiss_adds(null)
	for post: Post in _posts:
		if post.person:
			continue
		if post.boss == &"":
			post.down = false
		var enemy: Enemy = post.node as Enemy if post.node != null and is_instance_valid(post.node) else null
		if enemy == null or enemy.is_dead():
			if post.boss == &"":
				post.node = null
			continue
		enemy.make_whole()
		enemy.post(enemy.home(), deg_to_rad(post.yaw))
