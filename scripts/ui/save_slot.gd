extends Button

signal chosen(save_data: Dictionary)

var save_data: Dictionary = {}

@onready var lbl_name: Label = $Pad/Texts/HBoxContainer/LblName
@onready var lbl_id: Label = $Pad/Texts/HBoxContainer/LblId
@onready var lbl_created: Label = $Pad/Texts/HBoxContainer2/LblCreated
@onready var lbl_last: Label = $Pad/Texts/HBoxContainer2/LblLast

func _ready() -> void:
	pressed.connect(func():
		chosen.emit(save_data)
	)

func set_save_data(s: Dictionary) -> void:
	save_data = s

	var acc: Dictionary = {}
	if s.has("account") and typeof(s["account"]) == TYPE_DICTIONARY:
		acc = s["account"] as Dictionary

	lbl_name.text = str(acc.get("player_name", "Unnamed"))
	lbl_id.text = "ID: " + str(acc.get("save_id", ""))

	var created: int = int(acc.get("created_at", 0))
	var last: int = int(acc.get("updated_at", created))

	lbl_created.text = "创建: " + _fmt_time(created)
	lbl_last.text = "最近: " + _fmt_time(last)

func _fmt_time(t: int) -> String:
	if t <= 0:
		return "-"
	var dt := Time.get_datetime_dict_from_unix_time(t) # 你存的是秒
	return "%04d-%02d-%02d %02d:%02d" % [dt.year, dt.month, dt.day, dt.hour, dt.minute]
