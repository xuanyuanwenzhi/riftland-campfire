extends Node
# 存档管理器：负责“生成存档数据 + 写入/读取文件”
# 注意：不要写 class_name SaveManager（你之前遇到过命名冲突问题）

const SAVE_DIR: String = "user://data/saves"
const SCHEMA_VERSION: int = 1

func _ensure_save_dir() -> void:
	var err: int = DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	if err != OK:
		push_error("Create save dir failed: %s (err=%d)" % [SAVE_DIR, err])

func _gen_save_id_8() -> String:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var n: int = rng.randi_range(0, 99_999_999)
	return "%08d" % n

func _save_path(save_id: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, save_id]

# 生成一份“新存档字典”
func create_new_save(player_name: String) -> Dictionary:
	_ensure_save_dir()

	var now: int = int(Time.get_unix_time_from_system())
	var save_id: String = _gen_save_id_8()
	var tries: int = 0
	while FileAccess.file_exists(_save_path(save_id)) and tries < 20:
		save_id = _gen_save_id_8()
		tries += 1

	return {
		"account": {
			"player_name": player_name,
			"save_id": save_id,
			"created_at": now,
			"updated_at": now,
			"schema_version": SCHEMA_VERSION,
			"playtime_sec": 0
		},
		"game": {
			"adventure_level": 1,
			"adventure_exp": 0,
			"main_story_progress": 0,
			"coin": 0,
			"diamond": 0
		},
		"party": {
			"slots": [null, null, null, null, null, null]
		},
		"monsters": {},
		"bag": [],
		"warehouse": {"box_uids": []},
		"camp": {"facilities": []}
	}

# 写入存档到 json 文件，返回写入路径（方便你 print）
func write_save(save_data: Dictionary) -> String:
	_ensure_save_dir()

	# 显式拿到 account 字典（如果不是字典就跳过）
	if save_data.has("account") and typeof(save_data["account"]) == TYPE_DICTIONARY:
		var account: Dictionary = save_data["account"] as Dictionary
		account["updated_at"] = int(Time.get_unix_time_from_system())
		save_data["account"] = account

	var save_id: String = ""
	if save_data.has("account") and typeof(save_data["account"]) == TYPE_DICTIONARY:
		var acc2: Dictionary = save_data["account"] as Dictionary
		save_id = str(acc2.get("save_id", ""))

	if save_id == "":
		push_error("save_data.account.save_id missing")
		return ""

	var path: String = _save_path(save_id)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Open file failed: %s" % path)
		return ""

	var json_text: String = JSON.stringify(save_data, "\t")
	f.store_string(json_text)
	f.close()
	return path

# 读取单个存档
func read_save(save_id: String) -> Dictionary:
	var path: String = _save_path(save_id)
	if not FileAccess.file_exists(path):
		return {}

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}

	var parsed_v: Variant = JSON.parse_string(f.get_as_text())
	f.close()

	if typeof(parsed_v) == TYPE_DICTIONARY:
		return parsed_v as Dictionary
	return {}

# 列出所有存档（按 updated_at 倒序）
func list_saves() -> Array[Dictionary]:
	_ensure_save_dir()

	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return []

	var results: Array[Dictionary] = []
	dir.list_dir_begin()

	while true:
		var file_name: String = dir.get_next()
		if file_name == "":
			break
		if dir.current_is_dir():
			continue
		if not file_name.ends_with(".json"):
			continue

		var full_path: String = "%s/%s" % [SAVE_DIR, file_name]
		var f: FileAccess = FileAccess.open(full_path, FileAccess.READ)
		if f == null:
			continue

		var parsed_v: Variant = JSON.parse_string(f.get_as_text())
		f.close()

		if typeof(parsed_v) != TYPE_DICTIONARY:
			continue

		var parsed: Dictionary = parsed_v as Dictionary

		# 兜底：确保 account 是 Dictionary
		var acc: Dictionary
		if parsed.has("account") and typeof(parsed["account"]) == TYPE_DICTIONARY:
			acc = parsed["account"] as Dictionary
		else:
			acc = {}
			parsed["account"] = acc

		# 兜底：从文件名补 save_id
		if not acc.has("save_id"):
			acc["save_id"] = file_name.replace(".json", "")

		parsed["account"] = acc
		results.append(parsed)

	dir.list_dir_end()

	results.sort_custom(Callable(self, "_save_sorter"))
	return results

# 排序比较函数：updated_at 越大越靠前
func _save_sorter(a: Dictionary, b: Dictionary) -> bool:
	var aa: Dictionary
	if a.has("account") and typeof(a["account"]) == TYPE_DICTIONARY:
		aa = a["account"] as Dictionary
	else:
		aa = {}

	var bb: Dictionary
	if b.has("account") and typeof(b["account"]) == TYPE_DICTIONARY:
		bb = b["account"] as Dictionary
	else:
		bb = {}

	var ua: int = int(aa.get("updated_at", aa.get("created_at", 0)))
	var ub: int = int(bb.get("updated_at", bb.get("created_at", 0)))
	return ua > ub
