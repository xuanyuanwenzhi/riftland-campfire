extends Control

# 使用 @onready var 确保节点加载并指定正确的类型
@onready var dialogue_box: Control = self  # 脚本挂载在DialogueBox上，self就是根节点
@onready var dialogue_text: Label = $DialogueBG/DialogueText
@onready var click_hint: Label = $ClickHint
@onready var character_avatar_left: TextureRect = $AvatarLeft
@onready var character_avatar_right: TextureRect = $AvatarRight

# 对话数据和控制变量
var current_dialogue_id : String = "novice_tutorial"
var current_dialogue_index : int = 0
var dialogues : Array = []
var current_characters : Dictionary = {}

func _ready() -> void:
	# 确保根节点显示
	self.visible = true  # 强制显示根节点

	# 获取并打印对话数据，用于测试
	load_dialogue(current_dialogue_id)
	show_next_dialogue()  # 显示第一条对话

	# 测试获取的对话内容
	test_dialogue_data()

	# 监听整个页面的点击
	self.connect("gui_input", Callable(self, "_on_gui_input"))  # 监听点击事件

	# 显示对话框
	dialogue_box.visible = true  # 显式显示对话框

# 加载对话数据
func load_dialogue(dialogue_id: String) -> void:
	var config_db = ConfigDb  # 使用单例直接访问
	if config_db.has_dialogue(dialogue_id):
		var dialogue_data = config_db.get_dialogue_entry(dialogue_id)
		dialogues = dialogue_data.get("content", [])
		current_characters = dialogue_data.get("characters", {})
		print("对话加载成功：", dialogues)  # 输出加载的对话内容
	else:
		push_error("对话ID不存在：%s" % dialogue_id)

# 测试：打印获取的对话数据
func test_dialogue_data() -> void:
	if dialogues.size() > 0:
		print("对话内容如下：")
		for dialogue in dialogues:
			print(dialogue.get("text", ""))
	else:
		print("没有找到对话内容！")

# 显示下一条对话
func show_next_dialogue() -> void:
	if current_dialogue_index < dialogues.size():
		var dialogue = dialogues[current_dialogue_index]
		var character_key = dialogue.get("char_key", "")
		var character = current_characters.get(character_key, {})
		
		# 显示对话文本
		dialogue_text.text = dialogue.get("text", "")
		
		# 根据角色选择显示头像
		if character_key == "protagonist":  # 主角
			character_avatar_left.visible = true
			character_avatar_right.visible = false
			# 使用左侧头像
			var avatar_path = character.get("avatar_path", "")
			if avatar_path != "":
				character_avatar_left.texture = load(avatar_path)
		else:  # 其他角色
			character_avatar_left.visible = false
			character_avatar_right.visible = true
			# 使用右侧头像
			var avatar_path = character.get("avatar_path", "")
			if avatar_path != "":
				character_avatar_right.texture = load(avatar_path)

		# 增加等待时间处理（如果有的话）
		var wait_time = dialogue.get("wait_time", 0)
		if wait_time > 0:
			# 等待指定时间后继续显示下一条对话
			var timer = get_tree().create_timer(wait_time)
			timer.connect("timeout", Callable(self, "_on_wait_time_done"))

		# 如果没有等待时间，才允许点击切换
		if wait_time == 0:
			click_hint.visible = true  # 显示点击提示

		current_dialogue_index += 1
	else:
		hide_dialogue_box()  # 如果没有更多对话，隐藏对话框

# 等待时间结束后的回调
func _on_wait_time_done() -> void:
	show_next_dialogue()  # 等待时间结束后切换到下一条对话

# 隐藏对话框
func hide_dialogue_box() -> void:
	dialogue_box.visible = false

# 监听整个页面的点击事件
func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:  # 判断鼠标按下事件
			show_next_dialogue()  # 切换到下一条对话
