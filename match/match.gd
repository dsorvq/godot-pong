extends Node2D

signal score_changed(left: int, right: int)
signal match_ended(winner: Side)

enum State { SERVING, PLAYING, GAME_OVER }

@export_group("Controllers")
@export var left_controller: PackedScene
@export var right_controller: PackedScene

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

@onready var _left: Paddle = $LeftPaddle
@onready var _right: Paddle = $RightPaddle
@onready var _ball: Ball = $Ball
@onready var _timer: Timer = $ServeTimer
@onready var _spawn: Vector2 = $Playfield/BallSpawn.position

var _court: Rect2
var _left_driver: PaddleController
var _right_driver: PaddleController
var _state := State.SERVING
var _serve_toward: Side
var _left_score := 0
var _right_score := 0


func _ready() -> void:
	_validate_settings()
	var top: float = $Playfield/TopWall.position.y
	var bottom: float = $Playfield/BottomWall.position.y
	var width: float = $Playfield/TopWall/CollisionShape2D.shape.size.x
	_court = Rect2(0, top, width, bottom - top)
	_left.configure($Playfield/LeftSpawn.position, _court, paddle_speed)
	_right.configure($Playfield/RightSpawn.position, _court, paddle_speed)
	var goals := Vector2(_left.position.x - _left.size.x * 0.5, _right.position.x + _right.size.x * 0.5)
	_ball.configure(ball_speed, maximum_bounce_angle, goals, _left.size)

	_left_driver = _create_controller(left_controller, SIDE_LEFT)
	_right_driver = _create_controller(right_controller, SIDE_RIGHT)
	if not _left_driver or not _right_driver:
		set_physics_process(false)
		return

	_ball.goal_crossed.connect(_on_goal_crossed)
	_timer.timeout.connect(_serve)
	score_changed.connect($HUD.show_score)
	match_ended.connect($HUD.show_winner)
	$HUD.show_controllers(_left_driver.display_name, _right_driver.display_name)
	score_changed.emit(_left_score, _right_score)
	_ball.reset(_spawn)
	_prepare_serve(SIDE_LEFT if randi_range(0, 1) == 0 else SIDE_RIGHT)


func _validate_settings() -> void:
	winning_score = maxi(winning_score, 1)
	serve_delay = maxf(serve_delay, 0.0)
	paddle_speed = maxf(paddle_speed, 1.0)
	ball_speed = maxf(ball_speed, 1.0)
	maximum_bounce_angle = clampf(maximum_bounce_angle, 0.0, 89.9)
	minimum_serve_angle = clampf(minimum_serve_angle, 0.1, 89.9)
	maximum_serve_angle = clampf(maximum_serve_angle, minimum_serve_angle, 89.9)


func _create_controller(preset: PackedScene, side: Side) -> PaddleController:
	var instance := preset.instantiate() if preset else null
	var node_name := "LeftController" if side == SIDE_LEFT else "RightController"
	if not instance is PaddleController:
		push_error("%s requires a scene with a PaddleController root." % node_name)
		if instance:
			instance.free()
		return null
	instance.name = node_name
	instance.side = side
	add_child(instance)
	return instance


func _physics_process(delta: float) -> void:
	# Both decisions observe the same frame, before either paddle moves.
	var left_intent := _intent(_left_driver, _left, delta)
	var right_intent := _intent(_right_driver, _right, delta)
	_left.move(left_intent, delta)
	_right.move(right_intent, delta)
	if _state == State.PLAYING:
		_ball.advance(delta)


func _intent(controller: PaddleController, paddle: Paddle, delta: float) -> float:
	return controller.get_intent(paddle.position, paddle.size, _ball.position,
			_ball.velocity, _ball.radius, _court, delta)


func _prepare_serve(toward: Side) -> void:
	_state = State.SERVING
	_serve_toward = toward
	_left_driver.reset()
	_right_driver.reset()
	if serve_delay > 0.0:
		_timer.start(serve_delay)
	else:
		_serve()


func _serve() -> void:
	if _state != State.SERVING:
		return
	var angle := randf_range(minimum_serve_angle, maximum_serve_angle)
	_ball.serve(_serve_toward, angle if randi_range(0, 1) else -angle)
	_state = State.PLAYING


func _on_goal_crossed(side: Side) -> void:
	if _state != State.PLAYING:
		return
	if side == SIDE_LEFT:
		_right_score += 1
	else:
		_left_score += 1

	_ball.reset(_spawn)
	score_changed.emit(_left_score, _right_score)
	if _left_score >= winning_score or _right_score >= winning_score:
		_state = State.GAME_OVER
		set_physics_process(false)
		match_ended.emit(SIDE_LEFT if _left_score >= winning_score else SIDE_RIGHT)
	else:
		_prepare_serve(side)
