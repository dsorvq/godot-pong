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
		var application: PackedScene = load(main)
		_check(application != null, "The application scene loads")
		if application:
			await _test_menu(application)
	match_scene = load("res://match/match.tscn")
	_check(match_scene != null, "The match scene loads")
	_test_config_validation()
	if match_scene:
		await _test_default_match()
		_test_config_isolation()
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


func _click(control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)


func _press(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)


func _choose(picker: OptionButton, index: int) -> void:
	_click(picker)
	await process_frame
	picker.get_popup().set_focused_item(index)
	_press(KEY_ENTER)
	await process_frame


func _test_menu(application: PackedScene) -> void:
	var app := application.instantiate()
	root.add_child(app)
	await process_frame
	var menu := app.get_node("MainMenu")
	var left: OptionButton = menu.get_node("%LeftController")
	var right: OptionButton = menu.get_node("%RightController")
	var score: SpinBox = menu.get_node("%WinningScore")
	var delay: SpinBox = menu.get_node("%ServeDelay")
	var low: SpinBox = menu.get_node("%MinimumServeAngle")
	var high: SpinBox = menu.get_node("%MaximumServeAngle")
	_check(menu.is_visible_in_tree() and not app.has_node("Match"), "Menu opens before play")
	_check(left.item_count == 4 and right.item_count == 4, "Both paddles offer all four presets")
	_check(left.text == "Player 1" and right.text == "Easy AI" and score.value == 7
			and delay.value == 1, "Original defaults appear in the menu")
	_click(score.get_node("Plus"))
	_check(score.value == 8, "Plus button increases the score target")
	_click(delay.get_node("Minus"))
	_check(delay.value == 0.5, "Minus button reduces the serve delay")
	low.value = 40
	_check(high.value == 40, "Raising the minimum also raises the maximum when needed")
	high.value = 15
	_check(low.value == 15, "Lowering the maximum keeps the serve range valid")

	await _choose(left, 3)
	await _choose(right, 1)
	_check(left.text == "Hard AI" and right.text == "Player 2"
			and left.get_node("Hint").text == "Prediction", "Dropdowns update names and control hints")
	delay.value = 0
	menu.get_node("%PaddleSpeed").value = 360
	menu.get_node("%BallSpeed").value = 720
	menu.get_node("%MaximumBounceAngle").value = 35
	_click(score)
	score.get_line_edit().text = "1"
	_click(menu.get_node("%Start"))
	var game: PongMatch = app.get_node("Match")
	var ball: Ball = game.get_node("Ball")
	_check(not menu.visible and game.get_node("LeftController").scene_file_path == HARD
			and game.get_node("RightController").scene_file_path == P2, "Menu assigns both controllers")
	_check(game.config.winning_score == 1 and game.config.serve_delay == 0,
			"Start commits an in-progress edit before reading the rules")
	_check(game.config.paddle_speed == 360 and game.config.maximum_bounce_angle == 35,
			"Movement and rebound settings reach the match")
	var angle := rad_to_deg(atan2(absf(ball.velocity.y), absf(ball.velocity.x)))
	_check(is_equal_approx(ball.velocity.length(), 720) and is_equal_approx(angle, 15),
			"Custom speed and fixed serve angle apply to the first serve")
	ball.goal_crossed.emit(SIDE_RIGHT)
	var results := app.get_node("Actions/Results")
	_check(results.is_visible_in_tree(), "Winning reveals the rematch and menu actions")
	await process_frame
	_click(results.get_node("Rematch"))
	var replay: PongMatch = app.get_node("Match")
	_check(replay != game and replay.config != game.config and replay.config.winning_score == 1
			and replay.config.left_controller == game.config.left_controller
			and replay.get_node("HUD/Layout/LeftScore").text == "0", "Rematch uses fresh game state")
	replay.get_node("Ball").goal_crossed.emit(SIDE_LEFT)
	_click(results.get_node("MainMenu"))
	_check(menu.visible and not app.has_node("Match") and score.value == 1
			and left.text == "Hard AI", "Returning to the menu keeps the setup")
	_click(menu.get_node("%Reset"))
	_check(left.text == "Player 1" and right.text == "Easy AI" and score.value == 7
			and low.value == 10 and high.value == 30, "Reset restores controller and rule defaults")
	_press(KEY_ENTER)
	_check(app.has_node("Match") and not menu.visible, "Enter starts the focused match")
	_press(KEY_ESCAPE)
	_check(menu.visible and not app.has_node("Match"), "Escape exits an active match during serve")
	_press(KEY_ENTER)
	_click(app.get_node("Actions/Back"))
	_check(menu.visible and not app.has_node("Match"), "Menu button exits the active match")
	app.free()
	await process_frame


func _game(left := P1, right := P2, target := 7, delay := 0.0, right_size := PADDLE_SIZE) -> Node:
	var game := match_scene.instantiate()
	game.config = MatchConfig.new()
	game.config.left_controller = load(left)
	game.config.right_controller = load(right)
	game.config.winning_score = target
	game.config.serve_delay = delay
	# These fixtures use specific contact coordinates, independent of Inspector overrides.
	game.get_node("LeftPaddle").size = PADDLE_SIZE
	game.get_node("RightPaddle").size = right_size
	root.add_child(game)
	return game


func _test_config_validation() -> void:
	var source := MatchConfig.new()
	source.left_controller = load(P2)
	source.right_controller = load(HARD)
	source.winning_score = 0
	source.serve_delay = -1.0
	source.paddle_speed = -10.0
	source.ball_speed = 0.0
	source.maximum_bounce_angle = 95.0
	source.minimum_serve_angle = 35.0
	source.maximum_serve_angle = 15.0
	var valid := source.validated()
	_check(valid != source and source.winning_score == 0 and source.maximum_serve_angle == 15.0,
			"Validation leaves the original settings intact")
	_check(valid.left_controller == source.left_controller
			and valid.right_controller == source.right_controller,
			"Validation preserves both controller presets")
	_check(valid.winning_score == 1 and valid.serve_delay == 0.0, "Score and delay respect minimums")
	_check(valid.paddle_speed == 1.0 and valid.ball_speed == 1.0, "Speeds stay positive")
	_check(is_equal_approx(valid.maximum_bounce_angle, 89.9), "Bounce stays below vertical")
	_check(valid.minimum_serve_angle == 35.0 and valid.maximum_serve_angle == 35.0,
			"Maximum serve angle cannot be less than the minimum")


func _test_config_isolation() -> void:
	var source := MatchConfig.new()
	source.winning_score = 2
	source.serve_delay = 0.0
	source.ball_speed = 320.0
	var game := match_scene.instantiate()
	game.config = source
	root.add_child(game)
	# Editing the next match's settings must not affect the current game.
	source.winning_score = 1
	source.serve_delay = 1.0
	source.ball_speed = 640.0
	var ball := game.get_node("Ball")
	ball.goal_crossed.emit(SIDE_RIGHT)
	_check(game.is_physics_processing() and is_equal_approx(ball.velocity.length(), 320.0),
			"Current match retains its score target, serve delay and speed")
	ball.goal_crossed.emit(SIDE_RIGHT)
	_check(not game.is_physics_processing(), "Current match still ends at its original target")
	game.free()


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
	for i in ceili(game.config.serve_delay / STEP) + 5:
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
