extends Node3D
## One built weapon as a scene (C-ARMS), for whoever takes gear by the path of a scene: CastLook.hold puts the gear
## table of data/enemies.json into the fists of enemies and villagers. It repaints every mesh it finds in a scene as
## flat colour, so the textured model is not in the scene: it comes in _ready, which is after that. Without the built
## model the plain shape of ItemModels stands in, turned point up as gear is.

const Arms := preload("res://scripts/systems/arms_look.gd")
const Models := preload("res://scripts/systems/item_models.gd")

## Setting it reads the model, so a figure built ahead of time (CastDirector) has its weapon read as well.
@export var arm: StringName = &"":
	set(value):
		arm = value
		Arms.warm(value)
## ItemModels shape for a machine without the built model.
@export var plain: Dictionary = {}
## Coals and candle: how bright they are, 0 for cold iron.
@export var glow: float = 0.0


func _ready() -> void:
	var built: MeshInstance3D = Arms.part(arm)
	if built != null:
		if glow > 0.0:
			built.material_override = Arms.lit(arm, glow)
		add_child(built)
		return
	var stand_in: Node3D = Models.build(arm, {"look": plain})
	if not Arms.UPRIGHT.has(String(arm)):
		stand_in.rotation.x = PI # not Arms.TURNED: the plain shapes have their edge toward +X in the hand, as the files have
	add_child(stand_in)
