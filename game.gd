extends Node

const MATCH := preload("res://match/match.tscn")

@onready var _menu := $MainMenu
@onready var _back: Button = $Actions/Back
@onready var _results: HBoxContainer = $Actions/Results

var _match: PongMatch


func _ready() -> void:
	_menu.start_requested.connect(_start)
	_back.pressed.connect(_return_to_menu)
	_results.get_node("MainMenu").pressed.connect(_return_to_menu)
	_results.get_node("Rematch").pressed.connect(func(): _start(_match.config))


func _start(config: MatchConfig) -> void:
	_close_match()
	_menu.hide()
	_back.show()
	_match = MATCH.instantiate()
	_match.config = config
	_match.match_ended.connect(_on_match_ended)
	add_child(_match)


func _on_match_ended(_winner: Side) -> void:
	_back.hide()
	_results.show()
	_results.get_node("Rematch").grab_focus()


func _close_match() -> void:
	_results.hide()
	if _match:
		remove_child(_match)
		_match.queue_free()
		_match = null


func _return_to_menu() -> void:
	_close_match()
	_back.hide()
	_menu.show()
	_menu.focus_start()


func _unhandled_input(event: InputEvent) -> void:
	if _match and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_return_to_menu()
