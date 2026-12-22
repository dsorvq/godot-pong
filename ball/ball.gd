class_name Ball
extends CharacterBody2D

signal goal_crossed(side: Side)

const MAX_SWEEP := 64.0
const MAX_BOUNCES_PER_TICK := 8

@onready var radius: float = $CollisionShape2D.shape.radius

var _speed: float
var _max_angle: float
var _goal_lines: Vector2
var _left: Paddle
var _right: Paddle
var _last_paddle: Paddle


func configure(speed: float, max_angle: float, left: Paddle, right: Paddle) -> void:
	_speed = speed
	_max_angle = deg_to_rad(max_angle)
	_left = left
	_right = right
	# Goal lines stay fixed if a paddle changes size during play.
	_goal_lines = Vector2(left.position.x - left.size.x * 0.5, right.position.x + right.size.x * 0.5)


func reset(spawn: Vector2) -> void:
	_ignore_paddle(null)
	position = spawn
	velocity = Vector2.ZERO


func serve(toward: Side, angle_degrees: float) -> void:
	var direction := -1.0 if toward == SIDE_LEFT else 1.0
	_redirect(direction, deg_to_rad(angle_degrees))


func advance(delta: float) -> void:
	_resolve_overlap(_left if velocity.x < 0 else _right)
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
		var paddle := hit.get_collider() as Paddle
		if paddle:
			_hit_paddle(paddle)
		else:
			velocity.y = -velocity.y

	if velocity.x < 0 and position.x + radius <= _goal_lines.x:
		goal_crossed.emit(SIDE_LEFT)
	elif velocity.x > 0 and position.x - radius >= _goal_lines.y:
		goal_crossed.emit(SIDE_RIGHT)


func _resolve_overlap(paddle: Paddle) -> void:
	# A moving paddle may already overlap the ball. Resolve from the original
	# center before physics recovery can push a missed ball back onto the face.
	if paddle == _last_paddle:
		return
	var half_size := paddle.size * 0.5
	var offset := position - paddle.position
	var closest := offset.clamp(-half_size, half_size)
	if offset.distance_squared_to(closest) <= radius * radius:
		_hit_paddle(paddle)


func _hit_paddle(paddle: Paddle) -> void:
	# Only the opposite paddle can play the next shot. This also lets the
	# ball escape if a moving paddle closes the gap against a wall.
	_ignore_paddle(paddle)
	var direction := 1.0 if paddle == _left else -1.0
	var offset := position - paddle.position
	var half_size := paddle.size * 0.5
	if offset.x * direction < half_size.x:
		return # The center has passed the inner face.
	var fraction := offset.y / half_size.y
	# A grazing hit can put the ball's center beyond the end of the face.
	# Taper those returns so repeated corner clips don't lock to one angle.
	if absf(fraction) > 1.0:
		fraction = 1.0 / fraction
	_redirect(direction, fraction * _max_angle)


func _ignore_paddle(body: Paddle) -> void:
	if _last_paddle:
		remove_collision_exception_with(_last_paddle)
	_last_paddle = body
	if body:
		add_collision_exception_with(body)


func _redirect(direction: float, angle: float) -> void:
	velocity = Vector2(direction * cos(angle), sin(angle)) * _speed
