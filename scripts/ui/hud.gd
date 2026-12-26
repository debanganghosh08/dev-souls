extends CanvasLayer
class_name Hud
## In-world overlay coordinator. Binds the player and level to its three parts — HudGauges (health, stamina,
## vignette, weapon slot), HudPrompt (prompt and refusal line) and ItemToasts — and owns the lore card.
## Nothing here knows which level is loaded; main.gd calls bind_player / bind_level, or the player is found
## by group. The whole %Overlay hides whenever Game.state is not PLAYING.

const PLAYER_GROUP := &"player"
const HudQuick := preload("res://scripts/ui/hud_quick.gd")
const FoeBars := preload("res://scripts/ui/foe_bars.gd")
const TalkPanel := preload("res://scripts/ui/talk_panel.gd")
const DARK_IN := 0.9
const DARK_HOLD := 0.8
const DARK_OUT := 1.3
const VIGNETTE_PARAM := HudGauges.VIGNETTE_PARAM

## Whoever comes into the world later finds the HUD by this: searching the whole tree for it took 60 ms a villager.
const GROUP := &"hud"
@onready var _overlay: Control = %Overlay
@onready var _gauges: HudGauges = %Gauges
@onready var _prompt: HudPrompt = %PromptLine
@onready var _toasts: ItemToasts = %Toasts
@onready var _lore_card: LoreCard = %LoreCard

var _game: Node
var _inventory: Node
var _player: Node
var _detector: InteractionDetector
var _quick: HudQuick
var _foes: FoeBars
var _gear: Node
var _talk: TalkPanel
var _dark: ColorRect


func _ready() -> void:
	add_to_group(GROUP)
	_game = get_node_or_null(^"/root/Game")
	_inventory = get_node_or_null(^"/root/Inventory")
	_quick = HudQuick.new()
	_overlay.add_child(_quick)
	_foes = FoeBars.new()
	_overlay.add_child(_foes)
	_overlay.move_child(_foes, 0)
	# not under the overlay: that is hidden whenever the game is not being played, and a talk holds the game
	_talk = TalkPanel.new()
	_talk.name = "TalkPanel"
	add_child(_talk)
	if _game != null:
		_game.state_changed.connect(_on_state_changed)
		_game.respawned.connect(_sync_from_player)
		_overlay.visible = _game.state == _game.State.PLAYING
	if _inventory != null:
		_inventory.item_added.connect(_on_item_added)
	if _player == null:
		var found: Node = get_tree().get_first_node_in_group(PLAYER_GROUP)
		if found != null:
			bind_player(found)
	else:
		_bind_gauges()


func bind_player(player: Node) -> void:
	_unbind_player()
	_player = player
	_detector = _find_detector(player)
	if _detector != null:
		_detector.focus_changed.connect(_on_focus_changed)
		_detector.interaction_refused.connect(_on_interaction_refused)
	for hook: Array in _player_hooks():
		if player.has_signal(hook[0]) and not player.is_connected(hook[0], hook[1]):
			player.connect(hook[0], hook[1])
	if is_node_ready():
		_bind_gauges()


## Connects every LoreStone under `root` to the lore card. Call again after loading another area.
func bind_level(root: Node) -> void:
	for stone: LoreStone in _collect_stones(root, []):
		if not stone.reading_requested.is_connected(_on_reading_requested):
			stone.reading_requested.connect(_on_reading_requested)
		var talk: NpcTalk = stone as NpcTalk
		if talk != null and _talk != null and not talk.talk_requested.is_connected(_talk.open):
			talk.talk_requested.connect(_talk.open)
			talk.panel = true


func lore_card() -> LoreCard:
	return _lore_card


func talk_panel() -> TalkPanel:
	return _talk


## A line somebody says in passing (a companion on the road, a host in the morning): shown, not stopped for.
func say(speaker: String, line: String) -> void:
	_prompt.say(UiText.text("said_format") % [speaker, line] if speaker != "" else line)


## The screen goes dark, `then` happens unseen, and the light comes back: a night's sleep. The game is held meanwhile.
func through_dark(then: Callable) -> void:
	if _dark == null:
		_dark = ColorRect.new()
		_dark.color = Color.BLACK
		_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
		_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dark.modulate.a = 0.0
		_dark.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_dark)
	var held: bool = _game != null and _game.state == _game.State.PLAYING
	if held:
		_game.state = _game.State.PAUSED
	var tween: Tween = _dark.create_tween()
	tween.tween_property(_dark, ^"modulate:a", 1.0, DARK_IN)
	tween.tween_callback(then)
	tween.tween_interval(DARK_HOLD)
	tween.tween_callback(func() -> void:
		if held and _game.state == _game.State.PAUSED:
			_game.state = _game.State.PLAYING)
	tween.tween_property(_dark, ^"modulate:a", 0.0, DARK_OUT)


func is_lore_open() -> bool:
	return _lore_card != null and _lore_card.is_open()


func _unbind_player() -> void:
	if _detector != null and is_instance_valid(_detector):
		_detector.focus_changed.disconnect(_on_focus_changed)
		_detector.interaction_refused.disconnect(_on_interaction_refused)
	_detector = null
	if _player != null and is_instance_valid(_player):
		for hook: Array in _player_hooks():
			if _player.has_signal(hook[0]) and _player.is_connected(hook[0], hook[1]):
				_player.disconnect(hook[0], hook[1])
	_player = null
	if _gauges != null:
		_gauges.bind(null, null)
	if _gear != null and is_instance_valid(_gear) and _gear.is_connected(&"notice", _on_interaction_refused):
		_gear.disconnect(&"notice", _on_interaction_refused)
	_gear = null
	if _quick != null:
		_quick.bind(null)


func _player_hooks() -> Array[Array]:
	return [
		[&"health_changed", _on_health_changed],
		[&"damaged", _on_damaged],
		[&"took_fall_damage", _on_fall_damage],
	]


# Gauges exist only once the scene is ready; a bind before that (tests) is completed here from _ready.
func _bind_gauges() -> void:
	var melee: Melee = _player.get_melee() if _player != null and _player.has_method(&"get_melee") else null
	_gauges.bind(_player, melee)
	_foes.bind(melee)
	_gear = _player.get_gear() if _player != null and _player.has_method(&"get_gear") else null
	_quick.bind(_gear)
	if _gear != null and not _gear.is_connected(&"notice", _on_interaction_refused):
		_gear.connect(&"notice", _on_interaction_refused)
	_sync_from_player()


func _sync_from_player() -> void:
	if _gauges != null:
		_gauges.sync_from_player()


func _on_health_changed(fraction: float) -> void:
	_gauges.on_health_changed(fraction)


func _on_damaged(amount: float, _from: Node) -> void:
	_gauges.on_damaged(amount)


func _on_fall_damage(drop: float) -> void:
	_gauges.on_fall_damage(drop)


func _on_state_changed(_old: int, new: int) -> void:
	if _game == null:
		return
	_overlay.visible = new == _game.State.PLAYING


func _on_focus_changed(target: Interactable) -> void:
	_prompt.on_focus_changed(target)


func _on_interaction_refused(reason: String) -> void:
	_prompt.on_interaction_refused(reason)


func _on_item_added(id: StringName, amount: int) -> void:
	var item_name: String = String(id)
	if _inventory != null:
		var definition: Dictionary = _inventory.definition(id)
		if definition.has("name"):
			item_name = str(definition["name"])
	if amount > 1:
		item_name = UiText.text("acquired_amount") % [item_name, amount]
	_toasts.push(UiText.text("acquired") % item_name)
	# Deferred: the player's auto-equip listens to the same signal and may run after this handler.
	_gauges.refresh_weapon.call_deferred()


func _on_reading_requested(title: String, body: String) -> void:
	_lore_card.open(title, body)


func _find_detector(player: Node) -> InteractionDetector:
	for child: Node in player.get_children():
		if child is InteractionDetector:
			return child
	return null


func _collect_stones(node: Node, out: Array[LoreStone]) -> Array[LoreStone]:
	if node is LoreStone:
		out.append(node)
	for child: Node in node.get_children():
		_collect_stones(child, out)
	return out
