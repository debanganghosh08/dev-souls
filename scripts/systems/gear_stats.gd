extends RefCounted
## What worn gear and running tonics add up to (I-ITEMS). Pure and static: PlayerGear hands in item
## definitions and gets numbers back, so every effect an item's text promises can be pinned by a test.
##
## Adding keys (max_health, defence, heal_on_hit) sum; every other key is a factor and multiplies.

const ADDED: Array[String] = ["max_health", "defence", "heal_on_hit"]
const FACTORS: Array[String] = ["low_health_damage", "torch", "swim_speed", "swim_drain", "fall_damage", "noise",
		"healing", "swing_speed"]
## Defence is per cent off a blow; nothing worn or drunk takes it past this.
const MAX_DEFENCE := 60.0
const LOW_HEALTH := 0.3
## Half-width of the arc in front of the player a raised shield covers.
const GUARD_HALF_DEG := 70.0


static func neutral() -> Dictionary:
	var out: Dictionary = {}
	for key: String in ADDED:
		out[key] = 0.0
	for key: String in FACTORS:
		out[key] = 1.0
	return out


## `effects`: any number of {key: value}. Unknown keys are ignored, so a typo changes nothing.
static func total(effects: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = neutral()
	for entry: Dictionary in effects:
		for key: Variant in entry:
			var name: String = str(key)
			if ADDED.has(name):
				out[name] = float(out[name]) + float(entry[key])
			elif FACTORS.has(name):
				out[name] = float(out[name]) * float(entry[key])
	return out


## What gets through armour: defence per cent off, capped.
static func through_armour(amount: float, defence: float) -> float:
	return amount * (1.0 - clampf(defence, 0.0, MAX_DEFENCE) / 100.0)


## What gets past a raised shield: all of it from behind, `1 - block` of it from the front. `facing` and
## `to_attacker` need not be unit vectors; both are flattened. An attacker on top of the player is in front.
static func through_shield(amount: float, block: float, facing: Vector3, to_attacker: Vector3) -> float:
	var f := Vector2(facing.x, facing.z)
	var t := Vector2(to_attacker.x, to_attacker.z)
	if f.length_squared() > 0.0001 and t.length_squared() > 0.0001 \
			and f.normalized().dot(t.normalized()) < cos(deg_to_rad(GUARD_HALF_DEG)):
		return amount
	return amount * (1.0 - clampf(block, 0.0, 1.0))
