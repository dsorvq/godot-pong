class_name HumanController
extends PaddleController

@export var up_action: StringName
@export var down_action: StringName


func get_intent(
		_paddle_position: Vector2, _paddle_size: Vector2,
		_ball_position: Vector2, _ball_velocity: Vector2, _ball_radius: float,
		_court: Rect2, _delta: float
) -> float:
	return Input.get_axis(up_action, down_action)
