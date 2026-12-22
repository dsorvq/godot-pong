extends CanvasLayer

@onready var _left: Label = $Layout/LeftScore
@onready var _right: Label = $Layout/RightScore
@onready var _winner: Label = $Layout/WinnerMessage


func show_controllers(left: String, right: String) -> void:
	$Layout/LeftName.text = left if left else "Left"
	$Layout/RightName.text = right if right else "Right"


func show_score(left: int, right: int) -> void:
	_left.text = str(left)
	_right.text = str(right)
	# Keep the controller names clear of scores with multiple digits.
	$Layout/LeftName.offset_right = _left.offset_right - _left.get_minimum_size().x - 26
	$Layout/RightName.offset_left = _right.offset_left + _right.get_minimum_size().x + 26


func show_winner(side: Side) -> void:
	_winner.text = "LEFT WINS" if side == SIDE_LEFT else "RIGHT WINS"
	_winner.show()
