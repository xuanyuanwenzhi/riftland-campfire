extends Control

signal closed

@onready var backdrop: Button = $Backdrop

func _ready() -> void:
	backdrop.pressed.connect(close)

func close() -> void:
	visible = false
	closed.emit()
