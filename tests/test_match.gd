## After import run tests/run.sh or godot --headless --fixed-fps 60 -s tests/test_match.gd
extends SceneTree

## A script error can abort just one test and let the next test run.
class ErrorMonitor extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


const STEP := 1.0 / 60.0
const CENTER := Vector2(576, 324)
const PADDLE_SIZE := Vector2(17, 120)
const P1 := "res://controllers/human/player_1.tscn"
const P2 := "res://controllers/human/player_2.tscn"
const EASY := "res://controllers/ai/easy_ai.tscn"
const HARD := "res://controllers/ai/hard_ai.tscn"
const PRESETS := [P1, P2, EASY, HARD]

var failures := 0
var checks := 0
var match_scene: PackedScene


func _initialize() -> void:
	# An interrupted coroutine may never return to the summary.
	create_timer(30.0).timeout.connect(func():
		printerr("Test run timed out")
		quit(1)
	)
	_run.call_deferred()


func _run() -> void:
	var errors := ErrorMonitor.new()
	OS.add_logger(errors)
	var main: String = ProjectSettings.get_setting("application/run/main_scene", "")
	_check(not main.is_empty(), "A main scene is configured")
	if not main.is_empty():
		match_scene = load(main)
		_check(match_scene != null, "The main scene loads")
	if match_scene:
		await _test_default_match()
		_test_presets()
		_test_input_and_limits()
		_test_ai()
		_test_rebounds()
		_test_unequal_paddles()
		await _test_moving_edges()
		await _test_late_paddle(Vector2(58, 15), Vector2(-560, 0), 99, "p1_up")
		await _test_late_paddle(Vector2(44, 627), Vector2(-506, 239), 554, "p1_down")
		_test_goals()
		await _test_serving_and_victory()
	OS.remove_logger(errors)
	failures += errors.count
	print("%d checks, %d failures (%d unexpected errors)" % [checks, failures, errors.count])
	quit(1 if failures else 0)


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)


func _game(left := P1, right := P2, target := 7, delay := 0.0, right_size := PADDLE_SIZE) -> Node:
	var game := match_scene.instantiate()
	game.left_controller = load(left)
	game.right_controller = load(right)
	game.winning_score = target
	game.serve_delay = delay
	# These fixtures use specific contact coordinates, independent of Inspector overrides.
	game.get_node("LeftPaddle").size = PADDLE_SIZE
	game.get_node("RightPaddle").size = right_size
	root.add_child(game)
	return game


func _test_default_match() -> void:
	# Exercise the shipped presets and serve timer without fixture overrides.
	var game := match_scene.instantiate()
	root.add_child(game)
	var ball := game.get_node("Ball")
	var start: Vector2 = ball.position
	_check(game.is_physics_processing() and game.has_node("LeftController")
			and game.has_node("RightController"), "Default match starts with both controllers")
	for actor in [game.get_node("LeftPaddle"), game.get_node("RightPaddle"), ball]:
		var sprite: Sprite2D = actor.get_node("Sprite2D")
		var filename := String(actor.name).to_lower().trim_suffix("paddle")
		_check(sprite.texture.resource_path == "res://%s.png" % filename, "Texture for " + filename)
		var collider_size: Vector2 = actor.get_node("CollisionShape2D").shape.get_rect().size
		_check(collider_size.is_equal_approx(sprite.texture.get_size() * sprite.scale),
				"Collider matches " + filename)
	for i in ceili(game.serve_delay / STEP) + 5:
		await physics_frame
		if ball.position != start:
			break
	_check(ball.position != start, "Default match serves and moves the ball")
	game.free()


func _test_presets() -> void:
	for left in PRESETS:
		for right in PRESETS:
			var game := _game(left, right)
			var a := game.get_node("LeftController")
			var b := game.get_node("RightController")
			_check(a.scene_file_path == left and b.scene_file_path == right
					and a != b and a.side == SIDE_LEFT and b.side == SIDE_RIGHT,
					"Independent controllers: %s vs %s" % [left, right])
			game._physics_process(STEP)
			game.free()


func _test_input_and_limits() -> void:
	var bindings := {"p1_up": KEY_W, "p1_down": KEY_S, "p2_up": KEY_UP, "p2_down": KEY_DOWN}
	for action in bindings:
		var event := InputEventKey.new()
		event.physical_keycode = bindings[action]
		_check(InputMap.action_has_event(action, event), "Physical key for " + action)
	var game := _game(P1, P2, 7, 1.0)
	var left := game.get_node("LeftPaddle")
	var right := game.get_node("RightPaddle")
	_check(left.scene_file_path == right.scene_file_path, "Reused paddle scene")
	Input.action_press("p1_up")
	game._physics_process(STEP)
	_check(left.position.y == 316 and right.position.y == 324, "Isolated P1 during serve")
	Input.action_press("p1_down")
	Input.action_press("p2_down")
	game._physics_process(STEP)
	_check(left.position.y == 316 and right.position.y == 332, "Opposites cancel, P2 moves")
	Input.action_release("p1_down")
	for i in 100:
		game._physics_process(STEP)
	_check(left.position == Vector2(40.5, 60) and right.position == Vector2(1111.5, 588),
			"Paddles clamp to court at fixed x")
	Input.action_release("p1_up")
	Input.action_release("p2_down")
	game.free()


func _test_ai() -> void:
	var game := _game(EASY, EASY)
	var left := game.get_node("LeftController")
	var right := game.get_node("RightController")
	var size := PADDLE_SIZE
	var court := Rect2(0, 0, 1152, 648)
	var intent := func(ai, y: float, projected_y: float) -> float:
		# From x=576 to x=1088 takes exactly one second at 512 px/s.
		return ai.get_intent(Vector2(1111.5, y), size, Vector2(576, 240),
				Vector2(512, projected_y - 240), 15.0, court, STEP)
	left.reset()
	right.reset()
	_check(is_equal_approx(intent.call(right, 324, 700), -0.65), "Easy tracks observed height")
	left.get_intent(Vector2(40.5, 324), size, Vector2(576, 500), Vector2.ZERO, 15, court, STEP)
	_check(intent.call(right, 324, 700) < 0, "AI targets are independent")
	_check(left.get_intent(Vector2(40.5, 324), size, Vector2(576, 240),
			Vector2.ZERO, 15, court, STEP) > 0, "Easy retains a sample between reactions")
	left.reset()
	_check(intent.call(left, 324, 700) < 0, "Reset clears old sample")
	game.free()
	game = _game(HARD, HARD)
	right = game.get_node("RightController")
	right.prediction_error = 0.0
	right.reset()
	_check(intent.call(right, 324, 700) > 0, "Hard predicts an incoming rebound")
	_check(intent.call(right, 566, 700) == 0, "Prediction reflects 700 to 566")
	game.free()


func _test_rebounds() -> void:
	var game := _game()
	var ball := game.get_node("Ball")
	for sign_x in [-1, 1]:
		for offset in [-60, -30, 0, 30, 60]:
			ball.reset(Vector2(576 + sign_x * 510, 324 + offset))
			ball.velocity = Vector2(sign_x * 560, 0)
			game._physics_process(STEP)
			var angle := deg_to_rad(55.0 * offset / 60.0)
			var expected := Vector2(-sign_x * cos(angle), sin(angle)) * 560
			_check(ball.velocity.is_equal_approx(expected), "Paddle %d offset %d" % [sign_x, offset])
			_check(absf(ball.position.x - 576) < 510, "Unused motion follows the rebound")
		ball.reset(Vector2(576 + sign_x * 510, 394))
		ball.velocity = Vector2(sign_x * 560, 0)
		game._physics_process(STEP)
		var graze := rad_to_deg(atan2(ball.velocity.y, absf(ball.velocity.x)))
		_check(ball.velocity.x * sign_x < 0 and graze > 0 and graze < 55,
				"Rim-only contacts avoid repeating the same maximum-angle shot")
	for sign_y in [-1, 1]:
		ball.position = Vector2(576, 324 + sign_y * 307)
		ball.velocity = Vector2(336, sign_y * 448)
		game._physics_process(STEP)
		_check(ball.velocity == Vector2(336, -sign_y * 448), "Wall %d reflects" % sign_y)
	ball.reset(CENTER)
	ball.velocity = Vector2.RIGHT * 560
	game._physics_process(3.0)
	_check(ball.velocity.x > 0 and is_equal_approx(ball.velocity.length(), 560.0)
			and absf(ball.position.x - 208) < 2, "Two hits in one tick at constant speed")
	game.free()


func _test_unequal_paddles() -> void:
	var game := _game(P1, P2, 7, 0.0, Vector2(17, 180))
	var left := game.get_node("LeftPaddle")
	var right := game.get_node("RightPaddle")
	var ball := game.get_node("Ball")
	_check(right.get_node("CollisionShape2D").shape.size == Vector2(17, 180)
			and left.size == PADDLE_SIZE, "Match starts with independent paddle sizes")
	right.size = Vector2(33, 240)
	_check(right.get_node("CollisionShape2D").shape.size == Vector2(33, 240)
			and left.get_node("CollisionShape2D").shape.size == PADDLE_SIZE,
			"Resizing one paddle changes only its own collider")
	var sprite := right.get_node("Sprite2D")
	var sprite_size: Vector2 = sprite.scale * sprite.texture.get_size()
	_check(sprite_size.is_equal_approx(right.size), "Sprite follows paddle size")
	# Same vertical offset, but halfway down the right face and at the left tip.
	for direction in [-1, 1]:
		var angle := deg_to_rad(55.0 if direction < 0 else 27.5)
		ball.reset(Vector2(66 if direction < 0 else 1078, 384))
		ball.velocity = Vector2(direction * 560, 0)
		game._physics_process(STEP)
		var expected := Vector2(-direction * cos(angle), sin(angle)) * 560
		_check(ball.velocity.is_equal_approx(expected), "Rebound uses paddle %d size" % direction)
	# The wider paddle's inner face is at x=1095. Its old face was at x=1103.
	ball.reset(Vector2(1099, 324))
	ball.velocity = Vector2.RIGHT * 560
	game._physics_process(STEP)
	_check(ball.velocity.x > 0, "A ball behind the wider face cannot be returned")
	var points := []
	game.score_changed.connect(func(l, r): points.append(Vector2i(l, r)))
	ball.reset(Vector2(1130, 100))
	ball.velocity = Vector2.RIGHT * 560
	game._physics_process(STEP)
	_check(points == [Vector2i(1, 0)], "Mid-match resize leaves the goal line fixed")
	right.move(-1.0, 2.0)
	_check(right.position.y == 120, "Resized paddle respects the top wall")
	right.move(1.0, 2.0)
	_check(right.position.y == 528, "Resized paddle respects the bottom wall")
	game.free()


func _test_moving_edges() -> void:
	for right in [false, true]:
		for should_hit in [false, true]:
			var game := _game()
			game.set_physics_process(false)
			var ball := game.get_node("Ball")
			var direction := 1.0 if right else -1.0
			var action := ("p2_" if right else "p1_") + ("down" if should_hit else "up")
			# The lower edge starts at y=384. One tick moves it to 392 or 376.
			var x := 1095.0 if should_hit else 1087.9
			ball.reset(Vector2(x if right else 1152.0 - x, 400.0 if should_hit else 396.0))
			ball.velocity = Vector2(direction * 560, 0)
			await physics_frame
			await physics_frame
			Input.action_press(action)
			game.set_physics_process(true)
			await physics_frame
			Input.action_release(action)
			var expected_direction := -direction if should_hit else direction
			_check(ball.velocity.x * expected_direction > 0,
					"%s should %s on the same tick" % [action, "hit" if should_hit else "miss"])
			game.free()


func _test_late_paddle(start: Vector2, velocity: Vector2, paddle_y: float, action: String) -> void:
	# The paddle closes against the wall after the ball passes its face.
	var game := _game()
	game.set_physics_process(false)
	var ball := game.get_node("Ball")
	var points := []
	game.score_changed.connect(func(l, r): points.append(Vector2i(l, r)))
	game.get_node("LeftPaddle").position.y = paddle_y
	ball.reset(start)
	ball.velocity = velocity
	await physics_frame
	await physics_frame
	Input.action_press(action)
	game.set_physics_process(true)
	for i in 6:
		await physics_frame
		if not points.is_empty():
			break
	Input.action_release(action)
	_check(points == [Vector2i(0, 1)], "%s cannot trap or return a ball from behind" % action)
	game.free()


func _test_goals() -> void:
	for direction in [-1, 1]:
		var game := _game(P1, P2, 3, 0.0)
		var ball := game.get_node("Ball")
		var points := []
		game.score_changed.connect(func(l, r): points.append(Vector2i(l, r)))
		ball.position = Vector2(576 + direction * 548, 100)
		ball.velocity = Vector2(560 * direction, 0)
		game._physics_process(STEP)
		_check(points.is_empty(), "No score before the entire ball crosses")
		game._physics_process(STEP)
		var expected := Vector2i(1, 0) if direction > 0 else Vector2i(0, 1)
		_check(points == [expected], "One point on the opposite side")
		_check(ball.position == CENTER, "Ball reset at zero delay")
		_check(signf(ball.velocity.x) == direction, "Serve toward conceding side")
		game.free()


func _test_serving_and_victory() -> void:
	var game := _game(P1, P2, 1, 0.05)
	var ball := game.get_node("Ball")
	var paddle := game.get_node("LeftPaddle")
	var layout := game.get_node("HUD/Layout")
	var winners := []
	game.match_ended.connect(func(side): winners.append(side))
	_check(ball.position == CENTER and ball.velocity == Vector2.ZERO, "Delayed serve")
	ball.goal_crossed.emit(SIDE_RIGHT)
	_check(winners.is_empty() and layout.get_node("LeftScore").text == "0",
			"Cannot score while serving")
	for i in 12:
		await physics_frame
		if ball.velocity != Vector2.ZERO:
			break
	var angle := rad_to_deg(atan2(absf(ball.velocity.y), absf(ball.velocity.x)))
	_check(angle >= 10 and angle <= 30, "Timer launches an angled serve")
	ball.position = Vector2(1134, 100)
	ball.velocity = Vector2.RIGHT * 560
	game._physics_process(STEP)
	_check(winners == [SIDE_LEFT], "First to one ends immediately")
	_check(layout.get_node("LeftScore").text == "1" and layout.get_node("RightScore").text == "0"
			and layout.get_node("WinnerMessage").is_visible_in_tree()
			and layout.get_node("WinnerMessage").text == "LEFT WINS", "Final HUD")
	var finish: Vector2 = paddle.position
	ball.goal_crossed.emit(SIDE_LEFT)
	Input.action_press("p1_up")
	for i in 12:
		await physics_frame
	Input.action_release("p1_up")
	_check(paddle.position == finish and ball.position == CENTER and ball.velocity == Vector2.ZERO
			and game.get_node("ServeTimer").is_stopped() and winners.size() == 1
			and layout.get_node("RightScore").text == "0", "Game over freezes play")
	game.free()
