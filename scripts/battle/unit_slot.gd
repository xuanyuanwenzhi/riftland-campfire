extends Button
class_name UnitSlotUI

signal slot_clicked(slot: UnitSlotUI)

@onready var highlight: CanvasItem = $Highlight
@onready var content: CanvasItem = $Content

# 新增：承载“位置来回动”的枢轴节点（你需要在场景里加一个 Control 叫 WigglePivot）
@onready var wiggle_pivot: Control = $Content/VBox/SpriteBox/WigglePivot

# Sprite 路径变更（现在在 WigglePivot 下）
@onready var sprite: TextureRect = $Content/VBox/SpriteBox/WigglePivot/Sprite

# Bars 在 Sprite 下面（按你树：Sprite/Bars/HPBar, MPBar）
@onready var bars: CanvasItem = $Content/VBox/SpriteBox/WigglePivot/Sprite/Bars
@onready var hp_bar: Range = $Content/VBox/SpriteBox/WigglePivot/Sprite/Bars/HPBar
@onready var mp_bar: Range = $Content/VBox/SpriteBox/WigglePivot/Sprite/Bars/MPBar

@onready var intent_tag: Label = $IntentTag

# 立绘显示区域固定尺寸（空贴图也不会 0×0）
@export var sprite_box_size: Vector2 = Vector2(160, 160)

# =========================
# 待机（准备阶段）动画参数
# =========================

# 总开关：BattleScene 在“准备阶段”开，回合结算/战斗阶段关
@export var idle_enabled_default: bool = false

# 子开关：剪切 / 位移（你说“两种都可以控制”）
@export var idle_enable_skew: bool = true
@export var idle_enable_offset: bool = true

# 剪切幅度（单位：像素偏移；顶部最大偏移，底部 0）
# skew_x_px：顶部水平偏移像素（左右吹歪）
# skew_y_px：顶部垂直偏移像素（可选，一般 0）
@export var idle_skew_amp_x_px: float = 14.0
@export var idle_skew_amp_y_px: float = 0.0

# 位移幅度（单位：像素）
# 例如 (2, 3) 表示 x 左右 2px 来回、y 上下 3px 来回
@export var idle_offset_amp_px: Vector2 = Vector2(0.0, 3.0)

# 速度（越大越快）
@export var idle_speed: float = 2.0

# 相位（用来让每个格子不同步；BattleScene 可按 slot name 自动分配）
@export var idle_phase: float = 0.0

# =========================
# 状态
# =========================
var _has_unit: bool = false
var _show_mp: bool = true

var _idle_enabled: bool = false
var _t: float = 0.0

var _base_pivot_pos: Vector2 = Vector2.ZERO
var _base_pos_captured: bool = false

var _idle_mat: ShaderMaterial = null
var _orig_material: Material = null

const _IDLE_SKEW_SHADER_CODE := """
shader_type canvas_item;

// 顶部最大像素偏移，底部为 0（底部固定）
uniform float skew_x_px = 0.0;
uniform float skew_y_px = 0.0;

// pivot_y=1 表示 UV 底部（TextureRect 的 UV：y=0 顶部，y=1 底部）
uniform float pivot_y = 1.0;

void fragment() {
    vec2 uv = UV;

    // k：底部 0，顶部 1（底部固定不动，顶部最大偏移）
    float k = clamp(pivot_y - uv.y, 0.0, 1.0);

    // 将像素偏移转换成 UV 偏移：px * TEXTURE_PIXEL_SIZE
    uv.x += skew_x_px * k * TEXTURE_PIXEL_SIZE.x;
    uv.y += skew_y_px * k * TEXTURE_PIXEL_SIZE.y;

    // 超界直接透明，避免采样重复/拉丝
    // Godot 4：fragment() 里不能 return；需要用 discard 或者继续输出透明
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        COLOR = vec4(0.0);
        discard;
    }

    vec4 base = COLOR;              // 继承 modulate
    vec4 texc = texture(TEXTURE, uv);
    COLOR = texc * base;
}
"""


func _ready() -> void:
	_set_selected(false)

	_apply_sprite_rect_policy()

	# 默认没单位，等 BattleScene 灌数据后 set_has_unit(true)
	set_has_unit(false)

	pressed.connect(_on_pressed)

	# 捕获“布局后的基准位置”（用于 idle_offset）
	call_deferred("_capture_base_pivot_pos")
	if is_instance_valid(wiggle_pivot) and not wiggle_pivot.resized.is_connected(_on_pivot_resized):
		wiggle_pivot.resized.connect(_on_pivot_resized)

	# 默认是否开待机
	set_idle_enabled(idle_enabled_default)


func _on_pressed() -> void:
	if not _has_unit:
		return
	emit_signal("slot_clicked", self)


func _process(delta: float) -> void:
	if not _idle_enabled or not _has_unit:
		return

	_t += delta
	var s := sin(_t * idle_speed + idle_phase)
	var c := cos(_t * idle_speed + idle_phase)

	# 1) skew（剪切）：底部固定，顶部往返“吹歪”
	if idle_enable_skew:
		_ensure_idle_material()
		if _idle_mat != null:
			_idle_mat.set_shader_parameter("skew_x_px", idle_skew_amp_x_px * s)
			_idle_mat.set_shader_parameter("skew_y_px", idle_skew_amp_y_px * s)
	else:
		_reset_skew_to_zero()

	# 2) offset（位置来回动）：给 WigglePivot 做轻微平移
	if idle_enable_offset:
		_apply_offset(s, c)
	else:
		_reset_offset_to_base()


# ============================================================
# 对外接口：BattleScene 控制用
# ============================================================

func set_idle_enabled(v: bool) -> void:
	_idle_enabled = v
	_t = 0.0

	# 开启条件：开关 + 在场
	set_process(_idle_enabled and _has_unit)

	if not _idle_enabled:
		_reset_skew_to_zero()
		_reset_offset_to_base()
		_restore_original_material_if_needed()
	else:
		# 开启时：确保基准位置已捕获 + 确保材质存在（如果开 skew）
		call_deferred("_capture_base_pivot_pos")
		if idle_enable_skew:
			_ensure_idle_material()


func set_idle_skew_enabled(v: bool) -> void:
	idle_enable_skew = v
	if not v:
		_reset_skew_to_zero()
		_restore_original_material_if_needed()
	else:
		if _idle_enabled and _has_unit:
			_ensure_idle_material()


func set_idle_offset_enabled(v: bool) -> void:
	idle_enable_offset = v
	if not v:
		_reset_offset_to_base()
	else:
		call_deferred("_capture_base_pivot_pos")


func set_idle_phase(v: float) -> void:
	idle_phase = v


func set_idle_params(
		skew_amp_x_px: float,
		skew_amp_y_px: float,
		offset_amp_px: Vector2,
		speed: float
	) -> void:
	idle_skew_amp_x_px = skew_amp_x_px
	idle_skew_amp_y_px = skew_amp_y_px
	idle_offset_amp_px = offset_amp_px
	idle_speed = speed


# ============================================================
# 选择高亮
# ============================================================

func set_selected(v: bool) -> void:
	_set_selected(v)


func _set_selected(v: bool) -> void:
	if is_instance_valid(highlight):
		highlight.visible = v


# ============================================================
# 在场/离场控制（不在场就不显示血条/能量条 + 立绘也隐藏）
# ============================================================

func set_has_unit(v: bool) -> void:
	_has_unit = v

	disabled = not v
	mouse_filter = Control.MOUSE_FILTER_STOP if v else Control.MOUSE_FILTER_IGNORE

	if is_instance_valid(content):
		content.visible = v

	if is_instance_valid(sprite):
		(sprite as CanvasItem).visible = v
	if is_instance_valid(bars):
		bars.visible = v

	if is_instance_valid(intent_tag):
		intent_tag.text = ""
		intent_tag.visible = false

	if not v:
		_set_selected(false)
		if is_instance_valid(sprite):
			sprite.texture = null

		# 离场：强制停待机，复位所有状态
		set_process(false)
		_t = 0.0
		_reset_skew_to_zero()
		_reset_offset_to_base()
		_restore_original_material_if_needed()
	else:
		# 回到在场：如果 idle 开启则继续跑
		set_process(_idle_enabled)

	_apply_mp_visibility()


func has_unit() -> bool:
	return _has_unit


# ============================================================
# 立绘：设置贴图（BattleScene 调用）
# - 支持传 Texture2D
# - 支持传资源路径 String
# ============================================================

func set_sprite_texture(tex_or_path: Variant) -> void:
	if not is_instance_valid(sprite):
		return

	var tex: Texture2D = null

	if tex_or_path == null:
		tex = null
	elif tex_or_path is Texture2D:
		tex = tex_or_path
	elif typeof(tex_or_path) == TYPE_STRING:
		var p: String = String(tex_or_path)
		if not p.is_empty() and ResourceLoader.exists(p):
			tex = load(p)
		else:
			tex = null

	sprite.texture = tex

	_apply_sprite_rect_policy()
	call_deferred("_capture_base_pivot_pos")

	# 如果 idle skew 开着，确保材质已经挂上
	if _idle_enabled and _has_unit and idle_enable_skew:
		_ensure_idle_material()


func _apply_sprite_rect_policy() -> void:
	# WigglePivot 尽量有稳定尺寸（用于 offset 的基准）
	if is_instance_valid(wiggle_pivot):
		wiggle_pivot.custom_minimum_size = sprite_box_size
		wiggle_pivot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wiggle_pivot.size_flags_vertical = Control.SIZE_EXPAND_FILL

	if not is_instance_valid(sprite):
		return

	sprite.custom_minimum_size = sprite_box_size
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sprite.size_flags_vertical = Control.SIZE_EXPAND_FILL


# ============================================================
# 血条 / 蓝条更新（支持 set_hp/set_mp 和 ratio）
# ============================================================

func set_hp(hp: int, hp_max: int) -> void:
	if not is_instance_valid(hp_bar):
		return
	var m: int = max(1, hp_max)
	hp_bar.max_value = float(m)
	hp_bar.value = float(clamp(hp, 0, m))


func set_mp(mp: int, mp_max: int) -> void:
	if not is_instance_valid(mp_bar):
		return
	var m: int = max(1, mp_max)
	mp_bar.max_value = float(m)
	mp_bar.value = float(clamp(mp, 0, m))


func set_hp_ratio(r: float) -> void:
	if not is_instance_valid(hp_bar):
		return
	hp_bar.max_value = 1.0
	hp_bar.value = clampf(r, 0.0, 1.0)


func set_mp_ratio(r: float) -> void:
	if not is_instance_valid(mp_bar):
		return
	mp_bar.max_value = 1.0
	mp_bar.value = clampf(r, 0.0, 1.0)


# ============================================================
# 敌方隐藏 MP
# ============================================================

func set_show_mp(v: bool) -> void:
	_show_mp = v
	_apply_mp_visibility()


func _apply_mp_visibility() -> void:
	if is_instance_valid(mp_bar):
		(mp_bar as CanvasItem).visible = _has_unit and _show_mp


# ============================================================
# 意图标签
# ============================================================

func set_intent_text(t: String) -> void:
	if not is_instance_valid(intent_tag):
		return

	if t == null or t.strip_edges().is_empty():
		intent_tag.text = ""
		intent_tag.visible = false
		return

	intent_tag.text = t
	intent_tag.visible = true


# ============================================================
# idle：skew 材质管理
# ============================================================

func _ensure_idle_material() -> void:
	if not is_instance_valid(sprite):
		return

	# 关键改动：每次准备挂 idle 材质前，都以“当前材质”为原材质记录
	# 这样战斗阶段如果换了材质，你关闭 idle 时不会错误恢复到很早以前的材质
	if sprite.material != _idle_mat:
		_orig_material = sprite.material

	if _idle_mat == null:
		var sh := Shader.new()
		sh.code = _IDLE_SKEW_SHADER_CODE
		_idle_mat = ShaderMaterial.new()
		_idle_mat.shader = sh
		_idle_mat.set_shader_parameter("pivot_y", 1.0)
		_idle_mat.set_shader_parameter("skew_x_px", 0.0)
		_idle_mat.set_shader_parameter("skew_y_px", 0.0)

	# 挂上 idle 材质
	if sprite.material != _idle_mat:
		sprite.material = _idle_mat


func _restore_original_material_if_needed() -> void:
	# 只有在 idle 关闭/禁用 skew 时恢复，避免覆盖战斗阶段材质
	if not is_instance_valid(sprite):
		return
	if sprite.material == _idle_mat:
		sprite.material = _orig_material


func _reset_skew_to_zero() -> void:
	if _idle_mat != null:
		_idle_mat.set_shader_parameter("skew_x_px", 0.0)
		_idle_mat.set_shader_parameter("skew_y_px", 0.0)


# ============================================================
# idle：offset（位置来回动）
# ============================================================

func _on_pivot_resized() -> void:
	# 布局变化时重抓基准位置
	call_deferred("_capture_base_pivot_pos")


func _capture_base_pivot_pos() -> void:
	if not is_instance_valid(wiggle_pivot):
		return
	_base_pivot_pos = wiggle_pivot.position
	_base_pos_captured = true


func _apply_offset(s: float, c: float) -> void:
	if not is_instance_valid(wiggle_pivot):
		return
	if not _base_pos_captured:
		_capture_base_pivot_pos()

	var dx := idle_offset_amp_px.x * s
	var dy := idle_offset_amp_px.y * c
	wiggle_pivot.position = _base_pivot_pos + Vector2(dx, dy)


func _reset_offset_to_base() -> void:
	if not is_instance_valid(wiggle_pivot):
		return
	if _base_pos_captured:
		wiggle_pivot.position = _base_pivot_pos
