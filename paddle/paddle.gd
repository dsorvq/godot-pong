@tool
class_name Paddle
extends CharacterBody2D

@export var texture: Texture2D:
	set(value):
		texture = value
		if is_node_ready():
			$Sprite2D.texture = texture

@onready var size: Vector2 = $CollisionShape2D.shape.size

var _speed: float
var _min_y: float
var _max_y: float


func _ready() -> void:
	$Sprite2D.texture = texture


func configure(spawn: Vector2, court: Rect2, speed: float) -> void:
	_speed = speed
	_min_y = court.position.y + size.y * 0.5
	_max_y = court.end.y - size.y * 0.5
	position = spawn


func move(intent: float, delta: float) -> void:
	var distance := clampf(intent, -1.0, 1.0) * _speed * delta
	position.y = clampf(position.y + distance, _min_y, _max_y)
