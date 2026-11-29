extends SceneTree
## 阶段七自动化验证：720p / 900p / 1080p 三档逻辑分辨率的布局自适应
## 覆盖：桌板高度、单元格高度、Tab 字号、右上按钮偏移、弹珠边界夹取、生成落点

const AppCfg = preload("res://scripts/app_config.gd")

var _tmp_cfg := ""
var _main: Node2D
var _board
var _frame := 0
var _phase := 0
var _fail := 0


func _initialize() -> void:
	_tmp_cfg = OS.get_temp_dir().path_join("nosignal_stage7.cfg")
	AppCfg.set_path_for_test(_tmp_cfg)
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_board = _main.get_node("UILayer/BoardPanel")
	print("[TEST] stage7 scene instantiated")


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


func _approx(a: float, b: float) -> bool:
	return absf(a - b) <= 0.75


func _balls() -> Array:
	return _main.get_node("WorldLayer/BallContainer").get_children()


func _all_inside() -> bool:
	for b in _balls():
		var pr: Rect2 = b.get_play_rect()
		if b.position.x - b.half_size.x < pr.position.x - 0.6:
			return false
		if b.position.y - b.half_size.y < pr.position.y - 0.6:
			return false
		if b.position.x + b.half_size.x > pr.end.x + 0.6:
			return false
		if b.position.y + b.half_size.y > pr.end.y + 0.6:
			return false
	return true


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		0:  # 1080p 基线
			if _frame == 5:
				_ok(root.content_scale_size == Vector2i(1920, 1080), "start at 1080p")
				for i in 3:
					_main.spawn_item({"render": "rect", "size": [64, 64]})
				_ok(_balls().size() == 3, "3 balls spawned")
				var b = _balls()[0]
				_ok(_approx(b.position.x, 960.0) and _approx(b.position.y, 540.0), "spawn at 1080p center")
				_send("ui_cancel")
				_phase = 1
				_frame = 0
		1:
			if _frame == 40:
				_ok(_approx(_board.board_height(), 270.0), "board height 270 @1080p")
				_ok(_approx(_board._cell_height(), 52.0), "cell height 52 @1080p")
				_ok(_approx(_board.offset_top, -270.0), "board offset -270 @1080p")
				_ok(_approx(_board.settings_button.offset_left, -440.0), "settings button offset @1080p")
				var lbl: Label = _board.tabs[0].get_meta("tab_label")
				_ok(lbl.get_theme_font_size("font_size") == 28, "tab font 28 @1080p")
				AppCfg.apply_resolution(0)
				_phase = 2
				_frame = 0
		2:  # 720p
			if _frame == 6:
				_ok(root.content_scale_size == Vector2i(1280, 720), "logical size 720p")
				_ok(_approx(_board.board_height(), 189.0), "board height 189 @720p (got %.2f)" % _board.board_height())
				_ok(_approx(_board.offset_top, -189.0), "board offset -189 @720p")
				_ok(_approx(_board._cell_height(), 36.4), "cell height 36.4 @720p")
				_ok(_approx(_board.painter.cell_size.y, 36.4), "painter cell height follows @720p")
				_ok(_approx(_board.settings_button.offset_left, -308.0), "settings button offset @720p")
				var lbl: Label = _board.tabs[0].get_meta("tab_label")
				_ok(lbl.get_theme_font_size("font_size") == 20, "tab font 20 @720p")
				_ok(_all_inside(), "balls clamped into 720p view")
				_main.spawn_item({"render": "rect", "size": [64, 64]})
				var b = _balls()[_balls().size() - 1]
				_ok(_approx(b.position.x, 640.0) and _approx(b.position.y, 360.0), "spawn at 720p center")
				AppCfg.apply_resolution(1)
				_phase = 3
				_frame = 0
		3:  # 900p
			if _frame == 6:
				_ok(root.content_scale_size == Vector2i(1600, 900), "logical size 900p")
				_ok(_approx(_board.board_height(), 225.0), "board height 225 @900p")
				_ok(_approx(_board.offset_top, -225.0), "board offset -225 @900p")
				_ok(_approx(_board.settings_button.offset_left, -366.67), "settings button offset @900p")
				var lbl: Label = _board.tabs[0].get_meta("tab_label")
				_ok(lbl.get_theme_font_size("font_size") == 23, "tab font 23 @900p")
				_ok(_all_inside(), "balls clamped into 900p view")
				AppCfg.apply_resolution(2)
				_phase = 4
				_frame = 0
		4:  # 回到 1080p
			if _frame == 6:
				_ok(root.content_scale_size == Vector2i(1920, 1080), "restored 1080p")
				_ok(_approx(_board.board_height(), 270.0), "board height restored")
				_ok(_approx(_board.offset_top, -270.0), "board offset restored")
				_ok(_all_inside(), "balls clamped into 1080p view")
				# 焦点导航仍闭环（分辨率变化后重建）
				_ok(_board.exit_button.focus_neighbor_top != NodePath(""), "focus nav rebuilt after resize")
				DirAccess.remove_absolute(_tmp_cfg)
				print("[TEST] stage7 done failures=%d" % _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				quit()
				return true
	return false
