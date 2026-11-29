extends SceneTree
## 验证：大类型「框选即切换」+ 平滑过渡 + 大类型去橙色框 + 单元格保留橙色框与二次确认
## 运行：godot --headless --fixed-fps 60 --path <proj> --script res://tests/tab_instant_switch_verify.gd

var _main: Node2D
var _board
var _frame := 0
var _phase := 0
var _fail := 0
var _balls_before := 0

const AppCfg = preload("res://scripts/app_config.gd")


func _initialize() -> void:
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_board = _main.get_node("UILayer/BoardPanel")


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


func _send_press_release(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _ball_count() -> int:
	return _main.get_node("WorldLayer/BallContainer").get_child_count()


func _col_eq(a: Color, b: Color, eps: float = 0.02) -> bool:
	return a.is_equal_approx(b) or (
		absf(a.r - b.r) < eps and absf(a.g - b.g) < eps and absf(a.b - b.b) < eps and absf(a.a - b.a) < eps
	)


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		0:
			if _frame == 3:
				_ok(_board.state == _board.State.HIDDEN, "init HIDDEN")
				_send("ui_cancel")
				_phase = 1
				_frame = 0
		1:
			if _frame == 40:
				_ok(_board.state == _board.State.SHOWN, "board SHOWN")
				_ok(_board.current_tab == 0, "current_tab starts at 0 (全部)")
				_ok(root.gui_get_focus_owner() == _board.tabs[0], "focus on TabAll")
				# 模拟遥控器框选到「电视」：仅移入焦点，不按确认
				_board.tabs[1].grab_focus()
				_phase = 2
				_frame = 0
		2:
			if _frame == 2:
				# 框选即完成切换：current_tab 立即变化，无需求确认键
				_ok(_board.current_tab == 1, "instant switch: current_tab==1 after focus (no OK)")
				# 过渡进行中（帧 2）：各值严格介于起点与终点之间，证明是平滑动画而非瞬切
				var sel: Button = _board.tabs[1]
				_ok(sel.scale.x > 1.0 and sel.scale.x < 1.07, "selected scale animating (x=%f)" % sel.scale.x)
				var sbg: StyleBoxFlat = sel.get_theme_stylebox("normal")
				_ok(sbg.bg_color.r > 0.12 and sbg.bg_color.r < 0.95, "selected bg animating gray->white (r=%f)" % sbg.bg_color.r)
				var slbl: Label = sel.get_meta("tab_label")
				var st_r := slbl.get_theme_color("font_color").r
				_ok(st_r > 0.0 and st_r < 1.0, "selected text animating white->black (r=%f)" % st_r)
				var un: Button = _board.tabs[0]
				_ok(un.scale.x > 1.0 and un.scale.x < 1.08, "deselected scale animating (x=%f)" % un.scale.x)
				var ubg: StyleBoxFlat = un.get_theme_stylebox("normal")
				_ok(ubg.bg_color.r > 0.12 and ubg.bg_color.r < 1.0, "deselected bg animating white->gray (r=%f)" % ubg.bg_color.r)
				var ulbl: Label = un.get_meta("tab_label")
				var ut_r := ulbl.get_theme_color("font_color").r
				_ok(ut_r > 0.0 and ut_r < 1.0, "deselected text animating black->white (r=%f)" % ut_r)
				_phase = 3
				_frame = 0
		3:
			# 等过渡完成，断言收敛到目标色
			if _frame == 20:
				var sel: Button = _board.tabs[1]
				var sbg: StyleBoxFlat = sel.get_theme_stylebox("normal")
				_ok(_col_eq(sbg.bg_color, Color(1, 1, 1, 1)), "selected bg converged to white")
				var slbl: Label = sel.get_meta("tab_label")
				_ok(_col_eq(slbl.get_theme_color("font_color"), Color(0, 0, 0, 1)), "selected text converged to black")
				var un: Button = _board.tabs[0]
				var ubg: StyleBoxFlat = un.get_theme_stylebox("normal")
				_ok(_col_eq(ubg.bg_color, Color(0.12, 0.13, 0.16, 0.95), 0.02), "deselected bg converged to gray")
				var ulbl: Label = un.get_meta("tab_label")
				_ok(_col_eq(ulbl.get_theme_color("font_color"), Color(1, 1, 1, 1)), "deselected text converged to white")
				_phase = 4
				_frame = 0
		4:
			if _frame == 3:
				# 大类型 Tab 不再有橙色焦点框：focus 样式完全透明（边框+底色 alpha≈0）
				var fs: StyleBoxFlat = _board.tabs[1].get_theme_stylebox("focus")
				_ok(fs != null, "tab has focus stylebox override")
				_ok(fs.border_color.a < 0.01, "tab focus border transparent (a=%f)" % fs.border_color.a)
				_ok(fs.bg_color.a < 0.01, "tab focus bg transparent (a=%f)" % fs.bg_color.a)
				# 单元格仍保留橙色焦点框（二次确认场景）
				var cf: StyleBoxFlat = _board.painter.style_focus
				_ok(cf != null, "painter cell focus style exists")
				_ok(cf.border_color.a > 0.9, "cell focus border visible (a=%f)" % cf.border_color.a)
				_ok(_col_eq(cf.border_color, Color(1, 0.85, 0.2, 1)), "cell focus border stays orange")
				_phase = 5
				_frame = 0
		5:
			# 端到端：用 D-pad（ui_right）也应即时切换
			if _frame == 3:
				_board.select_tab(0, false)
				_board.tabs[0].grab_focus()
				_phase = 6
				_frame = 0
		6:
			if _frame == 2:
				_send("ui_right")
				_phase = 7
				_frame = 0
		7:
			if _frame == 3:
				_ok(_board.current_tab == 1, "ui_right switches tab instantly (current_tab=%d)" % _board.current_tab)
				_ok(root.gui_get_focus_owner() == _board.tabs[1], "focus moved to TabTV via ui_right")
				# 单元格二次确认：聚焦一个条目，按确认才生成
				var cells: Array = _board.get_cells()
				_ok(cells.size() > 0, "tv category has items")
				if cells.size() > 0:
					_balls_before = _ball_count()
					(cells[0] as Control).grab_focus()
					_phase = 8
					_frame = 0
				else:
					_phase = 9
					_frame = 0
		8:
			if _frame == 2:
				# 仅聚焦不生成（框选 ≠ 确认，这是单元格的二次确认）
				_ok(_ball_count() == _balls_before, "focusing cell does not spawn (count=%d)" % _ball_count())
				_send_press_release("ui_accept")
				_phase = 9
				_frame = 0
		9:
			if _frame == 3:
				_ok(_ball_count() == _balls_before + 1, "ui_accept on cell spawns (count=%d)" % _ball_count())
				print("[TEST] tab_instant_switch failures=", _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				return true
	return false
