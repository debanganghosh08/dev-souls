class_name EnemyMove
extends RefCounted
## One attack of one kind, read from a `moves` entry of data/enemies.json. A blow is a wind-up the player can
## read, a short active window that hits once, and a recovery that is the player's turn.

var id: String = ""
var clip: String = ""
## Fractions of the clip where the arm is drawn back and where it lands.
var hold: float = 0.22
var hit: float = 0.4
var windup: float = 0.6
var active: float = 0.15
var recovery: float = 0.8
var damage: float = 10.0
var reach: float = 2.0
var arc: float = 90.0
## Distances to the target at which this move is worth starting.
var near: float = 0.0
var far: float = 2.0
var weight: float = 1.0
var cooldown: float = 0.0
## Metres a second carried forward in the last moment of the wind-up and through the active window.
var lunge: float = 0.0
## Unflinching: a light blow does not interrupt it.
var heavy: bool = false
var slam: bool = false
## Boss phase from which the move is known (1 or 2).
var phase: int = 1
## Follow-up move id, and its index in the kind's list (-1 for none).
var next: String = ""
var next_index: int = -1
## {speed, drop, model, spread} when the blow is a thing let fly.
var shot: Dictionary = {}


static func from_dict(raw: Dictionary, clip_spec: Dictionary) -> EnemyMove:
	var out := EnemyMove.new()
	out.id = str(raw.get("id", ""))
	out.clip = str(raw.get("clip", ""))
	out.hold = float(raw.get("hold", clip_spec.get("hold", 0.22)))
	out.hit = float(raw.get("hit", clip_spec.get("hit", 0.4)))
	out.windup = float(raw.get("windup", 0.6))
	out.active = float(raw.get("active", 0.15))
	out.recovery = float(raw.get("recovery", 0.8))
	out.damage = float(raw.get("damage", 10.0))
	out.reach = float(raw.get("reach", 2.0))
	out.arc = float(raw.get("arc", 90.0))
	out.near = float(raw.get("min", 0.0))
	out.far = float(raw.get("max", 2.0))
	out.weight = float(raw.get("weight", 1.0))
	out.cooldown = float(raw.get("cooldown", 0.0))
	out.lunge = float(raw.get("lunge", 0.0))
	out.heavy = bool(raw.get("heavy", false))
	out.slam = bool(raw.get("slam", false))
	out.phase = int(raw.get("phase", 1))
	out.next = str(raw.get("next", ""))
	out.shot = raw.get("shot", {})
	return out
