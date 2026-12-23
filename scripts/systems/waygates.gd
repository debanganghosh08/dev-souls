class_name Waygates
extends RefCounted
## The waygate network (W-GATES), as data. A gate is a SITE ROW with a `gate` block, in any data/sites file
## of the area:
##   {"id": "gate_cinder", "layout": ".../gates/waygate.json", "at": [x, z], "yaw": deg, "island": "cinder",
##    "gate": {"id": "cinder", "name": "The Cinder", "awake": true},
##    "props": [{"scene": "res://scenes/props/waygate.tscn", "at": [0, 0, 0], "set": {"gate_id": "cinder"}}]}
## That one row is the whole of a new gate: Settlements builds its arch where the row says, the travel hub
## reads the same rows and raises one arch per destination, and a traveller arrives `arrive` metres (site
## local, default a few steps in front of the arch) from the site's origin. The row whose block says
## `"hub": true` is the hub itself (the Between): every woken gate leads there, and it is nobody's
## destination. `awake: true` is a gate that never needs waking; every other gate is dark until touched,
## which sets the flag `gate_awake_<id>` -- saved with every other flag, so there is no second save format.
##
## Pure and static: no nodes, no autoloads. A caller hands in the Flags node it has (or null).

const AREA := "vale"
const AREA_PATH := "res://data/areas/vale.json"
const FLAG_PREFIX := "gate_awake_"
## Site-local: on the apron in front of the arch, a little above it so the capsule settles instead of clipping.
const DEFAULT_ARRIVE := Vector3(0.0, 0.45, 3.4)

static var _rows: Array[Dictionary] = []
static var _loaded: bool = false
static var _hf: Heightfield


## Every gate, the hub included, in site order: {id, name, awake, hub, site}.
static func rows() -> Array[Dictionary]:
	if not _loaded:
		_rows = rows_from(SiteRegistry.load_area(AREA))
		_loaded = true
	return _rows


## The gates among `sites`. A row with no id, or an id already seen, is dropped: two arches to one place
## would be two flags for one gate.
static func rows_from(sites: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for site: Dictionary in sites:
		var raw: Variant = site.get("gate", null)
		if not raw is Dictionary:
			continue
		var gate: Dictionary = raw
		var id: String = str(gate.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		out.append({"id": id, "name": str(gate.get("name", id)), "awake": bool(gate.get("awake", false)),
			"hub": bool(gate.get("hub", false)), "arrive": gate.get("arrive", null), "site": site})
	return out


static func row_of(id: String) -> Dictionary:
	for row: Dictionary in rows():
		if str(row["id"]) == id:
			return row
	return {}


## The hub's row, or {} when the area has none.
static func hub() -> Dictionary:
	for row: Dictionary in rows():
		if bool(row["hub"]):
			return row
	return {}


## Everywhere the hub can send a traveller, in site order: one arch each.
static func destinations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in rows():
		if not bool(row["hub"]):
			out.append(row)
	return out


static func flag_of(id: String) -> StringName:
	return StringName(FLAG_PREFIX + id)


## Awake from the start, or woken since. Read every time: Flags.restore replaces the whole table on a load.
static func is_awake(row: Dictionary, flags: Node) -> bool:
	if row.is_empty():
		return false
	if bool(row.get("awake", false)) or bool(row.get("hub", false)):
		return true
	return flags != null and bool(flags.call(&"has", flag_of(str(row["id"]))))


## Where a traveller to this gate stands, and which way: the basis looks away from the arch (-Z is forward).
static func arrival(row: Dictionary, hf: Heightfield) -> Transform3D:
	if row.is_empty() or hf == null:
		return Transform3D.IDENTITY
	var site: Dictionary = row["site"]
	var at: Transform3D = SiteRegistry.site_transform(site, Settlements.ground_height(site, hf))
	var local: Vector3 = DEFAULT_ARRIVE
	var raw: Variant = row.get("arrive", null)
	if raw is Array and (raw as Array).size() >= 3:
		local = Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Transform3D(at.basis * Basis(Vector3.UP, PI), at * local)


## The yaw a body takes on arrival (its -Z along the arrival's forward).
static func yaw_of(arrival_at: Transform3D) -> float:
	return arrival_at.basis.get_euler().y


## The area's ground, loaded once: arrival heights are terrain heights, and a gate may be asked for one
## while its island is four hundred metres from being built.
static func heightfield() -> Heightfield:
	if _hf == null:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(AREA_PATH))
		_hf = Heightfield.from_dict(data as Dictionary if data is Dictionary else {})
	return _hf


## Tests that swap the data call this.
static func clear_cache() -> void:
	_rows = []
	_loaded = false
	_hf = null
