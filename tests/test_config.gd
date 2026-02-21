extends Node

@export var sprite_id: String = "mon_ice_wisp"
@export_range(1, 20) var level: int = 10

@export var iv_hp: int = 0
@export var iv_atk: int = 0
@export var iv_def: int = 0
@export var iv_agi: int = 0
@export var iv_acc: int = 0
@export var iv_tal: int = 0

const ELEMENT_ZH: Dictionary = {
	"NRM": "普", "FIR": "火", "WAT": "水", "GRS": "草", "ELE": "电",
	"ROC": "岩", "ICE": "冰", "WND": "风", "FIT": "武", "BUG": "虫",
	"MTL": "金", "SPR": "灵"
}
const ROLE_ZH: Dictionary = {
	"Balanced": "均衡型",
	"PhysicalATK": "攻击型",
	"Skill": "特攻型",
	"Tank": "防御型",
	"Support": "辅助型",
	"SpeedATK": "敏攻型"
}
const QUALITY_ZH: Dictionary = { "B": "B（普通）", "A": "A（稀有）", "S": "S（史诗）" }

func _ready() -> void:
	print("\n========== 配置测试开始 ==========")
	print("[步骤0] 参数：sprite_id=%s level=%d" % [sprite_id, level])

	_test_sprite(sprite_id, level)

	print("========== 配置测试结束 ==========\n")


func _test_sprite(id: String, lv: int) -> void:
	print("[步骤1] 读取精灵：ConfigDb.get_sprite_entry(%s)" % id)
	var sprite: Dictionary = ConfigDb.get_sprite_entry(id)

	if sprite.is_empty():
		push_error("[失败@步骤1] 找不到精灵配置 sprite_id=%s（检查 res://config/sprites.json 是否包含该 id）" % id)
		return

	print("[步骤1] OK：读取到精灵 id=%s" % str(sprite.get("id", "")))

	# ---- role / growth_id ----
	var role: String = str(sprite.get("role", "")).strip_edges()
	print("[步骤2] 读取 role=%s" % role)

	if role.is_empty():
		push_error("[失败@步骤2] 精灵缺少 role 字段 sprite_id=%s" % id)
		return

	var growth_id: String = role
	print("[步骤2] growth_id=%s（当前规则：growth_id=role）" % growth_id)

	# ---- quality ----
	var quality_used: String = str(sprite.get("quality", "B")).strip_edges().to_upper()
	print("[步骤3] quality(sprite)=%s -> quality_used=%s" % [str(sprite.get("quality", "")), quality_used])

	# ---- calculate stats ----
	print("[步骤4] 计算成长：ConfigDb.calculate_growth_stats(growth_id=%s, level=%d, quality=%s)" % [growth_id, lv, quality_used])
	var base_stats: Dictionary = ConfigDb.calculate_growth_stats(growth_id, lv, quality_used)

	if base_stats.is_empty():
		# 这里就是你现在最可能失败的地方：growth_id 对不上 growth 配置的 id
		push_error("[失败@步骤4] calculate_growth_stats 返回空。原因通常是 growth_id=%s 不存在。请检查 config_growth.json 的 growth_types 里是否有 id=%s" % [growth_id, growth_id])
		return

	print("[步骤4] OK：base_stats=%s" % _stats_to_string_zh(base_stats))

	# ---- IV + final ----
	var iv: Dictionary = _get_iv_dict()
	var final_stats: Dictionary = _add_stats(base_stats, iv)
	print("[步骤5] IV=%s" % _stats_to_string_zh(iv))
	print("[步骤5] final_stats=%s" % _stats_to_string_zh(final_stats))

	# ---- elements ----
	var elements_zh: String = _elements_to_zh(sprite.get("elements", []))
	print("[步骤6] elements=%s -> %s" % [str(sprite.get("elements", [])), elements_zh])

	# ---- 输出精灵信息 ----
	var name_zh: String = _pick_zh(sprite, "name_zh", "name", "id")
	var desc_zh: String = _pick_zh(sprite, "desc_zh", "desc", "")
	print("\n--- 精灵信息 ---")
	print("ID：%s" % str(sprite.get("id", "")))
	print("名称：%s" % name_zh)
	print("属性：%s" % elements_zh)
	print("定位：%s（role=%s）" % [_role_to_zh(role), role])
	print("品质：%s" % _quality_to_zh(quality_used))
	print("简介：%s" % desc_zh)
	print("图片资源：%s" % str(sprite.get("assets", {})))

	print("\n--- 属性（等级 %d）---" % lv)
	print("基础属性：%s" % _stats_to_string_zh(base_stats))
	print("天赋加成：%s" % _stats_to_string_zh(iv))
	print("最终属性：%s" % _stats_to_string_zh(final_stats))

	# ---- learnset ----
	print("[步骤7] 读取 learnset 并筛选 <= level")
	var learned: Array[Dictionary] = _get_learned_skills(sprite, lv)
	print("[步骤7] learned_count=%d" % learned.size())

	print("\n--- 已学会技能（等级<=%d）---" % lv)
	if learned.is_empty():
		print("（无）")
		return

	for s in learned:
		var sid: String = str(s.get("skill_id", ""))
		var s_lv: int = int(s.get("level", 0))

		print("[步骤8] 读取技能：ConfigDb.get_skill_entry(%s)" % sid)
		var skill: Dictionary = ConfigDb.get_skill_entry(sid)

		if skill.is_empty():
			print(" - Lv.%d：%s（技能在 skills.json 中不存在）" % [s_lv, sid])
			continue

		var skill_name_zh: String = _pick_zh(skill, "name_zh", "name", "id")
		var elem_code: String = str(skill.get("element", "")).strip_edges().to_upper()
		var elem_zh2: String = _element_code_to_zh(elem_code)

		var cost: Dictionary = skill.get("cost", {})
		var mp_cost: int = int(cost.get("value", 0))
		var acc: Dictionary = skill.get("accuracy", {})
		var acc_base: float = float(acc.get("base", 1.0))

		print(" - Lv.%d：%s（%s） 属性=%s 消耗蓝=%d 命中=%.2f" % [s_lv, skill_name_zh, sid, elem_zh2, mp_cost, acc_base])


# -------- 工具函数 --------

func _pick_zh(d: Dictionary, key_zh: String, key_fallback: String, key_fallback2: String) -> String:
	var v1: String = str(d.get(key_zh, "")).strip_edges()
	if not v1.is_empty():
		return v1
	var v2: String = str(d.get(key_fallback, "")).strip_edges()
	if not v2.is_empty():
		return v2
	return str(d.get(key_fallback2, "")).strip_edges()

func _element_code_to_zh(code: String) -> String:
	var c: String = code.strip_edges().to_upper()
	if ELEMENT_ZH.has(c):
		return str(ELEMENT_ZH[c])
	return c

func _elements_to_zh(v: Variant) -> String:
	if typeof(v) != TYPE_ARRAY:
		return "（无）"
	var arr: Array = v as Array
	if arr.is_empty():
		return "（无）"
	var parts: Array[String] = []
	for item in arr:
		parts.append(_element_code_to_zh(str(item)))
	return "/".join(parts)

func _role_to_zh(role: String) -> String:
	var r: String = role.strip_edges()
	if ROLE_ZH.has(r):
		return str(ROLE_ZH[r])
	return r

func _quality_to_zh(q: String) -> String:
	var s: String = q.strip_edges().to_upper()
	if QUALITY_ZH.has(s):
		return str(QUALITY_ZH[s])
	return s

func _get_iv_dict() -> Dictionary:
	return {
		"hp": clamp(iv_hp, 0, 31),
		"atk": clamp(iv_atk, 0, 31),
		"def": clamp(iv_def, 0, 31),
		"agi": clamp(iv_agi, 0, 31),
		"acc": clamp(iv_acc, 0, 31),
		"tal": clamp(iv_tal, 0, 31)
	}

func _add_stats(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array[String] = ["hp", "atk", "def", "agi", "acc", "tal"]
	for k in keys:
		out[k] = int(a.get(k, 0)) + int(b.get(k, 0))
	return out

func _get_learned_skills(sprite: Dictionary, lv: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var learnset: Variant = sprite.get("learnset", [])
	if typeof(learnset) != TYPE_ARRAY:
		return out

	for item in learnset as Array:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var req_lv: int = int(d.get("level", 999))
		if req_lv <= lv:
			out.append(d)

	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x.get("level", 0)) < int(y.get("level", 0))
	)
	return out

func _stats_to_string_zh(stats: Dictionary) -> String:
	return "生命=%d 攻击=%d 防御=%d 速度=%d 命中=%d 天赋=%d" % [
		int(stats.get("hp", 0)),
		int(stats.get("atk", 0)),
		int(stats.get("def", 0)),
		int(stats.get("agi", 0)),
		int(stats.get("acc", 0)),
		int(stats.get("tal", 0))
	]
