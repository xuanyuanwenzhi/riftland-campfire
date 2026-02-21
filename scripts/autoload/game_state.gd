extends Node
# Autoload: GameState
# 负责：存档数据 + 运行时状态 + 世界规则初始化

signal save_loaded(save_data: Dictionary)
signal runtime_changed(key: String, value: Variant)

# -----------------------------
# 存档数据（来自文件）
# -----------------------------
var save_data: Dictionary = {}

# -----------------------------
# 运行时数据（不进存档）
# -----------------------------
var runtime: Dictionary = {} # 例如：current_map_id、tutorial_flags 等


# ==================================================
# 存档基础
# ==================================================

func set_save(d: Dictionary) -> void:
	save_data = d
	save_loaded.emit(save_data)

func has_save() -> bool:
	return not save_data.is_empty()

func get_account() -> Dictionary:
	return save_data.get("account", {}) as Dictionary

func get_game() -> Dictionary:
	return save_data.get("game", {}) as Dictionary


# ==================================================
# 玩家信息
# ==================================================

func get_player_name() -> String:
	var acc: Dictionary = get_account()
	return str(acc.get("player_name", "Unnamed"))

func get_level() -> int:
	var game: Dictionary = get_game()
	return int(game.get("adventure_level", 1))

func get_save_id() -> String:
	var acc: Dictionary = get_account()
	return str(acc.get("save_id", ""))


# ==================================================
# 主线进度（来自存档）
# ==================================================

func get_main_story_progress() -> int:
	var game: Dictionary = get_game()
	return int(game.get("main_story_progress", 0))

func set_main_story_progress(v: int) -> void:
	# 修改内存中的存档数据（是否写回文件由你以后决定）
	var game: Dictionary = get_game()
	game["main_story_progress"] = v
	save_data["game"] = game


# ==================================================
# 当前地图（运行时）
# ==================================================

func set_current_map_id(id: String) -> void:
	runtime["current_map_id"] = id
	runtime_changed.emit("current_map_id", id)

func get_current_map_id() -> String:
	return str(runtime.get("current_map_id", ""))

func has_current_map_id() -> bool:
	return runtime.has("current_map_id")


# ==================================================
# ✅ 关键：存档加载后的运行时初始化
# ==================================================
# 只在“进入游戏时”调用一次
# 决定：新手进哪？正常玩家进哪？
# ==================================================

func init_runtime_after_load() -> void:
	if not has_save():
		return

	var progress: int = get_main_story_progress()

	# -------------------------
	# 新手阶段：强制营地
	# -------------------------
	if progress < 3:
		set_current_map_id("center_simple_town_camp_01")
		return

	# -------------------------
	# 正常流程：从存档读 or 兜底
	# -------------------------
	var game: Dictionary = get_game()
	var id: String = str(
		game.get("current_map_id", "center_simple_town_square_01")
	)

	set_current_map_id(id)
