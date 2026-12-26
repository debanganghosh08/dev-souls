extends Interactable
## A tub filled and warm. Bathing is a dark that comes and goes: nobody is seen in it. It takes the road's dirt off
## clothes and skin and closes small wounds.

signal bathed(who: Node)

const Fade := preload("res://scripts/systems/interactables/quiet_fade.gd")
## What is left of the grime, and what of the mud, afterwards.
const DIRT: Dictionary = {&"grime": 0.15, &"mud_line": 0.0, &"damp": 0.3}

@export var heals: float = 25.0


func _on_interact(who: Node) -> void:
	Fade.over(who, _wash.bind(who), 1.2)


func _wash(who: Node) -> void:
	if who == null:
		return
	if who.has_method(&"heal"):
		who.heal(heals)
	for part: Node in who.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = part as MeshInstance3D
		for s: int in mesh.get_surface_override_material_count():
			_rinse(mesh.get_active_material(s))
	bathed.emit(who)


## Once only: a second bath does not wash what is clean.
static func _rinse(worn: Material) -> void:
	while worn is ShaderMaterial:
		if not worn.has_meta(&"washed"):
			for key: StringName in DIRT:
				var now: Variant = (worn as ShaderMaterial).get_shader_parameter(key)
				if now is float:
					(worn as ShaderMaterial).set_shader_parameter(key, float(now) * float(DIRT[key]))
			worn.set_meta(&"washed", true)
		worn = worn.next_pass
