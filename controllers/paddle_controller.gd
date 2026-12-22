@abstract
class_name PaddleController
extends Node

@export var display_name := ""

var side: Side = SIDE_LEFT


## Return vertical movement in [-1, 1] from a snapshot of the court.
@abstract
func get_intent(
		paddle_position: Vector2, paddle_size: Vector2,
		ball_position: Vector2, ball_velocity: Vector2, ball_radius: float,
		court: Rect2, delta: float
) -> float


func reset() -> void:
	pass
