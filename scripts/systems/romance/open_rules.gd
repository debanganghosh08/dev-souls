extends RefCounted
## W27-A. When a hand, a hug or a short kiss may happen in the open, as plain rules over plain facts, so that a test
## can ask them without a world. HeartOpen gathers the facts; nothing here looks at a node but a figure's look.
## Facts: level, playing, child / foe (metres from the nearer of the two to the nearest child / living enemy),
## riding, aboard, swimming, health (the player's, 0..1), hers (her own), asleep, indoors, swimwear, allowed (her tale
## lets her: TaleBook), and for an offer of hers also public, since (seconds), asked (already today), hurt_by (she
## has something to say first), rain.

const Modern := preload("res://scripts/systems/modern_wear.gd")
const BELOVED := 4
## Nobody of group "children" within this of either of the two.
const CHILD_FAR := 14.0
const FOE_FAR := 30.0
## Seconds of play between two women walking up of their own accord.
const OFFER_GAP := 360.0
const HURT := 0.35
const WET := 0.5
## Grown people within this many metres make a crowd for a shy woman.
const CROWD_NEAR := 9.0
const CROWD := 3


## "" when a moment between the two may be, else the reason it may not.
static func why_not(f: Dictionary) -> String:
	if int(f.get("level", 0)) < BELOVED:
		return "level"
	if not bool(f.get("playing", false)):
		return "busy"
	if float(f.get("child", INF)) < CHILD_FAR:
		return "child"
	if float(f.get("foe", INF)) < FOE_FAR:
		return "foe"
	if bool(f.get("riding", false)) or bool(f.get("aboard", false)) or bool(f.get("swimming", false)):
		return "riding"
	if float(f.get("health", 1.0)) < HURT or float(f.get("hers", 1.0)) < HURT:
		return "hurt"
	if bool(f.get("asleep", false)):
		return "asleep"
	if bool(f.get("swimwear", false)):
		return "swimwear"
	if not bool(f.get("allowed", true)):
		return "tale"
	return ""


## "" when she may walk up and ask of her own accord.
static func why_no_offer(f: Dictionary) -> String:
	var no: String = why_not(f)
	if no != "":
		return no
	if not bool(f.get("public", false)) or bool(f.get("indoors", false)):
		return "place"
	if float(f.get("since", 0.0)) < OFFER_GAP:
		return "soon"
	if bool(f.get("asked", false)):
		return "asked"
	if bool(f.get("hurt_by", false)):
		return "rival"
	return "rain" if float(f.get("rain", 0.0)) > WET else ""


## The least distance from any of `spots` to either `a` or `b`, on the ground; INF when there are none.
static func nearest(spots: Array[Vector3], a: Vector3, b: Vector3) -> float:
	var least: float = INF
	for at: Vector3 in spots:
		for who: Vector3 in [a, b]:
			least = minf(least, Vector2(at.x - who.x, at.z - who.z).length())
	return least


## What she comes to offer: a shy woman a hand among people and a hug alone, the others a hug or a kiss in turn.
static func offer_of(temper: String, crowd: int, turn: int) -> String:
	if temper == "shy":
		return "hand" if crowd >= CROWD else ("kiss" if turn % 3 == 2 else "hug")
	if temper == "bold":
		return "hug" if turn % 3 == 2 else "kiss"
	return "kiss" if turn % 2 == 0 else "hug"


## What she gives when the player asks for `want`: herself, or a hand instead when she is shy and it is a crowd.
static func granted(want: String, temper: String, crowd: int) -> String:
	return "hand" if temper == "shy" and crowd >= CROWD and want == "kiss" else want


## Swimwear is for the water (W25): nothing of the heart happens in it.
static func in_swimwear(look: Dictionary) -> bool:
	var worn: String = str(look.get("modern", ""))
	return worn.contains("swim") or worn.contains("bikini") or bool(((Modern.book().get("dresses", {}) as Dictionary).get(worn, {}) as Dictionary).get("swim", false))


## Her stops of this hour, begun at the one nearest to where she stands.
static func from_nearest(stops: Array, at: Vector3) -> Array:
	var best: int = 0
	var least: float = INF
	for i: int in stops.size():
		var away: float = Vector2(float(stops[i][0]) - at.x, float(stops[i][1]) - at.z).length()
		if away < least:
			least = away
			best = i
	return stops.slice(best) + stops.slice(0, best)
