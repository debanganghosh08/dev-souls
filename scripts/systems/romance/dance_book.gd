extends RefCounted
## W33. The dances of the Vale as pure curves: ask `pose(dance, beat)` and get where hips, trunk, head and hands are,
## in the dancer's own frame (x to her right, y up, z ahead). dance_pose.gd lays them on a skeleton, dance_feet.gd steps
## under them. All of it is upright: LOW, BOW and REACH are kept by tests/test_w33_drawn.gd, on every beat of every dance.
## candle: slow, arms like a flame, and a long look back over the shoulder. reel: quick steps, a whole turn, a clap.
## tide: side to side, a shimmy of the shoulders, and a hand that beckons. two: a turn round the fire, arm in arm.

const NAMES: Array[String] = ["candle", "reel", "tide"]
## Seconds to a beat, beats to a round of it, how far the hips swing (m), tip and turn (radians), how high a step lifts.
const SPECS: Dictionary = {
	"candle": {"beat": 0.82, "beats": 16.0, "swing": 0.055, "tip": 0.13, "twist": 0.10, "low": 0.022, "bob": 0.008, "lift": 0.035, "pace": 0.28},
	"reel": {"beat": 0.46, "beats": 16.0, "swing": 0.028, "tip": 0.06, "twist": 0.12, "low": 0.024, "bob": 0.016, "lift": 0.075, "pace": 0.42},
	"tide": {"beat": 0.60, "beats": 16.0, "swing": 0.062, "tip": 0.15, "twist": 0.14, "low": 0.026, "bob": 0.010, "lift": 0.045, "pace": 0.34},
	"two": {"beat": 0.72, "beats": 8.0, "swing": 0.030, "tip": 0.05, "twist": 0.05, "low": 0.016, "bob": 0.008, "lift": 0.035, "pace": 0.0},
}
## The most the trunk sinks (m) and leans (radians), and how much of an arm is ever used.
const LOW := 0.05
const BOW := 0.22
const REACH := 0.93
## Beat and what the hands do from there to the next row, each from its own shoulder in lengths of the arm: out, up, ahead.
const ARMS: Dictionary = {
	"candle": [
		[0.0, Vector3(0.22, 0.86, 0.16), Vector3(0.62, -0.10, 0.52)], [2.0, Vector3(0.40, 0.76, 0.22), Vector3(0.40, 0.30, 0.58)],
		[4.0, Vector3(0.62, -0.10, 0.52), Vector3(0.22, 0.86, 0.16)], [6.0, Vector3(0.74, 0.20, 0.34), Vector3(0.46, 0.70, 0.20)],
		[8.0, Vector3(0.30, 0.82, 0.14), Vector3(0.30, 0.82, 0.14)], [10.5, Vector3(0.52, 0.66, 0.10), Vector3(0.80, 0.02, 0.26)],
		[13.0, Vector3(0.12, 0.02, 0.84), Vector3(0.70, -0.30, 0.30)], [14.5, Vector3(0.14, 0.16, 0.66), Vector3(0.70, -0.26, 0.32)]],
	"reel": [
		[0.0, Vector3(0.84, 0.16, 0.20), Vector3(0.84, 0.16, 0.20)], [2.0, Vector3(0.60, 0.56, 0.22), Vector3(0.74, -0.34, 0.24)],
		[3.5, Vector3(0.74, -0.34, 0.24), Vector3(0.60, 0.56, 0.22)], [5.0, Vector3(0.26, 0.84, 0.12), Vector3(0.26, 0.84, 0.12)],
		[7.0, Vector3(0.30, 0.80, 0.16), Vector3(0.30, 0.80, 0.16)], [9.0, Vector3(0.84, 0.10, 0.26), Vector3(0.84, 0.10, 0.26)],
		[10.0, Vector3(-0.20, 0.10, 0.66), Vector3(-0.20, 0.10, 0.66)], [11.0, Vector3(0.50, 0.16, 0.60), Vector3(0.50, 0.16, 0.60)],
		[12.0, Vector3(-0.20, 0.10, 0.66), Vector3(-0.20, 0.10, 0.66)], [14.0, Vector3(0.80, -0.20, 0.30), Vector3(0.56, 0.62, 0.20)]],
	"tide": [
		[0.0, Vector3(0.52, 0.34, 0.60), Vector3(0.66, -0.36, 0.34)], [2.0, Vector3(0.66, -0.36, 0.34), Vector3(0.52, 0.34, 0.60)],
		[4.0, Vector3(0.52, 0.34, 0.60), Vector3(0.66, -0.36, 0.34)], [6.0, Vector3(0.76, -0.16, 0.36), Vector3(0.76, -0.16, 0.36)],
		[10.0, Vector3(0.74, -0.10, 0.42), Vector3(0.74, -0.10, 0.42)], [12.0, Vector3(0.10, 0.04, 0.82), Vector3(0.70, -0.32, 0.30)],
		[14.5, Vector3(0.10, 0.10, 0.80), Vector3(0.70, -0.30, 0.32)]],
}
## Beat and how far she has turned from facing him, in degrees, to her left; a whole turn ends where it began.
const TURNS: Dictionary = {
	"candle": [[0.0, 0.0], [3.0, 18.0], [5.5, -12.0], [9.0, 128.0], [11.0, 128.0], [13.5, 0.0], [16.0, 0.0]],
	"reel": [[0.0, 0.0], [1.5, 16.0], [3.0, 0.0], [12.0, 360.0], [16.0, 360.0]],
	"tide": [[0.0, 0.0], [2.0, 26.0], [4.0, -26.0], [6.0, 0.0], [12.0, 0.0], [14.0, 12.0], [16.0, 0.0]],
}
const SHIMMY := Vector2(6.6, 10.4)
## When a hand beckons, by dance: from, to.
const BECKONS: Dictionary = {"candle": Vector2(12.6, 15.0), "tide": Vector2(11.8, 15.0)}


static func length(dance: String) -> float:
	return float(SPECS[dance]["beat"]) * float(SPECS[dance]["beats"])


## 1 between `from` and `to`, soft at both ends.
static func window(at: float, from: float, to: float, soft: float = 0.8) -> float:
	return smoothstep(from, from + soft, at) * (1.0 - smoothstep(to - soft, to, at))


## {hips (m), tip, twist, lean, chest_twist, chest_tip, right, left (arm lengths), beckon}: every value goes round smoothly.
static func pose(dance: String, beat: float) -> Dictionary:
	var spec: Dictionary = SPECS[dance]
	var b: float = fposmod(beat, float(spec["beats"]))
	# the foot in the air is the left on even beats: the weight is over the other one in the middle of its step
	var side: float = cos(PI * (b - 0.4))
	var late: float = cos(PI * (b - 0.62))
	var out: Dictionary = {
		"hips": Vector3(float(spec["swing"]) * side, -float(spec["low"]) - float(spec["bob"]) * cos(TAU * b), 0.012 * sin(PI * b)),
		"tip": float(spec["tip"]) * side, "twist": float(spec["twist"]) * late,
		"chest_tip": -float(spec["tip"]) * 0.62 * late, "chest_twist": -float(spec["twist"]) * 1.25 * side,
		"lean": 0.02 + 0.02 * cos(PI * b * 0.5), "beckon": 0.0, "shimmy": 0.0,
		"right": Vector3(0.6, -0.4, 0.3), "left": Vector3(0.6, -0.4, 0.3)}
	if not ARMS.has(dance):
		return out
	var rows: Array = ARMS[dance]
	var hands: Array[Vector3] = _between(rows, b, float(spec["beats"]))
	# nothing hangs still: the hands follow the hips a little behind them
	hands[0] += Vector3(0.03 * late, 0.03 * sin(PI * b), 0.0)
	hands[1] += Vector3(-0.03 * late, -0.03 * sin(PI * b), 0.0)
	if dance == "candle": # a slow bow of the back away from the raised arm, and back again
		out["chest_tip"] += 0.07 * sin(TAU * b / 8.0)
		out["lean"] -= 0.05 * window(b, 7.0, 12.0, 1.5)
	if dance == "tide":
		out["shimmy"] = 0.10 * window(b, SHIMMY.x, SHIMMY.y) * sin(TAU * 2.0 * b)
		out["chest_twist"] += float(out["shimmy"])
	if BECKONS.has(dance):
		var span: Vector2 = BECKONS[dance]
		var call: float = window(b, span.x, span.y, 0.7) * (0.5 - 0.5 * cos(TAU * b))
		out["beckon"] = call
		hands[0] += Vector3(0.0, 0.10, -0.20) * call
	out["right"] = hands[0].limit_length(REACH)
	out["left"] = hands[1].limit_length(REACH)
	return out


static func _between(rows: Array, b: float, beats: float) -> Array[Vector3]:
	var i: int = rows.size() - 1
	while i > 0 and float(rows[i][0]) > b:
		i -= 1
	var next: Array = rows[(i + 1) % rows.size()]
	var until: float = float(next[0]) if i + 1 < rows.size() else beats
	var t: float = smoothstep(0.0, 1.0, (b - float(rows[i][0])) / (until - float(rows[i][0])))
	return [(rows[i][1] as Vector3).lerp(next[1], t), (rows[i][2] as Vector3).lerp(next[2], t)]


## How far she has turned from facing him at `beat`, radians to her left, counting whole turns of the rounds before.
static func turn(dance: String, beat: float) -> float:
	if not TURNS.has(dance):
		return 0.0
	var beats: float = float(SPECS[dance]["beats"])
	var rows: Array = TURNS[dance]
	var b: float = fposmod(beat, beats)
	var i: int = 0
	while i < rows.size() - 2 and float(rows[i + 1][0]) <= b:
		i += 1
	var t: float = smoothstep(0.0, 1.0, (b - float(rows[i][0])) / (float(rows[i + 1][0]) - float(rows[i][0])))
	return deg_to_rad(floorf(beat / beats) * float(rows[-1][1]) + lerpf(float(rows[i][1]), float(rows[i + 1][1]), t))


## The look she keeps on him while the body turns away: how far the head goes round, radians, for somebody `away` to her left.
static func look(away: float) -> float:
	var off: float = wrapf(away, -PI, PI)
	return clampf(off, -1.15, 1.15) * (1.0 - smoothstep(2.3, 3.0, absf(off)))
