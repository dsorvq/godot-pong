@tool
extends Node2D

const LEFT := preload("res://left.png")
const RIGHT := preload("res://right.png")
const BALL := preload("res://ball.png")
const WARM := Color("ff9765")
const COOL := Color("75a6ff")

# Each row is a strip of 12 x 10 pixel tiles.
const LOGO := [
	"111110 011110 110011 011110",
	"110011 110011 111011 110011",
	"110011 110011 111111 110000",
	"111110 110011 111111 110111",
	"110000 110011 110111 110011",
	"110000 110011 110011 110011",
	"110000 011110 110011 011110",
]


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 648), Color("0c1121"))
	for x in range(16, 1152, 32):
		for y in range(4, 648, 32):
			draw_circle(Vector2(x, y), 1.0, Color("a6c2ff15"), true, -1.0, true)
	for side in [-1, 1]:
		var color := WARM if side < 0 else COOL
		var goal := Vector2(576 + side * 544, 324)
		draw_line(goal - Vector2(0, 324), goal + Vector2(0, 324), Color(color, 0.25), 2)
		for y in [0, 648]:
			var edge := Vector2(goal.x, y)
			draw_line(edge, Vector2(576, y), Color("364563"), 6)
			draw_line(edge, edge - Vector2(side * 168, 0), color, 6)
		var arc_start := -PI / 2 if side < 0 else PI / 2
		draw_arc(goal, 99, arc_start, arc_start + PI, 64, Color(color, 0.32), 2, true)
		draw_texture(LEFT if side < 0 else RIGHT, goal - Vector2(0 if side < 0 else 17, 60))
		for i in 3:
			var length := 94 - i * 22
			var point := Vector2(576 + side * 170, 67 + i * 11)
			draw_line(point, point + Vector2(side * length, 0), Color(color, 1.0 - i * 0.24), 5)

	_draw_logo(49, Color("435680"))
	_draw_logo(43, Color("f5f8ff"))
	draw_texture_rect(BALL, Rect2(526, 70, 16, 16), false)


func _draw_logo(y: int, color: Color) -> void:
	for row in LOGO.size():
		for column in LOGO[row].length():
			if LOGO[row][column] == "1":
				draw_rect(Rect2(414 + column * 12, y + row * 10, 12, 10), color)
