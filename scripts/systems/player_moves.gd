class_name PlayerMoves
extends RefCounted
## The captured moves of the player's own body: the Universal Animation Library retargeted onto wanderer.glb by
## tools/retarget_ual.py and tools/build_anim.gd. The resource is git-ignored like every asset; without it the
## animator plays the model's own clips, as it always did.

const LIBRARY := "res://assets/anim/ual_wanderer.res"
const PREFIX := "ual/"
## Which exported clip of PlayerAnimator each captured one stands in for.
const SWAP: Dictionary = {
	&"idle_clip": "Stand", &"walk_clip": "Jog", &"run_clip": "Sprint", &"roll_clip": "Roll", &"light_clip": "Sword_A",
	&"heavy_clip": "Sword_Over", &"unarmed_light_clip": "Jab", &"unarmed_heavy_clip": "Cross", &"hit_clip": "Hit_Chest",
	&"death_clip": "Fall_Dead", &"air_clip": "Jump_Air",
}
## The gaits by place in the blend space: [clip, place, metres a second its feet stride at this body's size].
## Place 1 is the walk speed of the controller and 2 its sprint, so a strolling clip shows only when something
## slows the player: a raised shield, shallow water, a swing.
const SLOW: Array = ["Walk_Slow", 0.42, 1.17]
const GAITS: Array = [[0.0, 0.0], [0.42, 1.17], [1.0, 2.9], [2.0, 4.85]]
const READY := "Sword_Idle"
const SWIM := "Swim"
const FLOAT := "Swim_Idle"
const LAND := "Jump_Land"
## Light blows follow one another while the next comes within CHAIN_SEC of the last.
const CHAIN: Array[String] = ["Sword_A", "Sword_B", "Sword_C"]
const CHAIN_SEC := 0.55
## clip -> [seconds cut from its start, second at which the blade meets the target]. Read off the clips.
const BLOWS: Dictionary = {
	"Sword_A": [0.02, 0.245], "Sword_B": [0.02, 0.265], "Sword_C": [0.44, 0.76], "Sword_Over": [0.0, 0.445],
	"Jab": [0.12, 0.30], "Cross": [0.14, 0.38],
}
## Seconds of follow-through past the end of a swing, seen only by a player who stands still.
const TAIL_SEC := 0.4
const TAIL_RATE_MAX := 1.7


## Hangs the library on `player` (once). False when there is none on this machine.
static func attach(player: AnimationPlayer) -> bool:
	if player == null or not ResourceLoader.exists(LIBRARY):
		return false
	if not player.has_animation_library(&"ual"):
		player.add_animation_library(&"ual", load(LIBRARY) as AnimationLibrary)
	return true


static func clip(name: String) -> StringName:
	return StringName(PREFIX + name)


static func short(name: StringName) -> String:
	return String(name).trim_prefix(PREFIX)


## Metres a second the feet stride at `place` of the blend space.
static func stride(place: float) -> float:
	for i: int in range(1, GAITS.size()):
		if place <= float(GAITS[i][0]):
			var from: Array = GAITS[i - 1]
			return lerpf(float(from[1]), float(GAITS[i][1]), (place - float(from[0])) / (float(GAITS[i][0]) - float(from[0])))
	return float(GAITS[GAITS.size() - 1][1])


## Playback rate that keeps the feet on the ground; a standing body breathes in real time.
static func gait_rate(speed_mps: float, place: float, low: float, high: float) -> float:
	var ground: float = stride(place)
	if is_nan(speed_mps) or is_nan(place) or speed_mps <= 0.05 or ground <= 0.01:
		return 1.0
	return clampf(speed_mps / ground, low, high)


## How a blow is laid over a swing: {"cut" (seconds skipped), "rise" (rate up to the blow), "fall" (rate after it),
## "last" (seconds shown in all)}. The blade meets the target the moment the wind-up ends, whatever the weapon weighs.
static func fit(name: String, length: float, windup: float, active: float, recovery: float) -> Dictionary:
	var blow: Array = BLOWS.get(name, [0.0, length * 0.35])
	var cut: float = float(blow[0])
	var hit: float = clampf(float(blow[1]), cut + 0.01, maxf(length, cut + 0.02))
	var rest: float = maxf(length - hit, 0.01)
	var fall: float = clampf(rest / maxf(active + recovery + TAIL_SEC, 0.05), 0.7, TAIL_RATE_MAX)
	return {"cut": cut, "rise": (hit - cut) / maxf(windup, 0.02), "fall": fall, "last": windup + minf(rest / fall, active + recovery + TAIL_SEC)}


## The next light blow of a chain: `last` is the place of the one before (-1 for none), `since` the seconds since it ended.
static func chain(last: int, since: float) -> int:
	return (last + 1) % CHAIN.size() if last >= 0 and since <= CHAIN_SEC else 0
