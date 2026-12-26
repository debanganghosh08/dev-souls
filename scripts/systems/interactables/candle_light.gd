extends Interactable
## A tray of candles to light or put out. They burn until somebody pinches them out, which the journey remembers
## (`out/<id>`). The wax and the flames are the kit's own (kit_home_bed.gd).

const Rooms := preload("res://scripts/systems/structures/kit_home_rooms.gd")

@export var energy: float = 1.5

var _flames: MeshInstance3D
var _light: FireLight

static var _meshes: Array[ArrayMesh] = []


func _ready() -> void:
	toggles_flag = true
	if sets_flag == &"" and id != &"":
		sets_flag = StringName("out/" + String(id))
	super()
	var wax := MeshInstance3D.new()
	wax.name = "Wax"
	_flames = MeshInstance3D.new()
	_flames.name = "Flames"
	_dress(wax, _flames)
	for part: MeshInstance3D in [wax, _flames]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 24.0
		add_child(part)
	_light = FireLight.attach(self, {"at": [0.0, 0.42, 0.0], "energy": energy, "range": 5.2, "flame": 0.0, "flicker": 0.16, "day": 0.7, "cull": 24.0, "color": [1.0, 0.62, 0.32]})
	_show()


# One tray, cut once into what burns and what does not.
static func _dress(wax: MeshInstance3D, flames: MeshInstance3D) -> void:
	if _meshes.is_empty():
		var whole: ArrayMesh = Rooms.make("room", {"items": [{"k": "candles"}]}, "tray")["drawn"]
		var fire: Material = Rooms.Pen.material("candle")
		var parts: Array[ArrayMesh] = [ArrayMesh.new(), ArrayMesh.new()]
		for s: int in whole.get_surface_count():
			var to: ArrayMesh = parts[1] if whole.surface_get_material(s) == fire else parts[0]
			to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole.surface_get_arrays(s))
			to.surface_set_material(to.get_surface_count() - 1, whole.surface_get_material(s))
		_meshes = parts
	wax.mesh = _meshes[0]
	flames.mesh = _meshes[1]


func is_lit() -> bool:
	return not _has_flag(sets_flag)


func prompt_text() -> String:
	return "Put out the candles" if is_lit() else "Light the candles"


func interact(who: Node) -> bool:
	var done: bool = super(who)
	_show()
	return done


func _show() -> void:
	if _flames != null:
		_flames.visible = is_lit()
		_light.visible = is_lit()
