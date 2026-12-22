@tool
extends Node2D

const CENTER := Vector2(576, 324)
const LINE := Color("364563")
const WARM := Color("ff905f")
const COOL := Color("699dff")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, CENTER * 2), Color("0c1121"))
	for x in range(16, 1152, 32):
		for y in range(4, 648, 32):
			draw_circle(Vector2(x, y), 1.0, Color("a6c2ff15"), true, -1.0, true)

	draw_dashed_line(Vector2(576, 0), Vector2(576, 648), LINE, 2.0, 12.0)
	draw_circle(CENTER, 103, LINE, false, 2.0, true)
	draw_circle(CENTER, 38, Color("1d2b46"), true, -1.0, true)
	draw_circle(CENTER, 38, LINE, false, 1.5, true)
	for direction in [-1, 1]:
		var color := WARM if direction == -1 else COOL
		var goal := CENTER + Vector2(direction * 544, 0)
		var arc_start := -PI / 2 if direction == -1 else PI / 2
		draw_arc(goal, 176, arc_start, arc_start + PI, 96, Color(color, 0.23), 2, true)
		draw_line(goal - Vector2(0, 324), goal + Vector2(0, 324), Color(color, 0.26), 2)
		draw_circle(goal - Vector2(direction * 112, 0), 4, Color(color, 0.38), true, -1, true)
		for edge in [0, 648]:
			var corner := Vector2(goal.x, edge)
			draw_line(corner, Vector2(576, edge), LINE, 6)
			draw_line(corner, corner - Vector2(direction * 168, 0), color, 6)
		for y in [-176, 0, 176]:
			var tick := goal + Vector2(0, y)
			draw_line(tick + Vector2(direction * 12, 0), tick, color, 2)
