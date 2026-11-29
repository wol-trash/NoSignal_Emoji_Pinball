extends SceneTree
## 阶段五：属性弹窗触发、单物体实时调节、模态焦点隔离与原物体回焦

var _main: Node2D
var _board
var _attr: Control
var _balls: Array = []
var _size_minus: Button
var _size_plus: Button
var _speed_plus: Button
var _frame := 0
var _phase := 0
var _fail := 0

const AppCfg = preload("res://scripts/app_config.gd")


func _initialize() -> void:
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_board = _main.get_node("UILayer/BoardPanel")
	_attr = _main.get_node("ModalLayer/AttrPanel")
	print("[TEST] stage5 scene instantiated")


func _ok(cond: bool, label: String) -> void:
	if cond:
		print("[TEST] OK   ", label)
	else:
		_fail += 1
		print("[TEST] FAIL ", label)


func _send(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)


func _focus_owner() -> Node:
	return _main.get_viewport().gui_get_focus_owner()


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		0:
			if _frame == 20:
				_main.spawn_item({"render": "rect", "size": [80, 80]})
				_main.spawn_item({"render": "rect", "size": [80, 80]})
				_balls = _main.ball_container.get_children()
				for i in _balls.size():
					_balls[i].set_physics_process(false)
					_balls[i].position = Vector2(420 + i * 900, 500)
				_balls[0].grab_focus()
				_ok(_main._focused_ball() == _balls[0], "initial focus is first ball")
				_send("ui_menu")
				_phase = 1
				_frame = 0
		1:
			if _frame == 3:
				_size_minus = _attr.find_child("SizeMinus", true, false)
				_size_plus = _attr.find_child("SizePlus", true, false)
				_speed_plus = _attr.find_child("SpeedPlus", true, false)
				_ok(_attr.visible and _attr.is_open(), "ui_menu opens attr panel")
				_ok(_focus_owner() == _size_minus, "first focus is size minus")
				_ok(_balls[0].focus_target.focus_mode == Control.FOCUS_NONE, "background ball focus disabled")
				_ok(_board.tabs[0].focus_mode == Control.FOCUS_NONE, "board focus disabled")
				var old_speed: float = _balls[0].get_speed()
				_size_plus.pressed.emit()
				_speed_plus.pressed.emit()
				_ok(is_equal_approx(_balls[0].get_size_factor(), 1.25), "size changes target only")
				_ok(is_equal_approx(_balls[1].get_size_factor(), 1.0), "other ball size unchanged")
				_ok(is_equal_approx(_balls[0].get_speed(), old_speed + 15.0), "speed changes in real time")
				_ok(is_equal_approx(_balls[0].wander_velocity.length(), _balls[0].get_speed()), "velocity matches new speed")
				_main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
				_phase = 2
				_frame = 0
		2:
			if _frame == 3:
				_ok(not _attr.visible and not _attr.is_open(), "BACK hides attr panel")
				_ok(_focus_owner() == _balls[0].focus_target, "focus returns exact original ball")
				_ok(_balls[0].focus_target.focus_mode == Control.FOCUS_ALL, "original ball focus restored")
				_ok(_balls[1].focus_target.focus_mode == Control.FOCUS_ALL, "other ball focus restored")
				_ok(_board.tabs[0].focus_mode == Control.FOCUS_NONE, "hidden board stays focus disabled")
				# 长按路径：直接输入按下事件，并将计时推进到阈值附近
				_balls[1].grab_focus()
				var down := InputEventAction.new()
				down.action = "ui_accept"
				down.pressed = true
				Input.parse_input_event(down)
				_phase = 3
				_frame = 0
		3:
			if _frame == 2:
				# 等按下事件先派发，再推进计时，避免被 _input 的初始归零覆盖
				_main._accept_elapsed = 0.79
			elif _frame == 6:
				_ok(_attr.visible and _attr.is_open(), "long ui_accept opens attr panel")
				_ok(_main._attr_return_ball == _balls[1], "long press binds focused ball")
				_attr.close()
				_phase = 4
				_frame = 0
		4:
			if _frame >= 2:
				_ok(_focus_owner() == _balls[1].focus_target, "second close returns second ball")
				print("[TEST] stage5 done failures=%d" % _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				quit()
				return true
	return false
