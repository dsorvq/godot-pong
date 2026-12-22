## After import run godot --headless --fixed-fps 60 -s tests/test_match.gd
extends SceneTree

const STEP := 1.0 / 60.0
const CENTER := Vector2(576, 324)
const P1 := "res://controllers/human/player_1.tscn"
const P2 := "res://controllers/human/player_2.tscn"
const EASY := "res://controllers/ai/easy_ai.tscn"
const HARD := "res://controllers/ai/hard_ai.tscn"
const PRESETS := [P1, P2, EASY, HARD]

var failures := 0
var checks := 0
var match_scene: PackedScene


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: String = ProjectSettings.get_setting("application/run/main_scene", "")
	_check(not main.is_empty(), "A main scene is configured")
	if not main.is_empty():
		match_scene = load(main)
		_check(match_scene != null, "The main scene loads")
	if match_scene:
		_test_presets()
		_test_input_and_limits()
		_test_ai()
		_test_rebounds()
		await _test_late_paddle()
		_test_goals()
		await _test_serving_and_victory()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)


func _game(left := P1, right := P2, target := 7, delay := 0.0) -> Node:
	var game := match_scene.instantiate()
	game.left_controller = load(left)
	game.right_controller = load(right)
	game.winning_score = target
	game.serve_delay = delay
	root.add_child(game)
	return game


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
	for actor in [left, right, game.get_node("Ball")]:
		var texture: Texture2D = actor.get_node("Sprite2D").texture
		var filename := String(actor.name).to_lower().trim_suffix("paddle")
		_check(texture.resource_path == "res://%s.png" % filename, "Texture for " + filename)
		_check(actor.get_node("CollisionShape2D").shape.get_rect().size == texture.get_size(),
				"Collider matches " + filename)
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
	var size := Vector2(17, 120)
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


func _test_late_paddle() -> void:
	# A ball already behind the face must escape even if the paddle closes the gap.
	var game := _game()
	var ball := game.get_node("Ball")
	var paddle := game.get_node("LeftPaddle")
	game.set_physics_process(false)
	ball.position = Vector2(44, 627)
	ball.velocity = Vector2(-506, 239)
	paddle.position.y = 554
	await physics_frame
	await physics_frame
	Input.action_press("p1_down")
	var points := []
	game.score_changed.connect(func(l, r): points.append(Vector2i(l, r)))
	for i in 5:
		game._physics_process(STEP)
		await physics_frame
		if not points.is_empty():
			break
	Input.action_release("p1_down")
	_check(points == [Vector2i(0, 1)], "A paddle cannot trap or return a ball from behind")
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
