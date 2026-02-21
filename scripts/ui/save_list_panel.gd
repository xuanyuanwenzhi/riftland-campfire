extends Panel

signal save_selected(save_data: Dictionary)
signal closed

@onready var save_list: VBoxContainer = $Content/Scroll/Margin/SaveList
@onready var backdrop: Button = $Backdrop

var slot_scene := preload("res://scenes/ui/SaveSlot.tscn")

func _ready() -> void:
	# 点空白处关闭
	backdrop.pressed.connect(close)
	backdrop.pressed.connect(func():
		print("[SLP] backdrop pressed")
		close()
	)

func close() -> void:
	visible = false
	closed.emit()

func refresh() -> void:
	_clear()

	var saves: Array[Dictionary] = SaveManager.list_saves()
	for s in saves:
		var slot = slot_scene.instantiate()
		save_list.add_child(slot)
		slot.set_save_data(s)
		slot.chosen.connect(func(data):
			save_selected.emit(data)
		)

func _clear() -> void:
	for c in save_list.get_children():
		c.queue_free()
