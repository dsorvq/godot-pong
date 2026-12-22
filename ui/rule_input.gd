@tool
extends SpinBox

@export var caption: String:
	set(value):
		caption = value
		if is_node_ready():
			$Caption.text = caption


func _ready() -> void:
	$Caption.text = caption
	if Engine.is_editor_hint():
		return
	get_line_edit().accessibility_name = caption
	# Commit before a click on Start or a step button reads the current value.
	get_line_edit().focus_exited.connect(apply)
	$Minus.accessibility_name = "Decrease " + caption
	$Plus.accessibility_name = "Increase " + caption
	$Minus.pressed.connect(_adjust.bind(-1))
	$Plus.pressed.connect(_adjust.bind(1))


func _adjust(direction: int) -> void:
	# Keep fine precision for typed values and use larger steps for the buttons.
	value += direction * (custom_arrow_step if custom_arrow_step > 0 else step)
