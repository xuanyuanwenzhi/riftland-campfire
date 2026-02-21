extends Control
# SaveSelect 场景脚本

@onready var btn_newstart: TextureButton = $LeftPanel/MenuBox/BtnNewStart
@onready var btn_more: TextureButton = $LeftPanel/MenuBox/BtnMore
@onready var new_game_overlay: Control = $NewGameOverlay

@onready var btn_load: TextureButton = $LeftPanel/MenuBox/BtnLoad
@onready var save_list_panel: Control = $SaveListPanel

var _newstart_base_scale: Vector2
var _more_base_scale: Vector2
var _load_base_scale: Vector2

const HUB_SCENE_PATH := "res://scenes/ui/MainHub.tscn"
const INTRO_CG_PATH := "res://scenes/cg/IntroCG.tscn"

# ✅ 没有存档地图时的默认地图 id（用你 config_map.json 里的真实 id）
# 你给的示例里有：center_simple_town_square_01
const DEFAULT_MAP_ID := "center_simple_town_square_01"

var _is_changing_scene := false

func _ready() -> void:
	_newstart_base_scale = btn_newstart.scale
	_more_base_scale = btn_more.scale
	_load_base_scale = btn_load.scale

	call_deferred("_setup_pivots")

	btn_newstart.button_down.connect(_on_newstart_down)
	btn_newstart.button_up.connect(_on_newstart_up)
	btn_newstart.pressed.connect(_on_newstart_pressed)
	btn_newstart.mouse_exited.connect(_on_newstart_cancel)

	btn_more.button_down.connect(_on_more_down)
	btn_more.button_up.connect(_on_more_up)
	btn_more.pressed.connect(_on_more_pressed)
	btn_more.mouse_exited.connect(_on_more_cancel)

	btn_load.button_down.connect(_on_load_down)
	btn_load.button_up.connect(_on_load_up)
	btn_load.mouse_exited.connect(_on_load_cancel)
	btn_load.pressed.connect(_on_load_pressed)

	save_list_panel.save_selected.connect(_on_save_selected)
	save_list_panel.visible = false

	SceneTransition.preload_scene(HUB_SCENE_PATH)
	SceneTransition.preload_scene(INTRO_CG_PATH)

	print("[SaveSelect] ready. scene=", get_tree().current_scene.scene_file_path)
	print("[SaveSelect] btn_load=", btn_load.name, " save_list_panel=", save_list_panel.name)
	print("[SaveSelect] HUB_SCENE_PATH=", HUB_SCENE_PATH, " INTRO_CG_PATH=", INTRO_CG_PATH)

func _setup_pivots() -> void:
	btn_newstart.pivot_offset = btn_newstart.size * 0.5
	btn_more.pivot_offset = btn_more.size * 0.5
	btn_load.pivot_offset = btn_load.size * 0.5

# -------------------------
# 新的开始
# -------------------------
func _on_newstart_down() -> void:
	btn_newstart.scale = _newstart_base_scale * 0.98
	btn_newstart.modulate = Color(0.85, 0.85, 0.85, 1.0)

func _on_newstart_up() -> void:
	_reset_newstart_visual()

func _on_newstart_cancel() -> void:
	_reset_newstart_visual()

func _reset_newstart_visual() -> void:
	btn_newstart.scale = _newstart_base_scale
	btn_newstart.modulate = Color(1, 1, 1, 1)

func _on_newstart_pressed() -> void:
	print("[SaveSelect] BtnNewStart pressed")
	await get_tree().create_timer(0.05).timeout
	new_game_overlay.open()

# -------------------------
# 更多
# -------------------------
func _on_more_down() -> void:
	btn_more.scale = _more_base_scale * 0.98
	btn_more.modulate = Color(0.85, 0.85, 0.85, 1.0)

func _on_more_up() -> void:
	_reset_more_visual()

func _on_more_cancel() -> void:
	_reset_more_visual()

func _reset_more_visual() -> void:
	btn_more.scale = _more_base_scale
	btn_more.modulate = Color(1, 1, 1, 1)

func _on_more_pressed() -> void:
	print("[SaveSelect] BtnMore pressed")
	await get_tree().create_timer(0.05).timeout

	var real_dir: String = ProjectSettings.globalize_path("user://data/saves")
	if not DirAccess.dir_exists_absolute(real_dir):
		DirAccess.make_dir_recursive_absolute(real_dir)

	print("[SaveSelect] 打开存档目录：", real_dir)
	OS.shell_open(real_dir)

# -------------------------
# 读取存档列表
# -------------------------
func _on_load_down() -> void:
	btn_load.scale = _load_base_scale * 0.98
	btn_load.modulate = Color(0.85, 0.85, 0.85, 1.0)

func _on_load_up() -> void:
	_reset_load_visual()

func _on_load_cancel() -> void:
	_reset_load_visual()

func _reset_load_visual() -> void:
	btn_load.scale = _load_base_scale
	btn_load.modulate = Color(1, 1, 1, 1)

func _on_load_pressed() -> void:
	print("[SaveSelect] BtnLoad pressed -> show SaveListPanel + refresh")

	save_list_panel.visible = true
	save_list_panel.z_index = 100
	save_list_panel.refresh()

	print("[SaveSelect] SaveListPanel: visible=", save_list_panel.visible,
		" pos=", save_list_panel.global_position,
		" size=", save_list_panel.size,
		" z=", save_list_panel.z_index)
# -------------------------
# ✅ 选中存档：只负责写存档 + 初始化运行时 + 跳转
# -------------------------
func _on_save_selected(save_data: Dictionary) -> void:
	if _is_changing_scene:
		print("[SaveSelect] ignore: already changing scene")
		return
	_is_changing_scene = true

	var acc := save_data.get("account", {}) as Dictionary
	var game := save_data.get("game", {}) as Dictionary

	var save_id := str(acc.get("save_id", ""))
	var player := str(acc.get("player_name", "Unnamed"))
	var progress := int(game.get("main_story_progress", 0))

	print("[SaveSelect] 选中存档：",
		" save_id=", save_id,
		" player=", player,
		" progress=", progress
	)

	# -------------------------------------------------
	# 1) 写入存档
	# -------------------------------------------------
	GameState.set_save(save_data)

	# -------------------------------------------------
	# 2) ✅ 统一入口：由 GameState 决定当前地图
	#    （新手 → 营地 / 正常 → 存档 or 兜底）
	# -------------------------------------------------
	GameState.init_runtime_after_load()

	print("[SaveSelect] GameState init_runtime OK. current_map_id=",
		GameState.get_current_map_id()
	)

	save_list_panel.visible = false

	# -------------------------------------------------
	# 3) 进度判断：是否播放开场 CG
	# -------------------------------------------------
	var target := HUB_SCENE_PATH
	if progress <= 1:
		target = INTRO_CG_PATH

	if not ResourceLoader.exists(target):
		push_error("[SaveSelect] target scene not found: " + target)
		_is_changing_scene = false
		return

	print("[SaveSelect] goto -> ", target)

	SceneTransition.preload_scene(target)
	await SceneTransition.change_scene(target, 0.35, 0.55, 0.0)
