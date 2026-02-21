extends Control

@onready var bg: TextureRect = $Bg

# ❌ 不再在这里决定显示哪张图
@export var default_map_id: String = ""

func _ready() -> void:
	print("[MapView] _ready 执行完成，等待外部调用show_map方法")
	# 额外检查Bg节点是否存在
	if bg:
		print("[MapView] Bg TextureRect节点已找到：%s" % bg.name)
	else:
		push_error("[MapView] 未找到Bg TextureRect节点！")
		print("[MapView] MapView的子节点列表：%s" % get_children())
	# 什么都不做，等 MainHub / MapOverlay 来调用 show_map
	pass

func show_map(map_id: String) -> void:
	print("\n[MapView] 开始执行show_map方法 ======================")
	print("[MapView] 接收到的map_id参数：%s" % map_id)
	
	if map_id == "":
		push_error("[MapView] 传入的map_id为空，直接返回")
		print("[MapView] show_map方法结束（参数为空）======================\n")
		return

	# 获取背景路径并打印
	var p := ConfigDb.get_bg_path(map_id)
	print("[MapView] 从ConfigDb获取的背景路径：%s" % p)
	
	if p == "":
		push_error("[MapView] bg_path empty for id: " + map_id)
		print("[MapView] 背景路径为空，无法加载图片")
		print("[MapView] show_map方法结束（路径为空）======================\n")
		return

	# 检查资源是否存在
	if not ResourceLoader.exists(p):
		push_error("[MapView] texture not found: " + p)
		print("[MapView] 背景图片资源不存在，路径：%s" % p)
		print("[MapView] show_map方法结束（资源不存在）======================\n")
		return

	# 加载并设置纹理
	print("[MapView] 开始加载背景图片：%s" % p)
	bg.texture = load(p)
	# 验证是否加载成功（修复：去掉不存在的name属性）
	if bg.texture:
		print("[MapView] 背景图片加载成功！尺寸：%sx%s" % [bg.texture.get_width(), bg.texture.get_height()])
	else:
		push_error("[MapView] 加载纹理后，Bg的texture仍为空！")
	
	print("[MapView] show_map方法执行完成 ======================\n")
