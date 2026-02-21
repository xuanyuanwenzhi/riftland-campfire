extends Node
# Autoload: ConfigDB
# 负责读取 config/*.json 并提供查表接口（Godot 4.6，开启“warning treated as error”也不报）

const MAP_CONFIG_PATH: String = "res://config/config_map.json"
# 新增：对话配置路径
const DIALOGUE_CONFIG_PATH: String = "res://config/dialogues.json"
# 新增：升级基数配置路径
const GROWTH_CONFIG_PATH: String = "res://config/config_growth.json"
# 新增：道具配置路径
const ITEM_CONFIG_PATH: String = "res://config/config_items.json"
# 新增：技能配置路径（skills.json 根为 Array）
const SKILL_CONFIG_PATH: String = "res://config/skills.json"

# 原始数组（json 读出来就是 Array）
var _maps_raw: Array = []
# 新增：对话原始数据
var _dialogues_raw: Array = []
# 新增：升级基数原始数据（字典类型，因为JSON根是对象）
var _growth_raw: Dictionary = {}
# 新增：道具原始数据
var _items_raw: Array = []
# 新增：技能原始数据
var _skills_raw: Array = []

# 索引：id -> Dictionary（查找快）
var _maps_by_id: Dictionary = {}
# 新增：对话索引（id -> 对话配置）
var _dialogues_by_id: Dictionary = {}
# 新增：升级基数索引（成长类型id -> 配置）
var _growth_by_id: Dictionary = {}
# 新增：道具索引（id -> 道具配置）
var _items_by_id: Dictionary = {}
# 新增：技能索引（id -> 技能配置）
var _skills_by_id: Dictionary = {}


func _ready() -> void:
	# 启动时加载一次（文件不存在也不会崩）
	load_all()


func load_all() -> void:
	load_map_config(MAP_CONFIG_PATH)
	# 新增：加载对话配置
	load_dialogue_config(DIALOGUE_CONFIG_PATH)
	# 新增：加载升级基数配置
	load_growth_config(GROWTH_CONFIG_PATH)
	# 新增：加载道具配置
	load_item_config(ITEM_CONFIG_PATH)
	# 新增：加载技能配置
	load_skill_config(SKILL_CONFIG_PATH)


func reload() -> void:
	# 你调试时想热重载，就调用这个
	load_all()


# ----------------------------
# 原有地图配置加载逻辑（不变）
# ----------------------------
func load_map_config(path: String) -> void:
	_maps_raw.clear()
	_maps_by_id.clear()

	if not ResourceLoader.exists(path):
		push_warning("[ConfigDB] map config not found: %s" % path)
		return

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[ConfigDB] open failed: %s" % path)
		return

	var text: String = f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("[ConfigDB] json parse failed (null). path=%s" % path)
		return

	if typeof(parsed) != TYPE_ARRAY:
		push_error("[ConfigDB] invalid json root, expected Array: %s" % path)
		return

	_maps_raw = parsed as Array

	# 建索引（容错：没 id / 重复 id / 非字典都跳过）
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


# ----------------------------
# 新增：对话配置加载逻辑（复用地图的加载思路）
# ----------------------------
func load_dialogue_config(path: String) -> void:
	# 清空旧数据
	_dialogues_raw.clear()
	_dialogues_by_id.clear()

	# 检查文件是否存在
	if not ResourceLoader.exists(path):
		push_warning("[ConfigDB] dialogue config not found: %s" % path)
		return

	# 打开并读取文件
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[ConfigDB] open dialogue config failed: %s" % path)
		return

	var text: String = f.get_as_text()
	f.close()

	# 解析JSON（容错）
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("[ConfigDB] dialogue json parse failed (null). path=%s" % path)
		return

	# 校验JSON结构（你的对话JSON根是{"dialogues": [...]}）
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("dialogues"):
		push_error("[ConfigDB] invalid dialogue json root, expected {dialogues: []}: %s" % path)
		return

	# 获取对话数组
	_dialogues_raw = (parsed as Dictionary).get("dialogues", [])
	if typeof(_dialogues_raw) != TYPE_ARRAY:
		push_error("[ConfigDB] dialogue json 'dialogues' is not Array: %s" % path)
		return

	# 构建索引（按id快速查找）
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

	# 打印加载成功日志
	print("[ConfigDB] dialogue loaded. count=%d indexed=%d" % [_dialogues_raw.size(), _dialogues_by_id.size()])


# ----------------------------
# 新增：升级基数配置加载逻辑（适配JSON结构）
# ----------------------------
func load_growth_config(path: String) -> void:
	# 清空旧数据
	_growth_raw.clear()
	_growth_by_id.clear()

	# 检查文件是否存在
	if not ResourceLoader.exists(path):
		push_warning("[ConfigDB] growth config not found: %s" % path)
		return

	# 打开并读取文件
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[ConfigDB] open growth config failed: %s" % path)
		return

	var text: String = f.get_as_text()
	f.close()

	# 解析JSON（容错）
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("[ConfigDB] growth json parse failed (null). path=%s" % path)
		return

	# 校验JSON结构（升级基数JSON根是{"growth_types": {...}}）
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("growth_types"):
		push_error("[ConfigDB] invalid growth json root, expected {growth_types: {}}: %s" % path)
		return

	# 获取成长类型字典
	_growth_raw = (parsed as Dictionary).get("growth_types", {})
	if typeof(_growth_raw) != TYPE_DICTIONARY:
		push_error("[ConfigDB] growth json 'growth_types' is not Dictionary: %s" % path)
		return

	# 构建索引（按成长类型id快速查找）
	for growth_id in _growth_raw:
		var growth_data: Variant = _growth_raw[growth_id]
		# 容错：确保是字典且有id字段
		if typeof(growth_data) != TYPE_DICTIONARY or not (growth_data as Dictionary).has("id"):
			push_warning("[ConfigDB] invalid growth data for id: %s" % str(growth_id))
			continue
		# 用growth_data里的id作为索引（和JSON里的id字段一致）
		var id: String = str((growth_data as Dictionary).get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if _growth_by_id.has(id):
			push_warning("[ConfigDB] duplicated growth id: %s" % id)
			continue
		_growth_by_id[id] = growth_data

	# 打印加载成功日志
	print("[ConfigDB] growth loaded. count=%d indexed=%d" % [_growth_raw.size(), _growth_by_id.size()])


# ----------------------------
# 新增：道具配置加载逻辑（复用对话的加载思路）
# ----------------------------
func load_item_config(path: String) -> void:
	# 清空旧数据
	_items_raw.clear()
	_items_by_id.clear()

	# 检查文件是否存在
	if not ResourceLoader.exists(path):
		push_warning("[ConfigDB] item config not found: %s" % path)
		return

	# 打开并读取文件
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[ConfigDB] open item config failed: %s" % path)
		return

	var text: String = f.get_as_text()
	f.close()

	# 解析JSON（容错）
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("[ConfigDB] item json parse failed (null). path=%s" % path)
		return

	# 校验JSON结构（道具JSON根是{"items": [...]}）
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("items"):
		push_error("[ConfigDB] invalid item json root, expected {items: []}: %s" % path)
		return

	# 获取道具数组
	_items_raw = (parsed as Dictionary).get("items", [])
	if typeof(_items_raw) != TYPE_ARRAY:
		push_error("[ConfigDB] item json 'items' is not Array: %s" % path)
		return

	# 构建索引（按id快速查找）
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

	# 打印加载成功日志
	print("[ConfigDB] item loaded. count=%d indexed=%d" % [_items_raw.size(), _items_by_id.size()])


# ----------------------------
# 新增：技能配置加载逻辑（skills.json 根为 Array）
# ----------------------------
func load_skill_config(path: String) -> void:
	_skills_raw.clear()
	_skills_by_id.clear()

	if not ResourceLoader.exists(path):
		push_warning("[ConfigDB] skill config not found: %s" % path)
		return

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[ConfigDB] open skill config failed: %s" % path)
		return

	var text: String = f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("[ConfigDB] skill json parse failed (null). path=%s" % path)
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


# ----------------------------
# 原有地图查询接口（不变）
# ----------------------------
func has_map(id: String) -> bool:
	return _maps_by_id.has(id)

func get_map_entry(id: String) -> Dictionary:
	if _maps_by_id.has(id):
		return _maps_by_id[id] as Dictionary
	return {}

func get_bg_path(id: String) -> String:
	var d: Dictionary = get_map_entry(id)
	return str(d.get("bg_path", ""))

func get_sub_map_name(id: String) -> String:
	var d: Dictionary = get_map_entry(id)
	return str(d.get("sub_map", d.get("sub_map_name", "")))

func get_chapter(id: String) -> String:
	var d: Dictionary = get_map_entry(id)
	return str(d.get("chapter", ""))

func get_section(id: String) -> String:
	var d: Dictionary = get_map_entry(id)
	return str(d.get("section", ""))

func get_direction(id: String) -> String:
	var d: Dictionary = get_map_entry(id)
	return str(d.get("direction", ""))

func get_difficulty(id: String) -> String:
	var d: Dictionary = get_map_entry(id)
	return str(d.get("difficulty", ""))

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


# ----------------------------
# 新增：对话查询接口（和地图接口风格一致）
# ----------------------------
# 检查对话是否存在
func has_dialogue(id: String) -> bool:
	return _dialogues_by_id.has(id)

# 获取单个对话配置（核心接口）
func get_dialogue_entry(id: String) -> Dictionary:
	if _dialogues_by_id.has(id):
		return _dialogues_by_id[id] as Dictionary
	return {}

# 根据进度查找要触发的对话（自动播放的）
func get_dialogue_by_progress(progress: float) -> Dictionary:
	for item in _dialogues_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		# 只返回自动播放、且触发进度匹配的对话
		if item.get("auto_play", false) and item.get("trigger_progress", -1) == progress:
			return item
	return {}


# ----------------------------
# 新增：升级基数查询接口（和现有接口风格一致）
# ----------------------------
# 检查成长类型是否存在
func has_growth(id: String) -> bool:
	return _growth_by_id.has(id)

# 获取单个成长类型配置（核心接口）
func get_growth_entry(id: String) -> Dictionary:
	if _growth_by_id.has(id):
		return _growth_by_id[id] as Dictionary
	return {}

# 计算指定成长类型+等级+品质的属性值（实用工具接口）
func calculate_growth_stats(growth_id: String, level: int, quality: String = "B") -> Dictionary:
	# 容错1：等级范围1-20
	level = clamp(level, 1, 20)
	# 容错2：品质只认B/A/S，默认B（统一转大写，兼容小写输入）
	quality = quality.strip_edges().to_upper()
	if not quality in ["B", "A", "S"]:
		push_warning("[ConfigDB] invalid quality: %s, use B instead" % quality)
		quality = "B"

	# 获取成长配置
	var growth_data: Dictionary = get_growth_entry(growth_id)
	if growth_data.is_empty():
		push_warning("[ConfigDB] growth id not found: %s" % growth_id)
		return {}

	# 品质系数映射（B×1.0 / A×1.1 / S×1.3）
	var quality_multiplier: Dictionary = {
		"B": 1.0,
		"A": 1.1,
		"S": 1.3
	}
	var multiplier: float = float(quality_multiplier[quality])

	# 最终属性字典
	var stats: Dictionary = {}
	# 遍历6个属性计算
	var attrs: Array[String] = ["hp", "atk", "def", "agi", "acc", "tal"]
	for attr in attrs:
		# 1级基础值
		var level_1: Dictionary = growth_data.get("level_1", {})
		var per_level: Dictionary = growth_data.get("per_level", {})
		var level_20: Dictionary = growth_data.get("level_20", {})

		var base: float = float(level_1.get(attr, 0.0))
		var inc: float = float(per_level.get(attr, 0.0))
		var base_stat: float

		# 20级强制等于目标值（避免浮点误差）
		if level == 20:
			base_stat = float(level_20.get(attr, 0.0))
		else:
			# 基础公式：base + (level-1)*per_level
			base_stat = base + float(level - 1) * inc

		# 乘以品质系数后取整
		stats[attr] = round(base_stat * multiplier)

	return stats


# ----------------------------
# 新增：道具查询接口（和现有接口风格一致）
# ----------------------------
# 检查道具是否存在
func has_item(id: String) -> bool:
	return _items_by_id.has(id)

# 获取单个道具配置（核心接口）
func get_item_entry(id: String) -> Dictionary:
	if _items_by_id.has(id):
		return _items_by_id[id] as Dictionary
	return {}

# 根据类型筛选道具（可选扩展接口）
func query_items(item_type: String = "", sub_type: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _items_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		if item_type != "" and str(d.get("type", "")) != item_type:
			continue
		if sub_type != "" and str(d.get("sub_type", "")) != sub_type:
			continue
		out.append(d)
	return out


# ----------------------------
# 新增：技能查询接口（和现有接口风格一致）
# ----------------------------
func has_skill(id: String) -> bool:
	return _skills_by_id.has(id)

func get_skill_entry(id: String) -> Dictionary:
	if _skills_by_id.has(id):
		return _skills_by_id[id] as Dictionary
	return {}

func get_all_skills() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _skills_raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		out.append(item as Dictionary)
	return out
