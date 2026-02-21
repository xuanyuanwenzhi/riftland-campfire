extends Control

@onready var lbl_name: Label = $HUD/PlayerBadge/TextArea/Col/LblName
@onready var lbl_lv: Label = $HUD/PlayerBadge/TextArea/Col/LblLv

@onready var btn_map: TextureButton = $HUD/MapWidget/BtnMap
@onready var lbl_map_name: Label = $HUD/MapWidget/LblMapName

# 新正确路径（对应你的场景结构：MainHub → MapRoot → MapView）
@export var map_view_path: NodePath = "MapRoot/MapView"

const MAP_OVERLAY_SCENE: PackedScene = preload("res://scenes/ui/MapOverlay.tscn")
var _map_overlay: Control = null

# ✅ 两个兜底地图
const MAP_ID_CAMP := "center_simple_town_camp_01"
const MAP_ID_SQUARE := "center_simple_town_square_01"

func _ready() -> void:
	# 日志：初始化开始
	print("[MainHub] _ready 开始执行")
	_refresh_badge()
	GameState.save_loaded.connect(func(_d): 
		print("[MainHub] 检测到存档加载完成，刷新徽章")
		_refresh_badge()
	)

	# ✅ 地图 UI：启动就刷新一次
	print("[MainHub] 初始化时调用 _refresh_map_ui")
	_refresh_map_ui()

	# ✅ 如果运行时地图 id 变了（以后切图用得上），MainHub 自动更新
	GameState.runtime_changed.connect(_on_runtime_changed)

	btn_map.pressed.connect(_on_map_pressed)

	_map_overlay = MAP_OVERLAY_SCENE.instantiate() as Control
	_map_overlay.visible = false
	add_child(_map_overlay)
	print("[MainHub] 地图遮罩层初始化完成")

	if _map_overlay.has_signal("closed"):
		_map_overlay.connect("closed", Callable(self, "_on_map_overlay_closed"))
		print("[MainHub] 地图遮罩层 closed 信号已连接")

func _refresh_badge() -> void:
	print("[MainHub] 开始刷新玩家徽章信息")
	if not GameState.has_save():
		lbl_name.text = "未加载存档"
		lbl_lv.text = ""
		print("[MainHub] 无存档数据，徽章显示：未加载存档")
		return

	lbl_name.text = GameState.get_player_name()
	lbl_lv.text = "Lv.%d" % GameState.get_level()
	print("[MainHub] 徽章刷新完成 - 玩家名：%s，等级：%s" % [lbl_name.text, lbl_lv.text])

# -------------------------
# ✅ 地图刷新：中文名 + 背景（核心日志添加区）
# -------------------------
func _refresh_map_ui() -> void:
	print("\n[MainHub] 开始刷新地图UI ======================")
	# 0) 读取进度（如果你字段名不是 main_story_progress，就改这里）
	var game: Dictionary = GameState.get_game()
	var progress: int = int(game.get("main_story_progress", 0))
	print("[MainHub] 读取到游戏进度：%d（默认值0）" % progress)
	print("[MainHub] 原始游戏数据字典：%s" % game)

	# 1) 决定应该显示哪个 map_id
	var id: String = GameState.get_current_map_id()
	print("[MainHub] 从GameState获取的原始map_id：%s" % id)

	# ✅ 进度没到 3：强制营地
	if progress < 3:
		print("[MainHub] 游戏进度<%d，触发强制营地逻辑" % 3)
		if id != MAP_ID_CAMP:
			id = MAP_ID_CAMP
			GameState.set_current_map_id(id)
			print("[MainHub] 原map_id不是营地，已强制设置为：%s" % MAP_ID_CAMP)
		else:
			print("[MainHub] 原map_id已是营地，无需修改")
	else:
		# ✅ 进度 >= 3：正常逻辑，id 为空才兜底到小镇广场
		print("[MainHub] 游戏进度>=%d，进入小镇广场逻辑" % 3)
		if id == "":
			id = MAP_ID_SQUARE
			GameState.set_current_map_id(id)
			print("[MainHub] 原map_id为空，已兜底设置为：%s" % MAP_ID_SQUARE)
		else:
			print("[MainHub] 原map_id不为空，保留：%s" % id)

	# 最终确定的map_id
	print("[MainHub] 最终确定要显示的map_id：%s" % id)

	# 2) 设置顶部标签中文
	var name_cn: String = str(ConfigDb.get_sub_map_name(id))
	print("[MainHub] 从ConfigDb获取sub_map_name：%s" % name_cn)
	if name_cn == "":
		# 如果你的 json 字段名不叫 sub_map，就会为空；先兜底显示 chapter
		name_cn = str(ConfigDb.get_chapter(id))
		print("[MainHub] sub_map_name为空，尝试获取chapter：%s" % name_cn)
	if name_cn == "":
		name_cn = "未知区域"
		print("[MainHub] chapter也为空，兜底显示：未知区域")
	lbl_map_name.text = name_cn
	print("[MainHub] 地图名称标签已设置为：%s" % lbl_map_name.text)

	# 3) 通知 MapView 换背景
	print("[MainHub] 开始尝试获取MapView节点，路径：%s" % map_view_path)
	var mv := get_node_or_null(map_view_path)
	if mv != null:
		print("[MainHub] 成功获取MapView节点：%s" % mv.name)
		if mv.has_method("show_map"):
			print("[MainHub] MapView节点存在show_map方法，开始调用，参数：%s" % id)
			mv.call("show_map", id)
			print("[MainHub] show_map方法调用完成")
		else:
			push_error("[MainHub] MapView节点不存在show_map方法！")
			print("[MainHub] MapView节点的所有方法：%s" % mv.get_method_list())
	else:
		push_error("[MainHub] 无法找到MapView节点！路径：%s" % map_view_path)
		print("[MainHub] MainHub的子节点列表：%s" % get_children())
	
	print("[MainHub] 地图UI刷新结束 ======================\n")

func _on_runtime_changed(key: String, _value: Variant) -> void:
	print("[MainHub] 检测到GameState运行时数据变化 - key：%s" % key)
	if key == "current_map_id":
		print("[MainHub] 变化的key是current_map_id，触发地图UI刷新")
		_refresh_map_ui()

# -------------------------
# 地图按钮：遮罩开关
# -------------------------
func _on_map_pressed() -> void:
	print("[MainHub] 地图按钮被点击")
	if _map_overlay == null:
		print("[MainHub] 地图遮罩层未初始化，返回")
		return

	_map_overlay.visible = not _map_overlay.visible
	print("[MainHub] 地图遮罩层可见性切换为：%s" % _map_overlay.visible)
	if _map_overlay.visible:
		_map_overlay.z_index = 999
		print("[MainHub] 地图遮罩层层级设置为999")

func _on_map_overlay_closed() -> void:
	if _map_overlay:
		_map_overlay.visible = false
		print("[MainHub] 地图遮罩层已关闭，可见性设为false")
