extends Control
# NewGameOverlay：输入用户名 -> 创建新存档 -> 写入 user://data/saves/xxxx.json
# 需要你已经把 save_manager.gd 加进 Autoload，并命名为 SaveManager

@onready var dim: ColorRect = $Dim
@onready var name_line: LineEdit = $PanelRoot/Center/Content/NameLine
@onready var btn_ok: TextureButton = $PanelRoot/Center/Content/BtnOk

func _ready() -> void:
	# 默认隐藏：只有点“新的开始”才显示
	hide()

	# 点灰色遮罩关闭
	dim.gui_input.connect(_on_dim_gui_input)

	# 点确定
	btn_ok.pressed.connect(_on_ok_pressed)

func open() -> void:
	show()
	# 打开时让输入框直接能打字
	name_line.text = ""
	name_line.grab_focus()

func close() -> void:
	hide()

func _on_dim_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		close()

func _on_ok_pressed() -> void:
	var username := name_line.text.strip_edges()
	if username.is_empty():
		return

	# 1) 生成新存档字典
	var save_data := SaveManager.create_new_save(username)

	# 2) 写入 user://data/saves/<8位id>.json
	var path := SaveManager.write_save(save_data)

	# 3) 输出验证（可留着，也可删）
	print("新存档写入(user路径)：", path)
	print("是否真的存在：", FileAccess.file_exists(path))

	close()
