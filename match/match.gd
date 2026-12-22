class_name PongMatch
extends Node2D

signal score_changed(left: int, right: int)
signal match_ended(winner: Side)

enum State { SERVING, PLAYING, GAME_OVER }

@export var config: MatchConfig = MatchConfig.new()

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
	config = config.validated() if config else MatchConfig.new()
	var top: float = $Playfield/TopWall.position.y
	var bottom: float = $Playfield/BottomWall.position.y
	var width: float = $Playfield/TopWall/CollisionShape2D.shape.size.x
	_court = Rect2(0, top, width, bottom - top)
	_left.configure($Playfield/LeftSpawn.position, _court, config.paddle_speed)
	_right.configure($Playfield/RightSpawn.position, _court, config.paddle_speed)
	_ball.configure(config.ball_speed, config.maximum_bounce_angle, _left, _right)

	_left_driver = _create_controller(config.left_controller, SIDE_LEFT)
	_right_driver = _create_controller(config.right_controller, SIDE_RIGHT)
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
	if config.serve_delay > 0.0:
		_timer.start(config.serve_delay)
	else:
		_serve()


func _serve() -> void:
	if _state != State.SERVING:
		return
	var angle := randf_range(config.minimum_serve_angle, config.maximum_serve_angle)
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
	if _left_score >= config.winning_score or _right_score >= config.winning_score:
		_state = State.GAME_OVER
		set_physics_process(false)
		match_ended.emit(SIDE_LEFT if _left_score >= config.winning_score else SIDE_RIGHT)
	else:
		_prepare_serve(side)
