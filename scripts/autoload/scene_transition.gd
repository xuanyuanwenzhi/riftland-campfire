extends CanvasLayer

# 默认颜色：黑屏。想试白屏就改成 Color.WHITE
@export var fade_color: Color = Color.BLACK

# 默认时长（秒）
@export var default_fade_out: float = 0.20
@export var default_fade_in: float = 0.45
@export var default_hold: float = 0.00

var _fade: ColorRect
var _busy := false
var _cache: Dictionary = {} # path -> PackedScene

func _ready() -> void:
	_fade = ColorRect.new()
	_fade.color = Color(fade_color.r, fade_color.g, fade_color.b, 0.0) # 初始透明
	_fade.anchor_left = 0
	_fade.anchor_top = 0
	_fade.anchor_right = 1
	_fade.anchor_bottom = 1
	_fade.offset_left = 0
	_fade.offset_top = 0
	_fade.offset_right = 0
	_fade.offset_bottom = 0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

# 预加载：提前把场景加载成 PackedScene 放进缓存
func preload_scene(path: String) -> void:
	if _cache.has(path):
		return
	var res := load(path)
	if res is PackedScene:
		_cache[path] = res

# 切场景：参数可选，不传就用默认值
func change_scene(
	path: String,
	fade_out: float = -1.0,
	fade_in: float = -1.0,
	hold: float = -1.0
) -> void:
	if _busy:
		return
	_busy = true

	var out_time := default_fade_out if fade_out < 0.0 else fade_out
	var in_time := default_fade_in if fade_in < 0.0 else fade_in
	var hold_time := default_hold if hold < 0.0 else hold

	# 淡出到遮罩色（黑/白）
	await _tween_alpha(1.0, out_time)

	# 全黑/全白停留（一般设很小或 0）
	if hold_time > 0.0:
		await get_tree().create_timer(hold_time).timeout

	# 切场景（优先用缓存）
	if _cache.has(path):
		get_tree().change_scene_to_packed(_cache[path])
	else:
		get_tree().change_scene_to_file(path)

	# 等一帧让新场景稳定
	await get_tree().process_frame

	# 淡入回透明
	await _tween_alpha(0.0, in_time)

	_busy = false

func _tween_alpha(target: float, duration: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", target, max(duration, 0.0))
	await t.finished
