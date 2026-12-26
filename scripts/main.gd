extends Node
## Entry point. Composes title screen, level and overlays; owns the GameSettings instance.
## To ship a real area, change LEVEL_PATH (or pass another path to _begin_level): nothing else here cares.
## `--probe` hands the frame loop to MainProbe, which prints PROBE lines on a throwaway save slot.
##
## Overlay ownership: an overlay (pause menu, lore card, inventory panel, item card) may take the screen only
## while Game.state == PLAYING; it alone moves the state to PAUSED, frees the mouse, and on close moves it
## back and recaptures. So at most one holds the screen, and none can open over DEAD or MENU. The death
## screen and HUD never touch the mouse or the state; Main owns the MENU <-> PLAYING transitions.

const WarmUp := preload("res://scripts/systems/warm_up.gd")
const TitleWork := preload("res://scripts/systems/title_work.gd")
const Reading := preload("res://scripts/systems/reading.gd")
const HitFeel := preload("res://scripts/systems/hit_feel.gd")
const WorldEvents := preload("res://scripts/systems/world_events.gd")
const LEVEL_PATH := "res://scenes/levels/vale.tscn"
const FIRST_FRAMES := 20
const QUIT_WAIT_MSEC := 10000
const PROBE_SLOT := "user://probe_ui_slot.json"
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const DEATH_SCENE := preload("res://scenes/ui/death_screen.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const INVENTORY_SCENE := preload("res://scenes/ui/inventory_panel.tscn")
const ITEM_CARD_SCENE := preload("res://scenes/ui/item_card.tscn")
const ENDING_SCENE := preload("res://scenes/ui/ending_card.tscn")

@onready var _menu: MainMenu = %MainMenu
@onready var _loading: CanvasLayer = %Loading
@onready var _loading_label: Label = %LoadingLabel
@onready var _level_root: Node3D = %LevelRoot
@onready var _overlays: Node = %Overlays
@onready var _item_card_layer: CanvasLayer = %ItemCardLayer

var _quitting: bool = false
var _settings: GameSettings
var _game: Node
var _save: Node
var _level: Node
var _hud: Hud
var _death: DeathScreen
var _pause: PauseMenu
var _inventory_panel: InventoryPanel
var _map: MapPanel
var _item_card: ItemCard
var _ending_card: EndingCard
var _loading_path: String = ""
var _continue_after_load: bool = false
var _probe: MainProbe
var _ahead: bool = false
var _title_work: TitleWork = TitleWork.new()


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	_save = get_node_or_null(^"/root/SaveGame")
	if OS.get_cmdline_user_args().has("--probe"):
		_probe = MainProbe.new(self)
	if _probe != null and _save != null:
		# Before anything can write: a probe must never read, overwrite or delete the real save.
		_save.use_slot_path(PROBE_SLOT)
		_save.delete()
	_settings = GameSettings.load_settings()
	_settings.apply()
	_loading_label.text = UiText.text("loading")
	_loading.visible = false
	_menu.settings = _settings
	_menu.continue_requested.connect(func() -> void: _begin_level(LEVEL_PATH, true))
	_menu.new_journey_requested.connect(func() -> void: _begin_level(LEVEL_PATH, false))
	_menu.quit_requested.connect(_quit)
	_menu.get_node(^"%SettingsPanel").changed.connect(_push_settings_to_player)
	get_tree().auto_accept_quit = false
	_show_title()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


func _process(_delta: float) -> void:
	if _loading_path != "" and not _quitting:
		_poll_level_load()
	if _probe != null:
		_probe.step()


## The workers go first: a thread still running when the engine closes brings it down or leaves it hanging.
func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	Reading.close()
	var until: int = Time.get_ticks_msec() + QUIT_WAIT_MSEC
	while (not _title_work.finish() or Reading.busy()) and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	get_tree().quit()


# --- flow ------------------------------------------------------------------------------------------------

func _show_title() -> void:
	if _game != null:
		_game.state = _game.State.MENU
	UiUtil.set_mouse_captured(false)
	_menu.open()
	_read_ahead()


## The level's files are read while the player looks at the title: ten seconds of the wait that nobody sees.
func _read_ahead() -> void:
	if _probe == null and not _ahead and DisplayServer.get_name() != "headless":
		_ahead = Reading.request(LEVEL_PATH, true) == OK
		_title_work.begin()


## The one place a level is loaded. Threaded so a large area shows "Awakening..." instead of a hang.
func _begin_level(path: String, continue_save: bool) -> void:
	if _loading_path != "":
		return
	_continue_after_load = continue_save
	if not continue_save and _save != null:
		_save.begin_new()
	_menu.visible = false
	_loading.visible = true
	var err: Error = OK
	if not (_ahead and path == LEVEL_PATH):
		err = Reading.request(path, true)
	_ahead = false
	if err != OK:
		push_error("Main: cannot load %s (%s)" % [path, error_string(err)])
		_loading.visible = false
		_show_title()
		return
	_loading_path = path


func _poll_level_load() -> void:
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_loading_path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or not _title_work.finish():
		return
	var path: String = _loading_path
	_loading_path = ""
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		push_error("Main: loading %s failed (status %d)" % [path, status])
		_loading.visible = false
		_show_title()
		return
	_enter_level(ResourceLoader.load_threaded_get(path) as PackedScene)


func _enter_level(scene: PackedScene) -> void:
	_level = scene.instantiate()
	_level_root.add_child(_level)
	_hud = HUD_SCENE.instantiate()
	_death = DEATH_SCENE.instantiate()
	_pause = PAUSE_SCENE.instantiate()
	_pause.settings = _settings
	_pause.quit_to_title_requested.connect(_leave_level)
	_pause.get_node(^"%SettingsPanel").changed.connect(_push_settings_to_player)
	_inventory_panel = INVENTORY_SCENE.instantiate()
	# The map is built in code (MapPanel._build) rather than loaded from a .tscn: every node in it is
	# placed by arithmetic, and a scene file would only repeat those numbers in a second place.
	_map = MapPanel.new()
	_item_card = ITEM_CARD_SCENE.instantiate()
	# The journey's last screen never hands the game back, so it leaves for the title like the pause menu's
	# "Save and Quit" does. It listens to Game.journey_ended itself; Main only owns the way out.
	_ending_card = ENDING_SCENE.instantiate()
	_ending_card.finished.connect(_leave_level)
	_overlays.add_child(_hud)
	_overlays.add_child(_death)
	_overlays.add_child(_inventory_panel)
	_overlays.add_child(_map)
	_overlays.add_child(_pause)
	_overlays.add_child(_ending_card)
	_item_card_layer.add_child(_item_card)
	var player: Node = _find_player()
	if player != null:
		_hud.bind_player(player)
		_inventory_panel.bind_player(player)
		if player is Node3D:
			_map.bind_player(player as Node3D)
	_hud.bind_level(_level)
	_map.bind_level(_level)
	if _game != null:
		_game.state = _game.State.PLAYING
	# load_slot only after the level is in the tree, so restored state lands on live nodes.
	if _continue_after_load and _save != null and _save.load_slot() and player is Node3D and _game != null:
		WaygateTravel.make_ready(player as Node3D, _game.player_position)
		(player as Node3D).global_position = _game.player_position
		if player.has_method(&"get_camera_rig") and player.get_camera_rig() != null:
			player.get_camera_rig().snap_to_target()
	elif player is Node3D:
		WaygateTravel.make_ready(player as Node3D, (player as Node3D).global_position)
	var armed: bool = PlayerLoadout.arm(get_node_or_null(^"/root/Inventory"))
	if player != null:
		# The suit of the first step goes into the bag after PlayerGear has read what is worn: it reads once more.
		var gear: Node = player.get_node_or_null(^"Gear")
		if gear != null and gear.has_method(&"sync"):
			gear.call_deferred(&"sync")
		if player.has_method(&"take_up_arms"):
			# after PlayerGear has read back what was in the hand, which waits for the end of the frame too
			player.call_deferred(&"take_up_arms", armed)
		var feel: HitFeel = HitFeel.new()
		_level.add_child(feel)
		feel.bind(player)
		var events: WorldEvents = WorldEvents.new()
		events.name = "WorldEvents"
		_level.add_child(events)
	_push_settings_to_player()
	if _probe != null or DisplayServer.get_name() == "headless":
		_open_level(player)
		return
	# The rest of the load, still behind the cover: nobody moves or is met until it is done.
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if _game != null:
		_game.state = _game.State.MENU
	var warm: WarmUp = WarmUp.new()
	_level.add_child(warm)
	warm.finished.connect(_open_level.bind(player))
	warm.begin(_level)


func _open_level(player: Node) -> void:
	if player != null:
		player.process_mode = Node.PROCESS_MODE_INHERIT
	if _game != null:
		_game.state = _game.State.PLAYING
	UiUtil.set_mouse_captured(true)
	# everything that waited for the game to begin does so in its first few frames: under the cover, not in sight
	if _probe == null and DisplayServer.get_name() != "headless":
		for _i: int in FIRST_FRAMES:
			await get_tree().process_frame
	_loading.visible = false


func _leave_level() -> void:
	for overlay: Node in [_hud, _death, _pause, _inventory_panel, _map, _item_card, _ending_card]:
		if overlay != null:
			overlay.queue_free()
	_hud = null
	_death = null
	_pause = null
	_inventory_panel = null
	_map = null
	_item_card = null
	_ending_card = null
	if _level != null:
		_level.queue_free()
		_level = null
	_show_title()


func _find_player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


func _push_settings_to_player() -> void:
	var player: Node = _find_player()
	if player == null or not player.has_method(&"get_camera_rig"):
		return
	var rig: Node3D = player.get_camera_rig()
	if rig == null:
		return
	rig.set(&"mouse_sensitivity", _settings.mouse_sensitivity)
	rig.set(&"invert_y", _settings.invert_y)


func _state_name() -> String:
	if _game == null:
		return "NO GAME"
	return str(_game.State.keys()[_game.state])
