class_name Ball
extends CharacterBody2D

signal goal_crossed(side: Side)

const PADDLE_LAYER := 2
const MAX_SWEEP := 64.0
const MAX_BOUNCES_PER_TICK := 8

@onready var radius: float = $CollisionShape2D.shape.radius

var _speed: float
var _max_angle: float
var _goal_lines: Vector2
var _paddle_half_size: Vector2
var _last_paddle: PhysicsBody2D


func configure(speed: float, max_angle: float, goals: Vector2, paddle_size: Vector2) -> void:
	_speed = speed
	_max_angle = deg_to_rad(max_angle)
	_goal_lines = goals
	_paddle_half_size = paddle_size * 0.5


func reset(spawn: Vector2) -> void:
	_ignore_paddle(null)
	position = spawn
	velocity = Vector2.ZERO


func serve(toward: Side, angle_degrees: float) -> void:
	var direction := -1.0 if toward == SIDE_LEFT else 1.0
	_redirect(direction, deg_to_rad(angle_degrees))


func advance(delta: float) -> void:
	# Short sweeps keep the physics engine's contact precision at high speeds.
	var remaining := velocity.length() * delta
	var bounces := 0
	while remaining > 0.0 and bounces < MAX_BOUNCES_PER_TICK:
		var distance := minf(remaining, MAX_SWEEP)
		remaining -= distance
		var hit := move_and_collide(velocity.normalized() * distance, false, 0.001)
		if not hit:
			continue
		remaining += hit.get_remainder().length()
		bounces += 1
		var body := hit.get_collider() as PhysicsBody2D
		if body.get_collision_layer_value(PADDLE_LAYER):
			_hit_paddle(body)
		else:
			velocity.y = -velocity.y

	if velocity.x < 0 and position.x + radius <= _goal_lines.x:
		goal_crossed.emit(SIDE_LEFT)
	elif velocity.x > 0 and position.x - radius >= _goal_lines.y:
		goal_crossed.emit(SIDE_RIGHT)


func _hit_paddle(body: PhysicsBody2D) -> void:
	# Only the opposite paddle can play the next shot. This also lets the
	# ball escape if a moving paddle closes the gap against a wall.
	_ignore_paddle(body)
	var midcourt := (_goal_lines.x + _goal_lines.y) * 0.5
	var direction := 1.0 if body.position.x < midcourt else -1.0
	var offset := position - body.position
	if offset.x * direction < _paddle_half_size.x:
		return # The center has passed the inner face.
	var fraction := offset.y / _paddle_half_size.y
	# A grazing hit can put the ball's center beyond the end of the face.
	# Taper those returns so repeated corner clips don't lock to one angle.
	if absf(fraction) > 1.0:
		fraction = 1.0 / fraction
	_redirect(direction, fraction * _max_angle)


func _ignore_paddle(body: PhysicsBody2D) -> void:
	if _last_paddle:
		remove_collision_exception_with(_last_paddle)
	_last_paddle = body
	if body:
		add_collision_exception_with(body)


func _redirect(direction: float, angle: float) -> void:
	velocity = Vector2(direction * cos(angle), sin(angle)) * _speed
