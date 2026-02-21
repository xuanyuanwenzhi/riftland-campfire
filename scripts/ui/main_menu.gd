extends Control

@onready var btn_start: TextureButton = $BtnStart
@onready var btn_settings: TextureButton = $BtnSettings
@onready var settings_overlay: Control = $SettingsOverlay

var _start_base_pos: Vector2
var _settings_base_pos: Vector2

func _ready() -> void:
	# 开始按钮
	_start_base_pos = btn_start.position
	btn_start.button_down.connect(_on_start_down)
	btn_start.button_up.connect(_on_start_up)
	btn_start.pressed.connect(_on_start_pressed)

	# 设置按钮
	_settings_base_pos = btn_settings.position
	btn_settings.button_down.connect(_on_settings_down)
	btn_settings.button_up.connect(_on_settings_up)
	btn_settings.pressed.connect(_on_settings_pressed)

func _on_start_down() -> void:
	btn_start.position = _start_base_pos + Vector2(0, 6)
	btn_start.modulate = Color(0.8, 0.8, 0.8, 1.0)

func _on_start_up() -> void:
	btn_start.position = _start_base_pos
	btn_start.modulate = Color(1, 1, 1, 1)

func _on_start_pressed() -> void:
	await get_tree().create_timer(0.05).timeout
	SceneTransition.change_scene("res://scenes/ui/SaveSelect.tscn")

func _on_settings_down() -> void:
	btn_settings.position = _settings_base_pos + Vector2(0, 6)
	btn_settings.modulate = Color(0.8, 0.8, 0.8, 1.0)

func _on_settings_up() -> void:
	btn_settings.position = _settings_base_pos
	btn_settings.modulate = Color(1, 1, 1, 1)

func _on_settings_pressed() -> void:
	await get_tree().create_timer(0.05).timeout
	settings_overlay.open()
