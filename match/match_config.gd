class_name MatchConfig
extends Resource

@export_group("Controllers")
@export var left_controller: PackedScene = preload("res://controllers/human/player_1.tscn")
@export var right_controller: PackedScene = preload("res://controllers/ai/easy_ai.tscn")

@export_group("Rules")
@export_range(1, 99, 1, "or_greater") var winning_score := 7
@export_range(0, 10, 0.1, "or_greater", "suffix:s") var serve_delay := 1.0

@export_group("Movement")
@export_range(1, 2000, 1, "or_greater", "suffix:px/s") var paddle_speed := 480.0
@export_range(1, 2000, 1, "or_greater", "suffix:px/s") var ball_speed := 560.0

@export_group("Ball Behavior")
@export_range(0, 89.9, 0.1, "degrees") var maximum_bounce_angle := 55.0
@export_range(0.1, 89.9, 0.1, "degrees") var minimum_serve_angle := 10.0
@export_range(0.1, 89.9, 0.1, "degrees") var maximum_serve_angle := 30.0


## Each match owns its rules and instantiates its own controllers from the shared scenes.
func validated() -> MatchConfig:
	var copy := duplicate() as MatchConfig
	copy.winning_score = maxi(winning_score, 1)
	copy.serve_delay = maxf(serve_delay, 0.0)
	copy.paddle_speed = maxf(paddle_speed, 1.0)
	copy.ball_speed = maxf(ball_speed, 1.0)
	copy.maximum_bounce_angle = clampf(maximum_bounce_angle, 0.0, 89.9)
	copy.minimum_serve_angle = clampf(minimum_serve_angle, 0.1, 89.9)
	copy.maximum_serve_angle = clampf(maximum_serve_angle, copy.minimum_serve_angle, 89.9)
	return copy
