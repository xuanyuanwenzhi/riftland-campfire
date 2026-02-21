extends Control

# ============================================================
# 节点引用（按你最新节点树）
# ============================================================
@onready var ally_grid: GridContainer = $RootVBox/TopMargin/TopArea/AllySide/AllyGrid
@onready var enemy_grid: GridContainer = $RootVBox/TopMargin/TopArea/EnemySide/EnemyGrid

# --- Bottom Panel (Selected Unit Info) ---
@onready var btn_attack: TextureButton = $BottomArea/PanelRoot/Overlay/BtnAttack
@onready var btn_wait: TextureButton = $BottomArea/PanelRoot/Overlay/BtnWait
@onready var btn_skill1: TextureButton = $BottomArea/PanelRoot/Overlay/BtnSkill1
@onready var btn_skill2: TextureButton = $BottomArea/PanelRoot/Overlay/BtnSkill2

@onready var name_label: Label = $BottomArea/PanelRoot/Overlay/NameLabel
@onready var level_label: Label = $BottomArea/PanelRoot/Overlay/LevelLabel
@onready var hp_bar: TextureProgressBar = $BottomArea/PanelRoot/Overlay/HPBar
@onready var mp_bar: TextureProgressBar = $BottomArea/PanelRoot/Overlay/MPBar

@onready var avatar: TextureRect = $BottomArea/PanelRoot/Overlay/Avatar
@onready var elem1: TextureRect = $BottomArea/PanelRoot/Overlay/Elem1
@onready var elem2: TextureRect = $BottomArea/PanelRoot/Overlay/Elem2

# --- Global Panel (Commander Buttons + Expand List) ---
@onready var expand_area: Control = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/ExpandArea
@onready var main_column: VBoxContainer = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/MainColumn

@onready var btn_retreat: BaseButton = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/MainColumn/BtnRetreat
@onready var btn_catch: BaseButton = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/MainColumn/BtnCatch
@onready var btn_item: BaseButton = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/MainColumn/BtnItem
@onready var btn_all_attack: BaseButton = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/MainColumn/BtnAllAttack
@onready var btn_start_turn: BaseButton = $RootVBox/TopMargin/TopArea/GlobalPanel/GlobalRoot/MainColumn/BtnStartTurn

# Autoload ConfigDb（你已经做了）
@onready var config_db: Node = get_node_or_null("/root/ConfigDb")

# ============================================================
# 准备阶段待机（skew/offset）开关
# - 依赖 UnitSlotUI.gd 提供 set_idle_enabled / set_idle_phase 接口
# ============================================================
@export var prepare_idle_enabled: bool = true

# ============================================================
# 常量 / 规则
# ============================================================
const LOG_PREFIX := ""
const NORMAL_ATTACK_MP_GAIN: int = 10
const NORMAL_ATTACK_BASE_DAMAGE: int = 25
const SKILL_FAIL_FALLBACK_TO_ATTACK := true
const FRONT_X_ORDER: Array[int] = [-1, 0, 1]

# Debug：显示/隐藏追踪（你要的“谁显示谁没显示”）
const DEBUG_UI_SYNC := true

# ============================================================
# 状态
# ============================================================
var selected_slot: Node = null
var selected_is_ally: bool = false

# 指令缓存：key=slot.name，value={type:"attack"/"wait"/"skill", skill_slot:1/2}
var action_cache: Dictionary = {}

# slot_bindings[slot_name] = {
#   sprite_id, level, hp, hp_max, mp, mp_max,
#   speed_stage, status: { stun_turns, freeze_turns }, exhausted: bool,
#   shield, shield_turns
# }
var slot_bindings: Dictionary = {}

# GlobalPanel 模式：NONE / CAPTURE / ITEM
enum UIMode { NONE, CAPTURE, ITEM }
var ui_mode: int = UIMode.NONE

# ExpandArea 动态列表容器（自动探测）
var _expand_list_root: VBoxContainer = null


# ============================================================
# 生命周期
# ============================================================
func _ready() -> void:
	_log("========== BattleScene Ready ==========")

	_expand_list_root = _find_expand_list_root(expand_area)
	if _expand_list_root == null:
		_log("[警告] ExpandArea 下找不到 VBoxContainer 用来生成列表（不会崩，但不会显示列表）")

	_connect_grid_slots(ally_grid, true)
	_connect_grid_slots(enemy_grid, false)

	_bind_bottom_buttons()

	_bind_global_buttons()
	_set_ui_mode(UIMode.NONE)

	_init_test_bindings()

	# 关键：一次性同步 18 个槽位（是否有单位 + HP/MP + 立绘）
	_sync_all_slots_presence_and_bars()

	# 准备阶段：开待机（skew/offset）
	_set_prepare_idle(true)

	_clear_bottom_panel()

	_log("========== Ready Done ==========")


# ============================================================
# 准备阶段待机控制（只控制我方；敌方如需也可扩展）
# ============================================================
func _set_prepare_idle(enabled: bool) -> void:
	if not prepare_idle_enabled:
		enabled = false

	# 我方：开/关待机，并给不同相位避免全体同步
	for c in ally_grid.get_children():
		if c == null:
			continue
		if c.has_method("set_idle_enabled"):
			c.call("set_idle_enabled", enabled)

		if enabled and c.has_method("set_idle_phase"):
			var h := int(hash(c.name) & 1023)
			var ph := (float(h) / 1024.0) * TAU
			c.call("set_idle_phase", ph)

	# 如你想敌方也待机，取消注释：
	# for c2 in enemy_grid.get_children():
	# 	if c2 == null:
	# 		continue
	# 	if c2.has_method("set_idle_enabled"):
	# 		c2.call("set_idle_enabled", enabled)


# ============================================================
# 连接 Slot
# ============================================================
func _connect_grid_slots(grid: GridContainer, is_ally: bool) -> void:
	if grid == null:
		_log("[错误] grid=null，无法连接 slot")
		return

	for c in grid.get_children():
		if c == null:
			continue

		c.set_meta("is_ally", is_ally)

		# 敌方默认隐藏 MP
		if not is_ally:
			if c.has_method("set_show_mp"):
				c.call("set_show_mp", false)

		if c.has_signal("slot_clicked"):
			if not c.slot_clicked.is_connected(_on_slot_clicked):
				c.slot_clicked.connect(_on_slot_clicked)


func _on_slot_clicked(slot_node: Node) -> void:
	_select_slot(slot_node)


# ============================================================
# 选中逻辑（唯一高亮）
# ============================================================
func _select_slot(slot_node: Node) -> void:
	if selected_slot != null and is_instance_valid(selected_slot) and selected_slot != slot_node:
		if selected_slot.has_method("set_selected"):
			selected_slot.call("set_selected", false)

	selected_slot = slot_node
	selected_is_ally = bool(slot_node.get_meta("is_ally", false))

	if slot_node.has_method("set_selected"):
		slot_node.call("set_selected", true)

	_log("[选中] slot=%s is_ally=%s" % [slot_node.name, str(selected_is_ally)])

	_update_bottom_panel(slot_node)


# ============================================================
# 底部按钮绑定（Attack / Wait / Skill1 / Skill2）
# ============================================================
func _bind_bottom_buttons() -> void:
	if btn_attack != null and not btn_attack.pressed.is_connected(_on_btn_attack):
		btn_attack.pressed.connect(_on_btn_attack)
	if btn_wait != null and not btn_wait.pressed.is_connected(_on_btn_wait):
		btn_wait.pressed.connect(_on_btn_wait)
	if btn_skill1 != null and not btn_skill1.pressed.is_connected(_on_btn_skill1):
		btn_skill1.pressed.connect(_on_btn_skill1)
	if btn_skill2 != null and not btn_skill2.pressed.is_connected(_on_btn_skill2):
		btn_skill2.pressed.connect(_on_btn_skill2)


func _on_btn_attack() -> void:
	_set_action_for_selected("attack", 0, "ATTACK")


func _on_btn_wait() -> void:
	_set_action_for_selected("wait", 0, "WAIT")


func _on_btn_skill1() -> void:
	_set_action_for_selected("skill", 1, "SKILL1")


func _on_btn_skill2() -> void:
	_set_action_for_selected("skill", 2, "SKILL2")


# ============================================================
# 写入指令 + 更新 IntentTag
# ============================================================
func _set_action_for_selected(action_type: String, skill_slot: int, intent_text: String) -> void:
	if selected_slot == null or not is_instance_valid(selected_slot):
		_log("[按钮] 无选中目标，忽略：%s" % intent_text)
		return

	if not selected_is_ally:
		_log("[按钮] 当前选中的是敌方 slot=%s，暂不写指令（捕捉模式才会用）" % selected_slot.name)
		return

	var key: String = selected_slot.name
	var payload: Dictionary = {"type": action_type}
	if action_type == "skill":
		payload["skill_slot"] = skill_slot

	action_cache[key] = payload
	_log("[写指令] %s -> %s" % [key, str(payload)])

	_set_slot_intent_text(selected_slot, intent_text)
	_print_action_cache()


func _set_slot_intent_text(slot_node: Node, text: String) -> void:
	if slot_node.has_method("set_intent_text"):
		slot_node.call("set_intent_text", text)
		return

	var tag_node: Node = slot_node.get_node_or_null("IntentTag")
	if tag_node is Label:
		(tag_node as Label).text = text
		(tag_node as Label).visible = true
		return

	_log("[警告] slot=%s 找不到 IntentTag（也没有 set_intent_text）" % slot_node.name)


func _print_action_cache() -> void:
	_log("---- action_cache ----")
	for k in action_cache.keys():
		_log(" %s : %s" % [str(k), str(action_cache[k])])
	_log("----------------------")


# ============================================================
# GlobalPanel：主角按钮 + ExpandArea 展开/关闭 + 动态列表
# ============================================================
func _bind_global_buttons() -> void:
	if btn_retreat != null and not btn_retreat.pressed.is_connected(_on_btn_retreat):
		btn_retreat.pressed.connect(_on_btn_retreat)

	if btn_catch != null and not btn_catch.pressed.is_connected(_on_btn_catch):
		btn_catch.pressed.connect(_on_btn_catch)

	if btn_item != null and not btn_item.pressed.is_connected(_on_btn_item):
		btn_item.pressed.connect(_on_btn_item)

	if btn_all_attack != null and not btn_all_attack.pressed.is_connected(_on_btn_all_attack):
		btn_all_attack.pressed.connect(_on_btn_all_attack)

	if btn_start_turn != null and not btn_start_turn.pressed.is_connected(_on_btn_start_turn):
		btn_start_turn.pressed.connect(_on_btn_start_turn)


func _on_btn_retreat() -> void:
	_log("[全局按钮] RETREAT（先只打印：你后续要做确认 + 结算）")


func _on_btn_catch() -> void:
	if ui_mode == UIMode.CAPTURE:
		_set_ui_mode(UIMode.NONE)
	else:
		_set_ui_mode(UIMode.CAPTURE)


func _on_btn_item() -> void:
	if ui_mode == UIMode.ITEM:
		_set_ui_mode(UIMode.NONE)
	else:
		_set_ui_mode(UIMode.ITEM)


func _on_btn_all_attack() -> void:
	_log("[全局按钮] ALL ATTACK：把所有我方单位动作改为 attack（演示版：只处理已绑定我方槽位）")

	for slot_name in slot_bindings.keys():
		var s: String = str(slot_name)
		if not s.begins_with("Slot_A_"):
			continue
		action_cache[s] = {"type": "attack"}

		var slot_node: Node = ally_grid.get_node_or_null(s)
		if slot_node != null:
			_set_slot_intent_text(slot_node, "ATTACK")

	_print_action_cache()

	_log("[全局按钮] ALL ATTACK -> AUTO START TURN")
	_start_turn()


func _on_btn_start_turn() -> void:
	_log("[全局按钮] START TURN")
	_start_turn()


func _set_ui_mode(m: int) -> void:
	ui_mode = m
	if expand_area != null:
		expand_area.visible = (ui_mode != UIMode.NONE)

	match ui_mode:
		UIMode.NONE:
			_log("[UI] mode=NONE -> close ExpandArea")
			_clear_expand_list()
		UIMode.CAPTURE:
			_log("[UI] mode=CAPTURE -> open list (capture items)")
			_build_capture_list()
		UIMode.ITEM:
			_log("[UI] mode=ITEM -> open list (battle items)")
			_build_battle_item_list()


func _build_capture_list() -> void:
	_clear_expand_list()
	if _expand_list_root == null:
		return
	if config_db == null or not config_db.has_method("query_items"):
		_log("[警告] ConfigDb.query_items 不存在，无法生成捕捉列表")
		return

	var items: Array = config_db.call("query_items", "", "capture", true, null)
	_log("[UI] 捕捉列表 items=%d" % items.size())
	for d in items:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		_add_expand_button_for_item(d as Dictionary, "CAPTURE")


func _build_battle_item_list() -> void:
	_clear_expand_list()
	if _expand_list_root == null:
		return
	if config_db == null or not config_db.has_method("query_items"):
		_log("[警告] ConfigDb.query_items 不存在，无法生成道具列表")
		return

	var items: Array = config_db.call("query_items", "", "", true, null)
	var filtered: Array = []
	for d in items:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var dd: Dictionary = d as Dictionary
		if str(dd.get("sub_type", "")) == "capture":
			continue
		filtered.append(dd)

	_log("[UI] 道具列表 items=%d" % filtered.size())
	for dd in filtered:
		_add_expand_button_for_item(dd, "ITEM")


func _add_expand_button_for_item(item: Dictionary, kind: String) -> void:
	var item_id: String = str(item.get("id", ""))
	var name_cn: String = str(item.get("name_cn", item_id))

	var b := Button.new()
	b.text = "%s  (%s)" % [name_cn, item_id]
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expand_list_root.add_child(b)

	b.pressed.connect(func() -> void:
		if kind == "CAPTURE":
			_log("[捕捉] 选择=%s（接下来请点敌方目标）" % item_id)
			set_meta("current_capture_item_id", item_id)
		else:
			_log("[道具] 选择=%s（接下来请点我方目标）" % item_id)
			set_meta("current_item_id", item_id)
	)


func _clear_expand_list() -> void:
	if _expand_list_root == null:
		return
	for c in _expand_list_root.get_children():
		c.queue_free()


func _find_expand_list_root(root: Control) -> VBoxContainer:
	if root == null:
		return null

	var candidates := ["ListRoot", "ListVBox", "Content", "VBoxContainer"]
	for n in candidates:
		var node := root.get_node_or_null(n)
		if node is VBoxContainer:
			return node as VBoxContainer

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			if ch is VBoxContainer:
				return ch as VBoxContainer
			stack.append(ch)
	return null


# ============================================================
# Start Turn：结算演示（速度排序 + 默认选敌 + 状态处理）
# ============================================================
func _start_turn() -> void:
	# 战斗/结算阶段：关闭准备待机，避免与战斗动画冲突
	_set_prepare_idle(false)

	_log("========== TURN RESOLVE START ==========")

	_tick_shield_turns()

	var actors: Array[Dictionary] = _build_actor_list()

	for i in range(actors.size()):
		var d: Dictionary = actors[i]
		d["tie"] = randi()
		actors[i] = d

	actors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a.get("speed", 0.0))
		var sb: float = float(b.get("speed", 0.0))
		if sa == sb:
			return int(a.get("tie", 0)) < int(b.get("tie", 0))
		return sa > sb
	)

	_log("[结算] actors=%d（按速度排序）" % actors.size())
	for a in actors:
		_log(" - %s speed=%.2f hp=%d" % [str(a.get("slot", "")), float(a.get("speed", 0.0)), int(a.get("hp", 0))])

	for a in actors:
		var slot_name: String = str(a.get("slot", ""))
		if not slot_bindings.has(slot_name):
			continue

		var unit: Dictionary = slot_bindings[slot_name] as Dictionary

		if int(unit.get("hp", 0)) <= 0 or bool(unit.get("exhausted", false)):
			_log("[跳过] %s 已力竭/死亡" % slot_name)
			_refresh_slot_ui(slot_name)
			continue

		var status0: Dictionary = unit.get("status", {}) if typeof(unit.get("status", {})) == TYPE_DICTIONARY else {}
		if int(status0.get("immunity_turns", 0)) > 0:
			status0["immunity_turns"] = int(status0.get("immunity_turns", 0)) - 1
			unit["status"] = status0
			slot_bindings[slot_name] = unit

		var status: Dictionary = unit.get("status", {}) if typeof(unit.get("status", {})) == TYPE_DICTIONARY else {}

		var stun_turns: int = int(status.get("stun_turns", 0))
		if stun_turns > 0:
			status["stun_turns"] = stun_turns - 1
			unit["status"] = status
			slot_bindings[slot_name] = unit
			_log("[跳过] %s 眩晕中（剩余=%d）" % [slot_name, int(status["stun_turns"])])
			_refresh_slot_ui(slot_name)
			continue

		var freeze_turns: int = int(status.get("freeze_turns", 0))
		if freeze_turns > 0:
			status["freeze_turns"] = freeze_turns - 1
			unit["status"] = status
			slot_bindings[slot_name] = unit
			_log("[跳过] %s 冰冻中（剩余=%d）" % [slot_name, int(status["freeze_turns"])])
			_refresh_slot_ui(slot_name)
			continue

		var action: Dictionary = action_cache.get(slot_name, {"type": "wait"}) as Dictionary
		var action_type: String = str(action.get("type", "wait"))

		match action_type:
			"wait":
				_log("[行动] %s WAIT" % slot_name)
			"attack":
				_resolve_attack(slot_name)
			"skill":
				var idx: int = int(action.get("skill_slot", 1))
				_resolve_skill(slot_name, idx)
			_:
				_log("[警告] %s action_type=%s 未知，视为 WAIT" % [slot_name, action_type])

		_refresh_slot_ui(slot_name)

	_log("========== TURN RESOLVE END ==========")

	_sync_all_slots_presence_and_bars()

	# 结算结束回到“准备阶段”（继续选指令）：重新开启待机
	_set_prepare_idle(true)


func _build_actor_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot_name in slot_bindings.keys():
		var s: String = str(slot_name)
		if not s.begins_with("Slot_A_"):
			continue
		var unit: Dictionary = slot_bindings[s] as Dictionary
		var hp: int = int(unit.get("hp", 0))
		if hp <= 0:
			continue
		var speed: float = _calc_unit_speed(unit)
		out.append({"slot": s, "hp": hp, "speed": speed})
	return out


func _calc_unit_speed(unit: Dictionary) -> float:
	var agi: float = 0.0
	if unit.has("stats") and typeof(unit.get("stats")) == TYPE_DICTIONARY:
		agi = float((unit.get("stats") as Dictionary).get("agi", 0))
	else:
		agi = float(unit.get("agi", 0))

	var stage: int = int(unit.get("speed_stage", 0))
	var mul: float = 1.0 + 0.2 * float(stage)
	return agi * mul


# ============================================================
# 默认选敌规则
# ============================================================
func _pick_default_enemy_target(attacker_slot_name: String) -> String:
	var a := _parse_slot_name(attacker_slot_name)
	if a.is_empty():
		return ""
	var ay: int = int(a.get("y", 0))

	var t: String = _find_enemy_in_row(ay)
	if t != "":
		return t

	var t2 := _find_enemy_in_row(ay + 1)
	if t2 != "":
		return t2
	var t3 := _find_enemy_in_row(ay - 1)
	if t3 != "":
		return t3

	return ""


func _find_enemy_in_row(y: int) -> String:
	for x in FRONT_X_ORDER:
		var slot_name: String = "Slot_E_%d_%d" % [x, y]
		if slot_bindings.has(slot_name):
			var u: Dictionary = slot_bindings[slot_name] as Dictionary
			if int(u.get("hp", 0)) > 0 and not bool(u.get("exhausted", false)):
				return slot_name
	return ""


func _parse_slot_name(slot_name: String) -> Dictionary:
	var parts: PackedStringArray = slot_name.split("_")
	if parts.size() < 4:
		return {}
	var side: String = parts[1]
	var x: int = int(parts[2])
	var y: int = int(parts[3])
	return {"side": side, "x": x, "y": y}


# ============================================================
# 普攻
# ============================================================
func _resolve_attack(attacker_slot_name: String) -> void:
	var target: String = _pick_default_enemy_target(attacker_slot_name)
	if target.is_empty():
		_log("[行动] %s ATTACK：无可攻击目标" % attacker_slot_name)
		return

	_log("[行动] %s ATTACK -> %s" % [attacker_slot_name, target])

	var dmg: int = NORMAL_ATTACK_BASE_DAMAGE
	_apply_damage(attacker_slot_name, target, dmg)
	_gain_mp(attacker_slot_name, NORMAL_ATTACK_MP_GAIN)


# ============================================================
# 技能（按 skills.json targeting/effects 执行）
# ============================================================
func _resolve_skill(attacker_slot_name: String, skill_index: int) -> void:
	var unit: Dictionary = slot_bindings.get(attacker_slot_name, {}) as Dictionary
	var sprite_id: String = str(unit.get("sprite_id", ""))

	if sprite_id.is_empty():
		_log("[技能] %s 无 sprite_id，无法放技能，改为普攻" % attacker_slot_name)
		if SKILL_FAIL_FALLBACK_TO_ATTACK:
			_resolve_attack(attacker_slot_name)
		return

	var skill_id: String = _pick_skill_id_for_unit(sprite_id, int(unit.get("level", 1)), skill_index)
	if skill_id.is_empty():
		_log("[技能] %s skill_slot=%d 没找到可用技能，改为普攻" % [attacker_slot_name, skill_index])
		if SKILL_FAIL_FALLBACK_TO_ATTACK:
			_resolve_attack(attacker_slot_name)
		return

	if config_db == null or not config_db.has_method("get_skill_entry"):
		_log("[技能] ConfigDb.get_skill_entry 不存在，无法读取技能=%s，改为普攻" % skill_id)
		if SKILL_FAIL_FALLBACK_TO_ATTACK:
			_resolve_attack(attacker_slot_name)
		return

	var skill_v: Variant = config_db.call("get_skill_entry", skill_id)
	var skill: Dictionary = skill_v as Dictionary
	if skill.is_empty():
		_log("[技能] skills.json 缺少技能=%s，改为普攻" % skill_id)
		if SKILL_FAIL_FALLBACK_TO_ATTACK:
			_resolve_attack(attacker_slot_name)
		return

	var cost_mp: int = _get_skill_cost_mp(skill)
	var cur_mp: int = int(unit.get("mp", 0))
	if cur_mp < cost_mp:
		_log("[技能] %s MP不足 %d/%d，改为普攻" % [attacker_slot_name, cur_mp, cost_mp])
		if SKILL_FAIL_FALLBACK_TO_ATTACK:
			_resolve_attack(attacker_slot_name)
		return

	unit["mp"] = cur_mp - cost_mp
	slot_bindings[attacker_slot_name] = unit
	_refresh_slot_ui(attacker_slot_name)

	var skill_name: String = str(skill.get("name", skill_id))
	_log("[行动] %s SKILL%d -> %s(%s) cost_mp=%d" % [attacker_slot_name, skill_index, skill_name, skill_id, cost_mp])

	var targets: Array[String] = _pick_targets_by_skill_targeting(attacker_slot_name, skill)
	if targets.is_empty():
		_log("[技能] %s 无可选目标（技能=%s）" % [attacker_slot_name, skill_id])
		return

	_apply_skill_effects(attacker_slot_name, targets, skill)


func _pick_skill_id_for_unit(sprite_id: String, level: int, skill_index: int) -> String:
	if config_db == null or not config_db.has_method("get_sprite_entry"):
		return ""

	var sprite_v: Variant = config_db.call("get_sprite_entry", sprite_id)
	var sprite: Dictionary = sprite_v as Dictionary
	if sprite.is_empty():
		return ""

	var learnset_v: Variant = sprite.get("learnset", [])
	if typeof(learnset_v) != TYPE_ARRAY:
		return ""

	var learnset: Array = learnset_v as Array
	var learned: Array[Dictionary] = []

	for it in learnset:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = it as Dictionary
		if int(d.get("level", 999)) <= level:
			learned.append(d)

	learned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("level", 0)) < int(b.get("level", 0))
	)

	var skills: Array[String] = []
	for d in learned:
		var sid: String = str(d.get("skill_id", ""))
		if sid == "atk_basic":
			continue
		if not sid.is_empty():
			skills.append(sid)

	var idx := skill_index - 1
	if idx < 0 or idx >= skills.size():
		return ""
	return skills[idx]


func _get_skill_cost_mp(skill: Dictionary) -> int:
	if skill.has("mp_cost"):
		return int(skill.get("mp_cost", 0))

	var cost_v: Variant = skill.get("cost", {})
	if typeof(cost_v) == TYPE_DICTIONARY:
		var cost: Dictionary = cost_v as Dictionary
		return int(cost.get("value", 0))

	return 0


# ============================================================
# 技能：按 effects 数组执行（支持多目标 + offsets）
# ============================================================
func _apply_skill_effects(attacker_slot_name: String, base_targets: Array[String], skill: Dictionary) -> void:
	var skill_id: String = str(skill.get("id", ""))
	var effects_v: Variant = skill.get("effects", null)
	if effects_v == null or typeof(effects_v) != TYPE_ARRAY:
		_log("[技能解析] skill=%s 缺少 effects 数组，不生效但不崩" % skill_id)
		return

	var effects: Array = effects_v as Array
	for e in effects:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		_apply_one_effect(attacker_slot_name, base_targets, e as Dictionary, skill)


func _apply_one_effect(attacker_slot_name: String, base_targets: Array[String], eff: Dictionary, skill: Dictionary) -> void:
	var et: String = str(eff.get("type", ""))
	var chance: float = float(eff.get("chance", 1.0))
	var roll_per_target: bool = bool(eff.get("roll_per_target", true))

	var params: Dictionary = {}
	var p_v: Variant = eff.get("params", null)
	if p_v != null and typeof(p_v) == TYPE_DICTIONARY:
		params = p_v as Dictionary

	var targets: Array[String] = _expand_targets_by_override(attacker_slot_name, base_targets, eff)
	if targets.is_empty():
		return

	if not roll_per_target:
		if randf() > chance:
			return

	match et:
		"damage":
			var power: int = int(params.get("power", 1))
			var dmg: int = max(1, power * 10)
			for t in targets:
				if roll_per_target and randf() > chance:
					continue
				_apply_damage(attacker_slot_name, t, dmg)

		"heal":
			var heal: int = int(params.get("value", 0))
			if heal <= 0:
				heal = 20
			for t2 in targets:
				if roll_per_target and randf() > chance:
					continue
				_apply_heal(t2, heal)

		"restore_resource":
			var res: String = str(params.get("resource", "mp"))
			if res != "mp":
				return
			var val: int = int(params.get("value", 0))
			if val <= 0:
				val = 10
			for t3 in targets:
				if roll_per_target and randf() > chance:
					continue
				_gain_mp(t3, val)

		"apply_status":
			var sid: String = str(params.get("status_id", ""))
			var dur: int = int(params.get("duration_turns", 1))
			for t4 in targets:
				if roll_per_target and randf() > chance:
					continue
				_apply_status_id(t4, sid, dur)

		"cleanse":
			for t5 in targets:
				if roll_per_target and randf() > chance:
					continue
				_cleanse_status(t5)

		"grant_immunity":
			var dur2: int = int(params.get("duration_turns", 1))
			for t6 in targets:
				if roll_per_target and randf() > chance:
					continue
				_set_immunity_turns(t6, dur2)

		"shield":
			var v: int = int(params.get("value", 0))
			if v <= 0:
				v = 30
			var dur3: int = int(params.get("duration_turns", 2))
			for t7 in targets:
				if roll_per_target and randf() > chance:
					continue
				_add_shield(t7, v, dur3)

		_:
			_log("[技能解析] 未支持 effect.type=%s（skill=%s）" % [et, str(skill.get("id",""))])


# ============================================================
# skills.json targeting 解析：team/pattern/pick/query
# ============================================================
func _pick_targets_by_skill_targeting(attacker_slot_name: String, skill: Dictionary) -> Array[String]:
	var out: Array[String] = []

	var targeting_v: Variant = skill.get("targeting", null)
	if targeting_v == null or typeof(targeting_v) != TYPE_DICTIONARY:
		var t0: String = _pick_default_enemy_target(attacker_slot_name)
		if not t0.is_empty():
			out.append(t0)
		return out

	var targeting: Dictionary = targeting_v as Dictionary
	var team: String = str(targeting.get("team", "enemy"))
	var pattern: String = str(targeting.get("pattern", "single"))
	var pick: String = str(targeting.get("pick", "first_by_priority"))

	if team == "self" or pattern == "self":
		out.append(attacker_slot_name)
		return out

	if pattern == "all":
		return _collect_team_all(attacker_slot_name, team)

	if pattern == "front_row":
		return _collect_team_front_row(attacker_slot_name, team)

	if pick == "by_query":
		var q_v: Variant = targeting.get("query", null)
		if q_v != null and typeof(q_v) == TYPE_DICTIONARY:
			var q: Dictionary = q_v as Dictionary
			var sort_key: String = str(q.get("sort", ""))
			if sort_key == "lowest_hp_pct":
				var include_self: bool = bool(q.get("include_self", true))
				var t1: String = _pick_lowest_hp_pct(attacker_slot_name, team, include_self)
				if not t1.is_empty():
					out.append(t1)
				return out

	var t: String = ""
	if team == "enemy":
		t = _pick_default_enemy_target(attacker_slot_name)
	elif team == "ally":
		t = _pick_default_ally_target(attacker_slot_name)
	else:
		t = _pick_default_enemy_target(attacker_slot_name)

	if not t.is_empty():
		out.append(t)
	return out


func _collect_team_all(attacker_slot_name: String, team: String) -> Array[String]:
	var out: Array[String] = []
	var want_enemy: bool = (team == "enemy")
	var want_ally: bool = (team == "ally")

	var a_side: String = "A"
	var p := _parse_slot_name(attacker_slot_name)
	if not p.is_empty():
		a_side = str(p.get("side", "A"))

	for k in slot_bindings.keys():
		var sn: String = str(k)
		var u: Dictionary = slot_bindings[sn] as Dictionary
		if int(u.get("hp", 0)) <= 0 or bool(u.get("exhausted", false)):
			continue

		var is_enemy: bool = false
		if a_side == "A":
			is_enemy = sn.begins_with("Slot_E_")
		else:
			is_enemy = sn.begins_with("Slot_A_")

		if want_enemy and is_enemy:
			out.append(sn)
		elif want_ally and (not is_enemy):
			out.append(sn)

	return out


func _collect_team_front_row(attacker_slot_name: String, team: String) -> Array[String]:
	var out: Array[String] = []
	var want_enemy: bool = (team == "enemy")
	var want_ally: bool = (team == "ally")

	var a_side: String = "A"
	var p := _parse_slot_name(attacker_slot_name)
	if not p.is_empty():
		a_side = str(p.get("side", "A"))

	for y in [-1, 0, 1]:
		var sn_enemy: String = "Slot_E_-1_%d" % y
		var sn_ally: String = "Slot_A_-1_%d" % y

		if a_side == "A":
			if want_enemy and slot_bindings.has(sn_enemy):
				var u1: Dictionary = slot_bindings[sn_enemy] as Dictionary
				if int(u1.get("hp", 0)) > 0 and not bool(u1.get("exhausted", false)):
					out.append(sn_enemy)
			if want_ally and slot_bindings.has(sn_ally):
				var u2: Dictionary = slot_bindings[sn_ally] as Dictionary
				if int(u2.get("hp", 0)) > 0 and not bool(u2.get("exhausted", false)):
					out.append(sn_ally)
		else:
			if want_enemy and slot_bindings.has(sn_ally):
				var u3: Dictionary = slot_bindings[sn_ally] as Dictionary
				if int(u3.get("hp", 0)) > 0 and not bool(u3.get("exhausted", false)):
					out.append(sn_ally)
			if want_ally and slot_bindings.has(sn_enemy):
				var u4: Dictionary = slot_bindings[sn_enemy] as Dictionary
				if int(u4.get("hp", 0)) > 0 and not bool(u4.get("exhausted", false)):
					out.append(sn_enemy)

	return out


func _pick_default_ally_target(attacker_slot_name: String) -> String:
	if slot_bindings.has(attacker_slot_name):
		var u: Dictionary = slot_bindings[attacker_slot_name] as Dictionary
		if int(u.get("hp", 0)) > 0 and not bool(u.get("exhausted", false)):
			return attacker_slot_name

	var a_side: String = "A"
	var p := _parse_slot_name(attacker_slot_name)
	if not p.is_empty():
		a_side = str(p.get("side", "A"))

	for k in slot_bindings.keys():
		var sn: String = str(k)
		var is_ally: bool = (a_side == "A" and sn.begins_with("Slot_A_")) or (a_side == "E" and sn.begins_with("Slot_E_"))
		if not is_ally:
			continue
		var u2: Dictionary = slot_bindings[sn] as Dictionary
		if int(u2.get("hp", 0)) > 0 and not bool(u2.get("exhausted", false)):
			return sn
	return ""


func _pick_lowest_hp_pct(attacker_slot_name: String, team: String, include_self: bool) -> String:
	var candidates: Array[String] = _collect_team_all(attacker_slot_name, team)
	if candidates.is_empty():
		return ""

	var best: String = ""
	var best_pct: float = 999.0

	for sn in candidates:
		if (not include_self) and sn == attacker_slot_name:
			continue
		var u: Dictionary = slot_bindings[sn] as Dictionary
		var hp: float = float(u.get("hp", 0))
		var mx: float = max(1.0, float(u.get("hp_max", 1)))
		var pct: float = hp / mx
		if pct < best_pct:
			best_pct = pct
			best = sn

	return best


# ============================================================
# target_override offsets 扩展：anchor=main_target/caster
# ============================================================
func _expand_targets_by_override(attacker_slot_name: String, base_targets: Array[String], eff: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for t in base_targets:
		out.append(t)

	var ov_v: Variant = eff.get("target_override", null)
	if ov_v == null or typeof(ov_v) != TYPE_DICTIONARY:
		return _unique_alive_targets(out)

	var ov: Dictionary = ov_v as Dictionary
	var mode: String = str(ov.get("mode", ""))
	if mode != "offsets":
		return _unique_alive_targets(out)

	var anchor: String = str(ov.get("anchor", "main_target"))
	var offsets_v: Variant = ov.get("offsets", null)
	if offsets_v == null or typeof(offsets_v) != TYPE_ARRAY:
		return _unique_alive_targets(out)

	var offsets: Array = offsets_v as Array

	var anchor_points: Array[String] = []
	if anchor == "caster":
		anchor_points.append(attacker_slot_name)
	else:
		for t2 in base_targets:
			anchor_points.append(t2)

	for ap in anchor_points:
		var ap_xy := _parse_slot_name(ap)
		if ap_xy.is_empty():
			continue
		var ap_side: String = str(ap_xy.get("side", "A"))
		var ax: int = int(ap_xy.get("x", 0))
		var ay: int = int(ap_xy.get("y", 0))

		for off in offsets:
			if typeof(off) != TYPE_ARRAY:
				continue
			var arr: Array = off as Array
			if arr.size() < 2:
				continue
			var dx: int = int(arr[0])
			var dy: int = int(arr[1])
			var nx: int = ax + dx
			var ny: int = ay + dy

			if nx < -1 or nx > 1 or ny < -1 or ny > 1:
				continue

			var sn: String = "Slot_%s_%d_%d" % [ap_side, nx, ny]
			out.append(sn)

	return _unique_alive_targets(out)


func _unique_alive_targets(list_in: Array[String]) -> Array[String]:
	var seen: Dictionary = {}
	var out: Array[String] = []
	for sn in list_in:
		if seen.has(sn):
			continue
		seen[sn] = true
		if not slot_bindings.has(sn):
			continue
		var u: Dictionary = slot_bindings[sn] as Dictionary
		if int(u.get("hp", 0)) <= 0 or bool(u.get("exhausted", false)):
			continue
		out.append(sn)
	return out


# ============================================================
# 数值应用（hp/mp/status/shield）——每次修改都立刻刷新目标槽位 UI
# ============================================================
func _apply_damage(attacker_slot_name: String, target_slot_name: String, dmg: int) -> void:
	if not slot_bindings.has(target_slot_name):
		return

	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary

	var shield: int = int(u.get("shield", 0))
	var left: int = max(0, dmg)
	var absorbed: int = 0

	if shield > 0:
		absorbed = min(shield, left)
		shield -= absorbed
		left -= absorbed
		u["shield"] = shield

	var hp: int = int(u.get("hp", 0))
	hp = max(0, hp - left)
	u["hp"] = hp

	if hp <= 0:
		u["exhausted"] = true

	slot_bindings[target_slot_name] = u

	_log("[伤害] %s -> %s dmg=%d (absorb=%d) (HP=%d/%d) (shield=%d)" %
		[attacker_slot_name, target_slot_name, dmg, absorbed, hp, int(u.get("hp_max", 1)), int(u.get("shield", 0))])

	_refresh_slot_ui(target_slot_name)


func _apply_heal(target_slot_name: String, heal: int) -> void:
	if not slot_bindings.has(target_slot_name):
		return
	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	var hp: int = int(u.get("hp", 0))
	var hp_max: int = max(1, int(u.get("hp_max", 1)))
	hp = min(hp_max, hp + max(0, heal))
	u["hp"] = hp
	slot_bindings[target_slot_name] = u
	_log("[治疗] %s heal=%d  (HP=%d/%d)" % [target_slot_name, heal, hp, hp_max])

	_refresh_slot_ui(target_slot_name)


func _gain_mp(target_slot_name: String, mp_gain: int) -> void:
	if not slot_bindings.has(target_slot_name):
		return
	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	var mp: int = int(u.get("mp", 0))
	var mp_max: int = max(1, int(u.get("mp_max", 1)))
	mp = min(mp_max, mp + max(0, mp_gain))
	u["mp"] = mp
	slot_bindings[target_slot_name] = u
	_log("[能量] %s +%d  (MP=%d/%d)" % [target_slot_name, mp_gain, mp, mp_max])

	_refresh_slot_ui(target_slot_name)


func _apply_status(target_slot_name: String, params: Dictionary) -> void:
	if not slot_bindings.has(target_slot_name):
		return
	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	var status: Dictionary = u.get("status", {}) if typeof(u.get("status", {})) == TYPE_DICTIONARY else {}

	if params.has("stun_turns"):
		status["stun_turns"] = max(int(status.get("stun_turns", 0)), int(params.get("stun_turns", 0)))
	if params.has("freeze_turns"):
		status["freeze_turns"] = max(int(status.get("freeze_turns", 0)), int(params.get("freeze_turns", 0)))

	u["status"] = status
	slot_bindings[target_slot_name] = u
	_log("[状态] %s status=%s" % [target_slot_name, str(status)])

	_refresh_slot_ui(target_slot_name)


func _apply_status_id(target_slot_name: String, status_id: String, duration_turns: int) -> void:
	var sid: String = status_id.strip_edges().to_lower()

	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	var status: Dictionary = u.get("status", {}) if typeof(u.get("status", {})) == TYPE_DICTIONARY else {}
	if int(status.get("immunity_turns", 0)) > 0:
		if sid == "stun" or sid == "freeze" or sid == "paralysis":
			_log("[免疫阻挡] %s status_id=%s" % [target_slot_name, sid])
			return

	var params: Dictionary = {}
	if sid == "stun":
		params["stun_turns"] = duration_turns
	elif sid == "freeze":
		params["freeze_turns"] = duration_turns
	elif sid == "paralysis":
		params["stun_turns"] = duration_turns
	else:
		_log("[状态] 未实现 status_id=%s（暂忽略）" % sid)
		return

	_apply_status(target_slot_name, params)


func _cleanse_status(target_slot_name: String) -> void:
	if not slot_bindings.has(target_slot_name):
		return
	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	u["status"] = {}
	slot_bindings[target_slot_name] = u
	_log("[净化] %s status cleared" % target_slot_name)

	_refresh_slot_ui(target_slot_name)


func _set_immunity_turns(target_slot_name: String, turns: int) -> void:
	if not slot_bindings.has(target_slot_name):
		return
	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	var status: Dictionary = u.get("status", {}) if typeof(u.get("status", {})) == TYPE_DICTIONARY else {}
	status["immunity_turns"] = max(int(status.get("immunity_turns", 0)), turns)
	u["status"] = status
	slot_bindings[target_slot_name] = u
	_log("[免疫] %s immunity_turns=%d" % [target_slot_name, int(status["immunity_turns"])])

	_refresh_slot_ui(target_slot_name)


func _add_shield(target_slot_name: String, value: int, duration_turns: int) -> void:
	if not slot_bindings.has(target_slot_name):
		return
	var u: Dictionary = slot_bindings[target_slot_name] as Dictionary
	u["shield"] = int(u.get("shield", 0)) + max(0, value)
	u["shield_turns"] = max(int(u.get("shield_turns", 0)), duration_turns)
	slot_bindings[target_slot_name] = u
	_log("[护盾] %s +%d (shield=%d, turns=%d)" % [target_slot_name, value, int(u["shield"]), int(u["shield_turns"])])

	_refresh_slot_ui(target_slot_name)


func _tick_shield_turns() -> void:
	for k in slot_bindings.keys():
		var sn: String = str(k)
		var u: Dictionary = slot_bindings[sn] as Dictionary
		var turns: int = int(u.get("shield_turns", 0))
		if turns <= 0:
			continue
		turns -= 1
		u["shield_turns"] = turns
		if turns <= 0:
			u["shield"] = 0
		slot_bindings[sn] = u
		_refresh_slot_ui(sn)


# ============================================================
# UI 刷新：把 slot_bindings 的 hp/mp 写回格子 UI + 在场/离场 + 立绘
# ============================================================
func _refresh_slot_ui(slot_name: String) -> void:
	var slot_node: Node = null
	var side: String = ""
	if slot_name.begins_with("Slot_A_"):
		slot_node = ally_grid.get_node_or_null(slot_name)
		side = "ALLY"
	else:
		slot_node = enemy_grid.get_node_or_null(slot_name)
		side = "ENEMY"

	if slot_node == null:
		if DEBUG_UI_SYNC:
			_log("[UI_SYNC][MISS_NODE] %s (%s) -> grid.get_node_or_null 返回 null（节点名不匹配或不在 Grid 下）" % [slot_name, side])
		return

	# 不在 bindings -> 视为没单位
	if not slot_bindings.has(slot_name):
		if slot_node.has_method("set_has_unit"):
			slot_node.call("set_has_unit", false)
		if DEBUG_UI_SYNC:
			_log("[UI_SYNC][HIDE] %s (%s) reason=no_binding" % [slot_name, side])
		return

	var u: Dictionary = slot_bindings[slot_name] as Dictionary

	var hp: int = int(u.get("hp", 0))
	var hp_max: int = max(1, int(u.get("hp_max", 1)))
	var mp: int = int(u.get("mp", 0))
	var mp_max: int = max(1, int(u.get("mp_max", 1)))

	var alive: bool = (hp > 0) and (not bool(u.get("exhausted", false)))

	# “不在场就不显示血条/能量条”：这里把死亡/力竭也视作不在场
	if slot_node.has_method("set_has_unit"):
		slot_node.call("set_has_unit", alive)

	if not alive:
		if DEBUG_UI_SYNC:
			_log("[UI_SYNC][HIDE] %s (%s) reason=dead_or_exhausted hp=%d exhausted=%s" %
				[slot_name, side, hp, str(bool(u.get("exhausted", false)))])
		# 死亡/力竭清理贴图，避免残留
		if slot_node.has_method("set_sprite_texture"):
			slot_node.call("set_sprite_texture", null)
		return

	# alive -> 写条
	if slot_node.has_method("set_hp"):
		slot_node.call("set_hp", hp, hp_max)
	elif slot_node.has_method("set_hp_ratio"):
		slot_node.call("set_hp_ratio", float(hp) / float(hp_max))

	if slot_node.has_method("set_mp"):
		slot_node.call("set_mp", mp, mp_max)
	elif slot_node.has_method("set_mp_ratio"):
		slot_node.call("set_mp_ratio", float(mp) / float(mp_max))

	# 同步立绘：从 ConfigDb 读取资源路径 -> UnitSlotUI.set_sprite_texture()
	if slot_node.has_method("set_sprite_texture"):
		var sprite_id: String = str(u.get("sprite_id", ""))
		var portrait_path: String = _get_sprite_portrait_path(sprite_id)

		if portrait_path.is_empty():
			slot_node.call("set_sprite_texture", null)
			if DEBUG_UI_SYNC:
				_log("[UI_SYNC][SHOW] %s (%s) sprite_id=%s portrait=EMPTY -> set_sprite_texture(null)" %
					[slot_name, side, sprite_id])
		else:
			slot_node.call("set_sprite_texture", portrait_path)
			if DEBUG_UI_SYNC:
				_log("[UI_SYNC][SHOW] %s (%s) sprite_id=%s portrait=%s exists=%s" %
					[slot_name, side, sprite_id, portrait_path, str(ResourceLoader.exists(portrait_path))])

	if DEBUG_UI_SYNC:
		_log("[UI_SYNC][BARS] %s (%s) hp=%d/%d mp=%d/%d alive=%s" %
			[slot_name, side, hp, hp_max, mp, mp_max, str(alive)])

	# 当前选中槽位同步底部条
	if selected_slot != null and is_instance_valid(selected_slot) and selected_slot.name == slot_name:
		_set_bars(hp, hp_max, mp, mp_max)


func _sync_all_slots_presence_and_bars() -> void:
	if DEBUG_UI_SYNC:
		_log("========== UI_SYNC ALL SLOTS ==========")
		_log("[UI_SYNC] ally_grid children=%d enemy_grid children=%d bindings=%d" %
			[ally_grid.get_child_count(), enemy_grid.get_child_count(), slot_bindings.size()])

	# Ally side
	for c in ally_grid.get_children():
		if c == null:
			continue
		var sn: String = str(c.name)

		if slot_bindings.has(sn):
			_refresh_slot_ui(sn)
		else:
			if c.has_method("set_has_unit"):
				c.call("set_has_unit", false)
			if DEBUG_UI_SYNC:
				_log("[UI_SYNC][HIDE] %s (ALLY) reason=no_binding (child exists)" % sn)

	# Enemy side
	for c2 in enemy_grid.get_children():
		if c2 == null:
			continue
		var sn2: String = str(c2.name)

		if slot_bindings.has(sn2):
			_refresh_slot_ui(sn2)
		else:
			if c2.has_method("set_has_unit"):
				c2.call("set_has_unit", false)
			if DEBUG_UI_SYNC:
				_log("[UI_SYNC][HIDE] %s (ENEMY) reason=no_binding (child exists)" % sn2)

	# 额外：检查 bindings 里有没有“找不到对应节点”的
	if DEBUG_UI_SYNC:
		for k in slot_bindings.keys():
			var slot_name: String = str(k)
			var n: Node = null
			if slot_name.begins_with("Slot_A_"):
				n = ally_grid.get_node_or_null(slot_name)
			else:
				n = enemy_grid.get_node_or_null(slot_name)
			if n == null:
				_log("[UI_SYNC][BINDING_HAS_NO_NODE] %s -> 绑定存在，但 Grid 下没有这个同名节点（名称/层级不一致）" % slot_name)

		_log("========== UI_SYNC DONE ==========")


# 战斗格子用的“立绘路径”：
# 优先 sprite（大图）-> portrait -> icon
func _get_sprite_portrait_path(sprite_id: String) -> String:
	if sprite_id.is_empty():
		if DEBUG_UI_SYNC:
			_log("[PORTRAIT][ERR] sprite_id is empty")
		return ""

	if config_db == null or not config_db.has_method("get_sprite_entry"):
		if DEBUG_UI_SYNC:
			_log("[PORTRAIT][ERR] ConfigDb missing or no get_sprite_entry()")
		return ""

	var sprite_v: Variant = config_db.call("get_sprite_entry", sprite_id)
	if typeof(sprite_v) != TYPE_DICTIONARY:
		if DEBUG_UI_SYNC:
			_log("[PORTRAIT][ERR] get_sprite_entry(%s) not dict: %s" % [sprite_id, str(sprite_v)])
		return ""

	var sprite: Dictionary = sprite_v as Dictionary
	if sprite.is_empty():
		if DEBUG_UI_SYNC:
			_log("[PORTRAIT][ERR] sprite entry empty for id=%s" % sprite_id)
		return ""

	var candidates: Array[String] = []

	# 1) assets 下字段（加入 sprite）
	var assets_v: Variant = sprite.get("assets", null)
	if assets_v != null and typeof(assets_v) == TYPE_DICTIONARY:
		var assets: Dictionary = assets_v as Dictionary

		var p_sprite: String = str(assets.get("sprite", "")).strip_edges()
		var p_portrait: String = str(assets.get("portrait", "")).strip_edges()
		var p_icon: String = str(assets.get("icon", "")).strip_edges()

		if not p_sprite.is_empty(): candidates.append(p_sprite)
		if not p_portrait.is_empty(): candidates.append(p_portrait)
		if not p_icon.is_empty(): candidates.append(p_icon)
	else:
		if DEBUG_UI_SYNC:
			_log("[PORTRAIT][WARN] sprite=%s has no dict assets, assets_v=%s" % [sprite_id, str(assets_v)])

	# 2) 兜底：如果你未来把字段放到顶层
	var top_keys := ["sprite", "portrait", "icon", "sprite_path", "portrait_path", "icon_path", "tex", "texture", "texture_path"]
	for k in top_keys:
		if sprite.has(k):
			var v := str(sprite.get(k, "")).strip_edges()
			if not v.is_empty():
				candidates.append(v)

	# 去重
	var seen: Dictionary = {}
	var uniq: Array[String] = []
	for p in candidates:
		if seen.has(p):
			continue
		seen[p] = true
		uniq.append(p)

	if uniq.is_empty():
		if DEBUG_UI_SYNC:
			_log("[PORTRAIT][MISS] sprite=%s no path fields. sprite.keys=%s" % [sprite_id, str(sprite.keys())])
			if assets_v != null:
				_log("[PORTRAIT][MISS] sprite=%s assets=%s" % [sprite_id, str(assets_v)])
		return ""

	# 逐个 exists
	for p in uniq:
		if ResourceLoader.exists(p):
			if DEBUG_UI_SYNC:
				_log("[PORTRAIT][OK] sprite=%s -> %s" % [sprite_id, p])
			return p
		else:
			if DEBUG_UI_SYNC:
				_log("[PORTRAIT][NOFILE] sprite=%s path=%s (ResourceLoader.exists=false)" % [sprite_id, p])

	if DEBUG_UI_SYNC:
		_log("[PORTRAIT][FAIL] sprite=%s candidates=%s (all not exists)" % [sprite_id, str(uniq)])
	return ""


# ============================================================
# 测试绑定
# ============================================================
func _init_test_bindings() -> void:
	slot_bindings.clear()

	# 我方
	slot_bindings["Slot_A_0_0"] = {"sprite_id":"mon_ice_wisp","level":10,"hp":316,"hp_max":316,"mp":80,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}
	slot_bindings["Slot_A_-1_0"] = {"sprite_id":"mon_battle_mole","level":12,"hp":420,"hp_max":500,"mp":20,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}
	slot_bindings["Slot_A_1_0"] = {"sprite_id":"mon_thunder_fern","level":10,"hp":380,"hp_max":460,"mp":55,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}
	slot_bindings["Slot_A_0_-1"] = {"sprite_id":"mon_rain_sheep","level":8,"hp":260,"hp_max":300,"mp":70,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}
	slot_bindings["Slot_A_0_1"] = {"sprite_id":"mon_iron_guard","level":10,"hp":520,"hp_max":520,"mp":10,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}

	# 敌方
	slot_bindings["Slot_E_-1_0"] = {"sprite_id":"mon_dummy_enemy_1","level":8,"hp":260,"hp_max":260,"mp":0,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}
	slot_bindings["Slot_E_0_0"]  = {"sprite_id":"mon_dummy_enemy_2","level":8,"hp":260,"hp_max":260,"mp":0,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}
	slot_bindings["Slot_E_1_0"]  = {"sprite_id":"mon_dummy_enemy_3","level":8,"hp":260,"hp_max":260,"mp":0,"mp_max":100,"speed_stage":0,"status":{},"exhausted":false,"shield":0,"shield_turns":0}


# ============================================================
# 底部面板显示
# ============================================================
func _update_bottom_panel(slot_node: Node) -> void:
	var is_ally: bool = bool(slot_node.get_meta("is_ally", false))
	var key: String = slot_node.name

	# 空槽 / 死亡 -> 清空
	if (not slot_bindings.has(key)):
		_clear_bottom_panel()
		return

	var bind: Dictionary = slot_bindings[key] as Dictionary
	if int(bind.get("hp", 0)) <= 0 or bool(bind.get("exhausted", false)):
		_clear_bottom_panel()
		return

	if not is_ally:
		name_label.text = "ENEMY"
		level_label.text = ""
		var hp0: int = int(bind.get("hp", 0))
		var hpmax0: int = max(1, int(bind.get("hp_max", 1)))
		_set_bars(hp0, hpmax0, 0, 1)
		elem1.visible = false
		elem2.visible = false
		avatar.texture = null
		return

	var sprite_id: String = str(bind.get("sprite_id", "")).strip_edges()
	var lv: int = int(bind.get("level", 1))

	var display_name: String = sprite_id
	var elements: Array = []
	var icon_path: String = ""

	if config_db != null and config_db.has_method("get_sprite_entry"):
		var sprite_v: Variant = config_db.call("get_sprite_entry", sprite_id)
		var sprite: Dictionary = sprite_v as Dictionary
		if typeof(sprite) == TYPE_DICTIONARY and not sprite.is_empty():
			display_name = str(sprite.get("name", sprite_id))
			elements = sprite.get("elements", [])
			var assets: Dictionary = sprite.get("assets", {})
			icon_path = str(assets.get("icon", ""))

	name_label.text = display_name
	level_label.text = "Lv.%d" % lv

	_set_avatar(icon_path)
	_set_elements_icons(elements)

	var hp: int = int(bind.get("hp", 0))
	var hp_max: int = max(1, int(bind.get("hp_max", 1)))
	var mp: int = int(bind.get("mp", 0))
	var mp_max: int = max(1, int(bind.get("mp_max", 1)))
	_set_bars(hp, hp_max, mp, mp_max)

	_log("[底部面板] %s (%s) Lv.%d HP=%d/%d MP=%d/%d" % [display_name, sprite_id, lv, hp, hp_max, mp, mp_max])


func _set_bars(hp: int, hp_max: int, mp: int, mp_max: int) -> void:
	hp_bar.max_value = float(hp_max)
	hp_bar.value = float(clamp(hp, 0, hp_max))

	mp_bar.max_value = float(mp_max)
	mp_bar.value = float(clamp(mp, 0, mp_max))


func _set_avatar(icon_path: String) -> void:
	if icon_path.is_empty():
		avatar.texture = null
		return
	if ResourceLoader.exists(icon_path):
		avatar.texture = load(icon_path)
	else:
		avatar.texture = null


func _set_elements_icons(elements: Array) -> void:
	var e_count: int = elements.size()
	elem1.visible = e_count >= 1
	elem2.visible = e_count >= 2
	# TODO：元素码 -> 图标贴图 -> elem1/elem2.texture


func _clear_bottom_panel() -> void:
	name_label.text = ""
	level_label.text = ""
	_set_bars(0, 1, 0, 1)
	avatar.texture = null
	elem1.visible = false
	elem2.visible = false


# ============================================================
# 日志
# ============================================================
func _log(msg: String) -> void:
	print(LOG_PREFIX + msg)
