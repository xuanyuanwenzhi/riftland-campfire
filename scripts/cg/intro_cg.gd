extends Control

@export var next_scene_path: String = "res://scenes/ui/MainHub.tscn"

# 时长你可随时改
@export var img_fade_time: float = 0.8
@export var text_fade_time: float = 0.45

# 每一步“停留时间”（字幕读完的时间）
@export var hold_time: float = 1.9

# 每步之间额外的小间隙（让节奏紧一点点）
@export var step_gap: float = 0.25

@export var overlay_fade_time: float = 0.35
@export var overlay_grow_time: float = 0.9
@export var overlay_start_scale: float = 0.2   # 从多小开始放大（0.2=20%）

@export var fade_to_black_time: float = 0.8
@export var black_text_hold: float = 2.0

@onready var bg: CanvasItem = $BG
@onready var stage: CanvasItem = $Stage

@onready var img_tl: TextureRect = $Stage/Img_TL
@onready var img_tr: TextureRect = $Stage/Img_TR
@onready var img_bl: TextureRect = $Stage/Img_BL
@onready var img_br: TextureRect = $Stage/Img_BR
@onready var img_center: TextureRect = $Stage/Img_Center
@onready var img_overlay: TextureRect = $Stage/Img_Overlay

@onready var subtitle_bar: CanvasItem = $SubtitleBar
@onready var subtitle_label: Label = $SubtitleBar/Margin/Label

# 文案
const LINE_1 := "那天我在杂物间翻爷爷旧箱子，最底下压着一本本子，像是刻意藏起来的。"
const LINE_2 := "封皮做工很精致，中间还有个像“协会徽记”的标志，上面镶着一颗蓝色晶石。"
const LINE_3 := "我翻开本子，纸张泛黄却很干净，上面密密写着奇怪的记录和符号。"
const LINE_4 := "越往后看，内容越像另一个世界：精灵、营火、裂隙……还有不断逼近的危机。"
const LINE_5 := "就在我愣神时，封皮的晶石忽然“咔”地裂开，耀眼的光瞬间淹没了房间。"
const LINE_BLACK := "我下意识抱紧本子，耳边只剩嗡鸣。下一秒，什么都看不见了。"

var _overlay_target_scale: Vector2

func _ready() -> void:
	# 等一帧：确保所有 Control 的 size/anchors 都已经计算完
	await get_tree().process_frame

	_setup_subtitle_alignment()

	# 记录你在编辑器里拉好的最终大小（目标）
	_overlay_target_scale = img_overlay.scale

	# 特效从中心放大
	img_overlay.pivot_offset = img_overlay.size * 0.5

	_setup_initial_state()
	await _play()

	# ✅ 播完：进度 +1 并写回存档（只在当前存档存在时）
	_bump_progress_and_save()

	# ✅ 用全局淡出淡入切场景
	if not ResourceLoader.exists(next_scene_path):
		push_error("[IntroCG] next_scene_path not found: " + next_scene_path)
		return

	SceneTransition.preload_scene(next_scene_path)
	await SceneTransition.change_scene(next_scene_path, 0.35, 0.55, 0.0)


func _setup_subtitle_alignment() -> void:
	if subtitle_label is Control:
		(subtitle_label as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
		(subtitle_label as Control).offset_left = 0
		(subtitle_label as Control).offset_top = 0
		(subtitle_label as Control).offset_right = 0
		(subtitle_label as Control).offset_bottom = 0

	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _setup_initial_state() -> void:
	_set_alpha(bg, 1.0)
	_set_alpha(stage, 0.0)
	_set_alpha(subtitle_bar, 0.0)

	_set_alpha(img_tl, 0.0)
	_set_alpha(img_tr, 0.0)
	_set_alpha(img_bl, 0.0)
	_set_alpha(img_br, 0.0)
	_set_alpha(img_center, 0.0)

	_set_alpha(img_overlay, 0.0)
	img_overlay.scale = _overlay_target_scale * overlay_start_scale

	subtitle_label.text = ""
	_set_alpha(subtitle_label, 0.0)


func _play() -> void:
	# 0) 先让舞台/字幕条出来一点
	await _fade(stage, 1.0, 0.30)
	await _fade(subtitle_bar, 1.0, 0.22)

	# 1~5) 图片 + 对应字幕 同时渐显
	await _show_step_simul(img_tl, LINE_1)
	await _show_step_simul(img_tr, LINE_2)
	await _show_step_simul(img_bl, LINE_3)
	await _show_step_simul(img_br, LINE_4)
	await _show_step_simul(img_center, LINE_5)

	# 6) 特效：淡入 + 从小变大
	await _play_overlay()

	# 7) 黑屏（舞台淡出，字幕条淡出）
	await _fade(stage, 0.0, fade_to_black_time)
	await _fade(subtitle_bar, 0.0, 0.25)

	# 8) 黑屏字幕
	subtitle_label.text = LINE_BLACK
	_set_alpha(subtitle_label, 0.0)
	await _fade(subtitle_bar, 1.0, 0.22)
	await _fade(subtitle_label, 1.0, text_fade_time)

	await get_tree().create_timer(black_text_hold).timeout


# ✅ 同时出现：图片淡入 + 字幕淡入（不再先图后字）
func _show_step_simul(img: CanvasItem, text: String) -> void:
	# 字幕先换句并设透明（避免看到上一句）
	subtitle_label.text = text
	_set_alpha(subtitle_label, 0.0)

	# 并行 tween：图片淡入 + 字幕淡入
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(img, "modulate:a", 1.0, img_fade_time)
	t.tween_property(subtitle_label, "modulate:a", 1.0, text_fade_time)
	await t.finished

	# 停留（读字幕）
	if hold_time > 0.0:
		await get_tree().create_timer(hold_time).timeout

	# 步骤间小间隙（让节奏紧一点点）
	if step_gap > 0.0:
		await get_tree().create_timer(step_gap).timeout


func _play_overlay() -> void:
	img_overlay.pivot_offset = img_overlay.size * 0.5

	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(img_overlay, "modulate:a", 1.0, overlay_fade_time)
	t.tween_property(img_overlay, "scale", _overlay_target_scale, overlay_grow_time) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)
	await t.finished

	await get_tree().create_timer(0.55).timeout


func _fade(node: CanvasItem, target_alpha: float, time: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", target_alpha, time)
	await tw.finished


func _set_alpha(node: CanvasItem, a: float) -> void:
	var c := node.modulate
	c.a = a
	node.modulate = c


# ✅ 播完进度 +1，并写回 json（只做一次）
func _bump_progress_and_save() -> void:
	if GameState == null or GameState.save_data.is_empty():
		print("[IntroCG] no GameState.save_data, skip progress bump")
		return

	var sd: Dictionary = GameState.save_data
	var game: Dictionary = sd.get("game", {}) as Dictionary
	var old_p := int(game.get("main_story_progress", 0))
	var new_p := old_p + 1
	game["main_story_progress"] = new_p
	sd["game"] = game

	# 写回存档文件（SaveManager.write_save 会更新 updated_at）
	var path := SaveManager.write_save(sd)
	GameState.set_save(sd) # 让内存态也更新
	print("[IntroCG] progress bump: ", old_p, " -> ", new_p, " saved: ", path)
