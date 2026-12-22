@tool
class_name Paddle
extends StaticBody2D

@export var texture: Texture2D:
	set(value):
		texture = value
		if is_node_ready():
			_update_sprite()

@export var size: Vector2:
	get:
		return _shape.size if _shape else size
	set(value):
		value = value.max(Vector2.ONE)
		if _shape:
			_shape.size = value
		else:
			size = value

var _shape: RectangleShape2D
var _speed: float
var _court: Rect2


func _ready() -> void:
	# Scene overrides arrive before the child collider is available.
	var initial_size := size
	_shape = $CollisionShape2D.shape
	if initial_size != Vector2.ZERO:
		_shape.size = initial_size
	_shape.changed.connect(_update_sprite)
	_update_sprite()


func _update_sprite() -> void:
	$Sprite2D.texture = texture
	if texture:
		$Sprite2D.scale = size / texture.get_size()


func configure(spawn: Vector2, court: Rect2, speed: float) -> void:
	_speed = speed
	_court = court
	position = spawn


func move(intent: float, delta: float) -> void:
	var distance := clampf(intent, -1.0, 1.0) * _speed * delta
	var half_height := size.y * 0.5
	position.y = clampf(position.y + distance,
			_court.position.y + half_height, _court.end.y - half_height)
	# The ball sweeps against this new position later in the same physics tick.
	force_update_transform()
