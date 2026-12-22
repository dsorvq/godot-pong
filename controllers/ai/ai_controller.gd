class_name AIController
extends PaddleController

enum TargetingMode { TRACKING, PREDICTION }

@export var targeting_mode := TargetingMode.TRACKING
@export_range(0, 2, 0.01, "suffix:s") var reaction_interval := 0.25
@export_range(0, 1, 0.01) var movement_limit := 0.65
@export_range(0, 100, 1, "suffix:px") var target_tolerance := 18.0
@export var return_to_center := false
@export_range(0, 30, 0.5, "degrees") var prediction_error := 0.0

var _time_to_sample := 0.0
var _target_y := 0.0
var _has_intercept := false


func reset() -> void:
	_time_to_sample = 0.0
	_target_y = 0.0
	_has_intercept = false


func get_intent(
		paddle_position: Vector2, paddle_size: Vector2,
		ball_position: Vector2, ball_velocity: Vector2, ball_radius: float,
		court: Rect2, delta: float
) -> float:
	_time_to_sample -= delta
	if _time_to_sample <= 0.0 or is_zero_approx(_time_to_sample):
		_time_to_sample = reaction_interval
		var incoming_x := -1.0 if side == SIDE_LEFT else 1.0
		if targeting_mode == TargetingMode.TRACKING:
			_target_y = ball_position.y
		elif ball_velocity.x * incoming_x <= 0.0:
			_has_intercept = false
			_target_y = court.get_center().y if return_to_center else paddle_position.y
		elif not _has_intercept:
			# Keep one estimate through wall rebounds, including its aiming error.
			var contact_x := paddle_position.x - incoming_x * (paddle_size.x * 0.5 + ball_radius)
			_target_y = _predict_y(contact_x, ball_position, ball_velocity, ball_radius, court)
			_has_intercept = true

	var offset := _target_y - paddle_position.y
	return 0.0 if absf(offset) <= target_tolerance else signf(offset) * movement_limit


func _predict_y(
		contact_x: float, ball_position: Vector2, ball_velocity: Vector2,
		ball_radius: float, court: Rect2
) -> float:
	var distance := absf(contact_x - ball_position.x)
	var angle := atan2(ball_velocity.y, absf(ball_velocity.x))
	# Favor small mistakes while still allowing the full configured error.
	angle += deg_to_rad(prediction_error) * (randf() - randf())
	angle = clampf(angle, -deg_to_rad(89.9), deg_to_rad(89.9))
	var projected_y := ball_position.y + distance * tan(angle)
	# Fold the straight projection between the two limits of the ball's center.
	var top := court.position.y + ball_radius
	return top + pingpong(projected_y - top, court.size.y - 2.0 * ball_radius)
