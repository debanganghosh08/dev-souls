extends "res://tests/test_case.gd"
## The player can hurt people (24 Dec): a click goes to whoever they look at or whoever is on top of them, not where a
## shoved body happens to face; nobody starts with empty hands; and a blow that lands is seen.

const FoeBars := preload("res://scripts/ui/foe_bars.gd")

var _made: Array[Node] = []


func teardown() -> void:
	for node: Node in _made:
		node.free()
	_made.clear()


func _foe(at: Vector3, health: float = 50.0) -> Damageable:
	var foe := Damageable.new()
	foe.max_health = health
	foe.sync_health()
	foe.position = at
	_made.append(foe)
	return foe


func test_a_click_goes_where_the_player_looks() -> void:
	var foe: Damageable = _foe(Vector3(0, 0, -1.6))
	assert_eq(PlayerAim.meant(Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, 2.0, [foe]), foe, "standing still, looking at them")
	assert_eq(PlayerAim.meant(Vector3.ZERO, Vector3.BACK, Vector3.FORWARD, 2.0, [foe]), foe, "backing away while looking at them")


func test_whoever_is_on_top_of_the_player_is_meant() -> void:
	var foe: Damageable = _foe(Vector3(0, 0, 1.4))
	assert_eq(PlayerAim.meant(Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, 1.75, [foe]), foe, "close behind the player's back")
	var far: Damageable = _foe(Vector3(0, 0, 3.2))
	assert_eq(PlayerAim.meant(Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, 1.75, [far]), null, "one well behind is left alone")


func test_the_way_pushed_wins_over_the_view() -> void:
	var ahead: Damageable = _foe(Vector3(0, 0, -1.5))
	var side: Damageable = _foe(Vector3(1.5, 0, 0.3))
	assert_eq(PlayerAim.meant(Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD, 2.0, [ahead, side]), side, "pushed toward the one at the side")


func test_a_blow_lands_uphill() -> void:
	var melee := Melee.new()
	_made.append(melee)
	melee._inject(null, null, null, null)
	var foe: Damageable = _foe(Vector3(0, 0.9, -1.6))
	assert_eq(melee.apply_hits([foe], Vector3.ZERO, Vector3.FORWARD), 1, "0.9 m up a slope is no farther away")
	assert_true(foe.health_fraction() < 1.0, "and it hurts")
	var up: Damageable = _foe(Vector3(0, 2.4, -0.5))
	assert_eq(melee.apply_hits([up], Vector3.ZERO, Vector3.FORWARD), 0, "one on a roof is out of reach")


func test_nobody_starts_with_empty_hands() -> void:
	var bag: Node = (load("res://scripts/autoloads/inventory.gd") as GDScript).new()
	_made.append(bag)
	bag._ready()
	var told: Array[StringName] = []
	bag.item_added.connect(func(id: StringName, _n: int) -> void: told.append(id))
	bag.add(&"torch")
	told.clear()
	assert_true(PlayerLoadout.arm(bag), "a torch is no weapon: a new traveller is armed")
	assert_true(bag.has(&"torch") and told.is_empty(), "quietly, and nothing else is lost")
	assert_eq(PlayerLoadout.best_weapon(bag), PlayerLoadout.FIRST, "and it is the weapon that comes to hand")
	assert_false(PlayerLoadout.arm(bag), "a second start changes nothing")
	assert_eq(int(bag.count(PlayerLoadout.FIRST)), 1, "one sword")
	bag.restore({"hammer": 1})
	assert_false(PlayerLoadout.arm(bag), "whoever has a weapon keeps to it")
	assert_true(WeaponTable.load_from().has(PlayerLoadout.FIRST), "the first sword is a weapon the table knows")


func test_a_blow_shows_over_whoever_took_it() -> void:
	var bars := FoeBars.new()
	_made.append(bars)
	var foe: Damageable = _foe(Vector3.ZERO, 50.0)
	foe.take_damage(10.0, null)
	bars.note(foe, 10.0)
	foe.take_damage(12.0, null)
	bars.note(foe, 12.0)
	assert_eq(bars.shown(), 1, "one bar for one foe")
	assert_true(is_equal_approx(bars.sum_on(foe), 22.0), "blows close together add up")
	bars.tick(FoeBars.SUM_SEC + 0.1)
	bars.note(foe, 5.0)
	assert_true(is_equal_approx(bars.sum_on(foe), 5.0), "a later one starts afresh")
	bars.tick(FoeBars.SHOW_SEC + 0.1)
	assert_eq(bars.shown(), 0, "and the bar goes")
