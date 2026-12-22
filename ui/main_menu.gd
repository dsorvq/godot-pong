extends Control

signal start_requested(config: MatchConfig)

@export var defaults: MatchConfig = MatchConfig.new()
@export var controllers: Array[PackedScene] = [
	preload("res://controllers/human/player_1.tscn"),
	preload("res://controllers/human/player_2.tscn"),
	preload("res://controllers/ai/easy_ai.tscn"),
	preload("res://controllers/ai/hard_ai.tscn"),
]

@onready var _left: OptionButton = %LeftController
@onready var _right: OptionButton = %RightController
@onready var _rules := {
	&"winning_score": %WinningScore,
	&"serve_delay": %ServeDelay,
	&"paddle_speed": %PaddleSpeed,
	&"ball_speed": %BallSpeed,
	&"minimum_serve_angle": %MinimumServeAngle,
	&"maximum_serve_angle": %MaximumServeAngle,
	&"maximum_bounce_angle": %MaximumBounceAngle,
}


func _ready() -> void:
	# A custom rules resource can also supply controller scenes outside the list.
	for preset in [defaults.left_controller, defaults.right_controller]:
		if preset and not controllers.has(preset):
			controllers.append(preset)
	for picker: OptionButton in [_left, _right]:
		picker.get_popup().min_size.x = int(picker.size.x)
	for scene in controllers:
		var controller: PaddleController = scene.instantiate()
		for picker: OptionButton in [_left, _right]:
			picker.add_item(controller.display_name)
			picker.set_item_metadata(picker.item_count - 1, _hint(controller))
		controller.free()
	_left.item_selected.connect(_update_hints)
	_right.item_selected.connect(_update_hints)
	%MinimumServeAngle.value_changed.connect(func(angle: float):
		%MaximumServeAngle.value = maxf(angle, %MaximumServeAngle.value))
	%MaximumServeAngle.value_changed.connect(func(angle: float):
		%MinimumServeAngle.value = minf(angle, %MinimumServeAngle.value))
	%Reset.pressed.connect(_reset)
	%Start.pressed.connect(_start)
	_reset()


func _hint(controller: PaddleController) -> String:
	if controller is HumanController:
		return "  /  ".join([_key(controller.up_action), _key(controller.down_action)])
	if controller is AIController:
		var tracking: bool = controller.targeting_mode == AIController.TargetingMode.TRACKING
		return "Tracking" if tracking else "Prediction"
	return ""


func _key(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode)
	return ""


func _update_hints(_index: int = 0) -> void:
	_left.get_node("Hint").text = _left.get_selected_metadata()
	_right.get_node("Hint").text = _right.get_selected_metadata()


func _reset() -> void:
	var config := defaults.validated()
	_left.select(controllers.find(config.left_controller))
	_right.select(controllers.find(config.right_controller))
	_update_hints()
	for property in _rules:
		_rules[property].value = config.get(property)
	focus_start()


func focus_start() -> void:
	%Start.grab_focus()


func _start() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		focus.release_focus()
	var config := MatchConfig.new()
	config.left_controller = controllers[_left.selected]
	config.right_controller = controllers[_right.selected]
	for property in _rules:
		config.set(property, _rules[property].value)
	start_requested.emit(config)
