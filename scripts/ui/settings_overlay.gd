extends Control
# SettingsOverlay：设置弹窗遮罩层（全屏）
# 结构建议：
# SettingsOverlay (Control, 全屏)
#   Dim (ColorRect, 全屏、半透明黑)
#   Window (Control/Panel, 居中)
#     PanelBG (TextureRect, 背景图)
#     ... 你放按钮/文字等

@onready var dim: ColorRect = $Dim
@onready var window: Control = $Window

func _ready() -> void:
	# 1) 默认隐藏：主界面启动时不要自动弹出
	hide()

	# 2) 只让“点暗层”关闭
	# 注意：Dim 的 Mouse Filter 需要是 Stop，才能收到 gui_input
	dim.gui_input.connect(_on_dim_gui_input)

	# 3) 防穿透（可选但强烈建议）
	# 如果 Window 内部点击会穿透到 Dim，就把 Window 的 Mouse Filter 设为 Stop
	# 这行代码只是保险：即使你忘了在 Inspector 里改，也能阻止穿透
	window.mouse_filter = Control.MOUSE_FILTER_STOP


# 外部调用：打开弹窗
func open() -> void:
	show()

# 外部调用：关闭弹窗
func close() -> void:
	hide()

# 点击暗层关闭（窗口外）
func _on_dim_gui_input(event: InputEvent) -> void:
	# 只处理鼠标左键按下
	if event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		close()
