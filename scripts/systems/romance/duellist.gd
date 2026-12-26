extends Enemy
## W29. Somebody who fights the player for a bout and not in earnest: the body and the brain of an Enemy, in her own
## figure, with a kind of her own out of her story's data. Nobody can fall: her pool stops at the last point, which is
## where she yields, her blows leave the player at least one, and only the player's own blade counts.
## BoutLife makes her, watches the two of them, and takes her away again.

const HERS := "npc_"

## A pool that is never empty: at its end she lowers her sword.
class Yielding:
	extends Health

	func damage(amount: float) -> float:
		return super(minf(amount, maxf(current - 1.0, 0.0)))

var _down: bool = false


func _init() -> void:
	super()
	health = Yielding.new()


## Her kind, from the story's `foe` and her own look; a sword in her right hand.
func ready_for(id: String, foe: Dictionary, look: Dictionary) -> void:
	kind_id = HERS + id
	kind = foe.duplicate(true)
	var worn: Dictionary = look.duplicate(true)
	worn["right"] = str(foe.get("right", "sword"))
	kind["look"] = worn
	patrol = 0.0
	set_meta(&"bout", true)
	forget_loot()
	fit(EnemyTable.parse_moves(foe.get("moves", [])))


func has_yielded() -> bool:
	return health.current <= 1.0


## It is over: she stands where she is and lowers the point.
func stand_down() -> void:
	_down = true
	velocity = Vector3.ZERO
	brain.reset()
	_engage(false)
	_attackers.erase(get_instance_id())
	remove_from_group(GROUP)
	if anim != null:
		anim.play("Stand")


func is_down() -> bool:
	return _down


func _physics_process(delta: float) -> void:
	if _down:
		if anim != null:
			anim.advance(delta)
		return
	super(delta)


## Never the last of the player: a bout ends in a word.
func strike_at(target: Node3D) -> bool:
	var move: EnemyMove = brain.move
	if move == null or target == null:
		return false
	var full: float = move.damage
	move.damage = blow(full, target)
	var landed: bool = move.damage > 0.0 and super(target)
	move.damage = full
	return landed


static func blow(full: float, target: Node3D) -> float:
	if not target.has_method(&"health_fraction"):
		return full
	return clampf(full, 0.0, maxf(float(target.call(&"health_fraction")) * float(target.get(&"max_health")) - 1.0, 0.0))


func take_damage(amount: float, from: Node) -> float:
	if _down or has_yielded() or from == null or not from.is_in_group(&"player"):
		return 0.0
	return super(amount, from)
