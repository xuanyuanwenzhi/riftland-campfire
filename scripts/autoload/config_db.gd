extends Node
# Autoload: ConfigDb
# 负责读取 config/*.json 并提供查表接口（Godot 4.6，开启“warning treated as error”也不报）

const MAP_CONFIG_PATH: String = "res://config/config_map.json"
const DIALOGUE_CONFIG_PATH: String = "res://config/dialogues.json"
const GROWTH_CONFIG_PATH: String = "res://config/config_growth.json"
const ITEM_CONFIG_PATH: String = "res://config/config_items.json"
const SKILL_CONFIG_PATH: String = "res://config/skills.json"       # skills.json 根为 Array
const SPRITES_CONFIG_PATH: String = "res://config/sprites.json"     # sprites.json 根为 Array

# 原始数据
var _maps_raw: Array = []
var _dialogues_raw: Array = []
var _growth_raw: Dictionary = {}
var _items_raw: Array = []
var _skills_raw: Array = []
var _sprites_raw: Array = []

# 索引
var _maps_by_id: Dictionary = {}
var _dialogues_by_id: Dictionary = {}
var _growth_by_id: Dictionary = {}
var _items_by_id: Dictionary = {}
var _skills_by_id: Dictionary = {}
var _sprites_by_id: Dictionary = {}

func _ready() -> void:
	load_all()

func load_all() -> void:
	load_map_config(MAP_CONFIG_PATH)
	load_dialogue_config(DIALOGUE_CONFIG_PATH)
	load_growth_config(GROWTH_CONFIG_PATH)
	load_item_config(ITEM_CONFIG_PATH)
	load_skill_config(SKILL_CONFIG_PATH)
	load_sprites_config(SPRITES_CONFIG_PATH)

func reload() -> void:
	load_all()

# ============================================================
# 通用：读文件 + JSON parse（内部用）
# ============================================================
func _read_json(path: String) -> Variant:
	if not ResourceLoader.exists(path):
		push_warning("[ConfigDB] file not found: %s" % path)
		return null

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[ConfigDB] open failed: %s" % path)
		return null

	var text: String = f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("[ConfigDB] json parse failed (null). path=%s" % path)
		return null

	return parsed

# ============================================================
# Map
# ============================================================
func load_map_config(path: String) -> void:
	_maps_raw.clear()
	_maps_by_id.clear()

	var parsed: Variant = _read_json(path)
	if parsed == null:
		return

	if typeof(parsed) != TYPE_ARRAY:
		push_error("[ConfigDB] invalid map json root, expected Array: %s" % path)
		return

	_maps_raw = parsed as Array

	for item in _maps_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var id: String = str(d.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if _maps_by_id.has(id):
			push_warning("[ConfigDB] duplicated map id: %s" % id)
			continue
		_maps_by_id[id] = d

	print("[ConfigDB] map loaded. count=%d indexed=%d" % [_maps_raw.size(), _maps_by_id.size()])


# ============================================================
# Dialogue  (root: { dialogues: [] })
# ============================================================
func load_dialogue_config(path: String) -> void:
	_dialogues_raw.clear()
	_dialogues_by_id.clear()

	var parsed: Variant = _read_json(path)
	if parsed == null:
		return

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[ConfigDB] invalid dialogue json root, expected Dictionary: %s" % path)
		return

	var root: Dictionary = parsed as Dictionary
	if not root.has("dialogues"):
		push_error("[ConfigDB] invalid dialogue json root, expected {dialogues: []}: %s" % path)
		return

	var arr: Variant = root.get("dialogues", [])
	if typeof(arr) != TYPE_ARRAY:
		push_error("[ConfigDB] dialogue json 'dialogues' is not Array: %s" % path)
		return

	_dialogues_raw = arr as Array

	for item in _dialogues_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var id: String = str(d.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if _dialogues_by_id.has(id):
			push_warning("[ConfigDB] duplicated dialogue id: %s" % id)
			continue
		_dialogues_by_id[id] = d

	print("[ConfigDB] dialogue loaded. count=%d indexed=%d" % [_dialogues_raw.size(), _dialogues_by_id.size()])


# ============================================================
# Growth (root: { growth_types: { ... } })
# ============================================================
func load_growth_config(path: String) -> void:
	_growth_raw.clear()
	_growth_by_id.clear()

	var parsed: Variant = _read_json(path)
	if parsed == null:
		return

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[ConfigDB] invalid growth json root, expected Dictionary: %s" % path)
		return

	var root: Dictionary = parsed as Dictionary
	if not root.has("growth_types"):
		push_error("[ConfigDB] invalid growth json root, expected {growth_types: {}}: %s" % path)
		return

	var types_v: Variant = root.get("growth_types", {})
	if typeof(types_v) != TYPE_DICTIONARY:
		push_error("[ConfigDB] growth json 'growth_types' is not Dictionary: %s" % path)
		return

	_growth_raw = types_v as Dictionary

	for k in _growth_raw.keys():
		var growth_data_v: Variant = _growth_raw[k]
		if typeof(growth_data_v) != TYPE_DICTIONARY:
			push_warning("[ConfigDB] invalid growth data type for key: %s" % str(k))
			continue
		var growth_data: Dictionary = growth_data_v as Dictionary
		var id: String = str(growth_data.get("id", "")).strip_edges()
		if id.is_empty():
			push_warning("[ConfigDB] growth data missing id for key: %s" % str(k))
			continue
		if _growth_by_id.has(id):
			push_warning("[ConfigDB] duplicated growth id: %s" % id)
			continue
		_growth_by_id[id] = growth_data

	print("[ConfigDB] growth loaded. count=%d indexed=%d" % [_growth_raw.size(), _growth_by_id.size()])


# ============================================================
# Items (root: { items: [] })
# ============================================================
func load_item_config(path: String) -> void:
	_items_raw.clear()
	_items_by_id.clear()

	var parsed: Variant = _read_json(path)
	if parsed == null:
		return

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[ConfigDB] invalid item json root, expected Dictionary: %s" % path)
		return

	var root: Dictionary = parsed as Dictionary
	if not root.has("items"):
		push_error("[ConfigDB] invalid item json root, expected {items: []}: %s" % path)
		return

	var arr: Variant = root.get("items", [])
	if typeof(arr) != TYPE_ARRAY:
		push_error("[ConfigDB] item json 'items' is not Array: %s" % path)
		return

	_items_raw = arr as Array

	for item in _items_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var id: String = str(d.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if _items_by_id.has(id):
			push_warning("[ConfigDB] duplicated item id: %s" % id)
			continue
		_items_by_id[id] = d

	print("[ConfigDB] item loaded. count=%d indexed=%d" % [_items_raw.size(), _items_by_id.size()])


# ============================================================
# Skills (root: Array)
# ============================================================
func load_skill_config(path: String) -> void:
	_skills_raw.clear()
	_skills_by_id.clear()

	var parsed: Variant = _read_json(path)
	if parsed == null:
		return

	if typeof(parsed) != TYPE_ARRAY:
		push_error("[ConfigDB] invalid skill json root, expected Array: %s" % path)
		return

	_skills_raw = parsed as Array

	for item in _skills_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var id: String = str(d.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if _skills_by_id.has(id):
			push_warning("[ConfigDB] duplicated skill id: %s" % id)
			continue
		_skills_by_id[id] = d

	print("[ConfigDB] skill loaded. count=%d indexed=%d" % [_skills_raw.size(), _skills_by_id.size()])


# ============================================================
# Sprites (root: Array)
# ============================================================
func load_sprites_config(path: String) -> void:
	_sprites_raw.clear()
	_sprites_by_id.clear()

	var parsed: Variant = _read_json(path)
	if parsed == null:
		return

	if typeof(parsed) != TYPE_ARRAY:
		push_error("[ConfigDB] invalid sprites json root, expected Array: %s" % path)
		return

	_sprites_raw = parsed as Array

	for item in _sprites_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var id: String = str(d.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if _sprites_by_id.has(id):
			push_warning("[ConfigDB] duplicated sprite id: %s" % id)
			continue
		_sprites_by_id[id] = d

	print("[ConfigDB] sprites loaded. count=%d indexed=%d" % [_sprites_raw.size(), _sprites_by_id.size()])


# ============================================================
# Map query
# ============================================================
func has_map(id: String) -> bool:
	return _maps_by_id.has(id)

func get_map_entry(id: String) -> Dictionary:
	if _maps_by_id.has(id):
		return _maps_by_id[id] as Dictionary
	return {}

func get_bg_path(id: String) -> String:
	return str(get_map_entry(id).get("bg_path", ""))

func get_sub_map_name(id: String) -> String:
	var d := get_map_entry(id)
	return str(d.get("sub_map", d.get("sub_map_name", "")))

func get_chapter(id: String) -> String:
	return str(get_map_entry(id).get("chapter", ""))

func get_section(id: String) -> String:
	return str(get_map_entry(id).get("section", ""))

func get_direction(id: String) -> String:
	return str(get_map_entry(id).get("direction", ""))

func get_difficulty(id: String) -> String:
	return str(get_map_entry(id).get("difficulty", ""))

func query_maps(direction: String = "", difficulty: String = "", chapter: String = "", section: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _maps_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		if direction != "" and str(d.get("direction", "")) != direction:
			continue
		if difficulty != "" and str(d.get("difficulty", "")) != difficulty:
			continue
		if chapter != "" and str(d.get("chapter", "")) != chapter:
			continue
		if section != "" and str(d.get("section", "")) != section:
			continue
		out.append(d)
	return out


# ============================================================
# Dialogue query
# ============================================================
func has_dialogue(id: String) -> bool:
	return _dialogues_by_id.has(id)

func get_dialogue_entry(id: String) -> Dictionary:
	if _dialogues_by_id.has(id):
		return _dialogues_by_id[id] as Dictionary
	return {}

func get_dialogue_by_progress(progress: float) -> Dictionary:
	for item in _dialogues_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		if bool(d.get("auto_play", false)) and float(d.get("trigger_progress", -1.0)) == progress:
			return d
	return {}


# ============================================================
# Growth query + calculator
# ============================================================
func has_growth(id: String) -> bool:
	return _growth_by_id.has(id)

func get_growth_entry(id: String) -> Dictionary:
	if _growth_by_id.has(id):
		return _growth_by_id[id] as Dictionary
	return {}

func calculate_growth_stats(growth_id: String, level: int, quality: String = "B") -> Dictionary:
	level = clamp(level, 1, 20)

	var q: String = quality.strip_edges().to_upper()
	if not (q in ["B", "A", "S"]):
		push_warning("[ConfigDB] invalid quality: %s, use B instead" % q)
		q = "B"

	var growth_data: Dictionary = get_growth_entry(growth_id)
	if growth_data.is_empty():
		push_warning("[ConfigDB] growth id not found: %s" % growth_id)
		return {}

	var quality_multiplier: Dictionary = {"B": 1.0, "A": 1.1, "S": 1.3}
	var multiplier: float = float(quality_multiplier.get(q, 1.0))

	var level_1_v: Variant = growth_data.get("level_1", {})
	var per_level_v: Variant = growth_data.get("per_level", {})
	var level_20_v: Variant = growth_data.get("level_20", {})

	var level_1: Dictionary = (level_1_v as Dictionary) if typeof(level_1_v) == TYPE_DICTIONARY else {}
	var per_level: Dictionary = (per_level_v as Dictionary) if typeof(per_level_v) == TYPE_DICTIONARY else {}
	var level_20: Dictionary = (level_20_v as Dictionary) if typeof(level_20_v) == TYPE_DICTIONARY else {}

	var stats: Dictionary = {}
	var attrs: Array[String] = ["hp", "atk", "def", "agi", "acc", "tal"]

	for attr in attrs:
		var base: float = float(level_1.get(attr, 0.0))
		var inc: float = float(per_level.get(attr, 0.0))
		var base_stat: float = 0.0

		if level == 20:
			base_stat = float(level_20.get(attr, 0.0))
		else:
			base_stat = base + float(level - 1) * inc

		stats[attr] = round(base_stat * multiplier)

	return stats


# ============================================================
# Item query (增强版：支持战斗/场外过滤；兼容 battle_available 旧字段)
# ============================================================
func has_item(id: String) -> bool:
	return _items_by_id.has(id)

func get_item_entry(id: String) -> Dictionary:
	if _items_by_id.has(id):
		return _items_by_id[id] as Dictionary
	return {}

# item_type/sub_type 传空字符串表示不过滤
# usable_in_battle / usable_out_battle:
#   传 null 表示不过滤；传 true/false 表示必须匹配
func query_items(
	item_type: String = "",
	sub_type: String = "",
	usable_in_battle: Variant = null,
	usable_out_battle: Variant = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _items_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary

		if item_type != "" and str(d.get("type", "")) != item_type:
			continue
		if sub_type != "" and str(d.get("sub_type", "")) != sub_type:
			continue

		# 兼容：新字段 usable_in_battle / usable_out_battle
		#      老字段 battle_available（只表示战斗可用）
		if usable_in_battle != null:
			var v_battle: bool = false
			if d.has("usable_in_battle"):
				v_battle = bool(d.get("usable_in_battle", false))
			else:
				v_battle = bool(d.get("battle_available", false))
			if v_battle != bool(usable_in_battle):
				continue

		if usable_out_battle != null:
			var v_out: bool = bool(d.get("usable_out_battle", false))
			if v_out != bool(usable_out_battle):
				continue

		out.append(d)

	return out

func get_item_name_cn(id: String) -> String:
	var d := get_item_entry(id)
	return str(d.get("name_cn", d.get("id", id)))

func get_item_target(id: String) -> String:
	var d := get_item_entry(id)
	return str(d.get("target", "none"))

func get_item_effect_type(id: String) -> String:
	var d := get_item_entry(id)
	var eff_v: Variant = d.get("effect", {})
	if typeof(eff_v) != TYPE_DICTIONARY:
		return ""
	var eff: Dictionary = eff_v as Dictionary
	return str(eff.get("type", ""))

func get_item_effect_params(id: String) -> Dictionary:
	var d := get_item_entry(id)
	var eff_v: Variant = d.get("effect", {})
	if typeof(eff_v) != TYPE_DICTIONARY:
		return {}
	var eff: Dictionary = eff_v as Dictionary
	var p_v: Variant = eff.get("params", {})
	if typeof(p_v) == TYPE_DICTIONARY:
		return p_v as Dictionary
	return {}


# ============================================================
# Skill query
# ============================================================
func has_skill(id: String) -> bool:
	return _skills_by_id.has(id)

func get_skill_entry(id: String) -> Dictionary:
	if _skills_by_id.has(id):
		return _skills_by_id[id] as Dictionary
	return {}

func get_all_skills() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _skills_raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


# ============================================================
# Sprite query
# ============================================================
func has_sprite(id: String) -> bool:
	return _sprites_by_id.has(id)

func get_sprite_entry(id: String) -> Dictionary:
	if _sprites_by_id.has(id):
		return _sprites_by_id[id] as Dictionary
	return {}

func get_all_sprites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _sprites_raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out

func query_sprites_by_element(element_code: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var e: String = element_code.strip_edges().to_upper()
	for item in _sprites_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var els_v: Variant = d.get("elements", [])
		if typeof(els_v) != TYPE_ARRAY:
			continue
		for v in els_v as Array:
			if str(v).to_upper() == e:
				out.append(d)
				break
	return out

func query_sprites_by_quality(quality: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var q: String = quality.strip_edges().to_upper()
	for item in _sprites_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		if str(d.get("quality", "")).to_upper() == q:
			out.append(d)
	return out

func query_sprites_by_role(role: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r: String = role.strip_edges()
	for item in _sprites_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		if str(d.get("role", "")) == r:
			out.append(d)
	return out
