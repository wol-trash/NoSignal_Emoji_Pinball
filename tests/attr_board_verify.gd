extends SceneTree
## 桌板内「生成前属性预设」验收：
## 1) 菜单键 / 长按确认键 在桌板条目上打开属性浮层；
## 2) 浮层不显示遮罩、不关闭桌板、不居中，贴条目并自动避让屏幕边缘；
## 3) 参数保存后，下次生成该条目时生效；
## 4) 短按仍然正常生成，不误触发。

const AppCfg = preload("res://scripts/app_config.gd")

var _main: Node2D
var _board
var _attr: Control
var _cells: Array = []
var _frame := 0
var _phase := 0
var _fail := 0
var _ball_before := 0


func _initialize() -> void:
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _ok(cond: bool, label: String) -> void:
	if cond:
		print("[TEST] OK   ", label)
	else:
		_fail += 1
		print("[TEST] FAIL ", label)


func _send_menu() -> void:
	var ev := InputEventAction.new()
	ev.action = "ui_menu"
	ev.pressed = true
	Input.parse_input_event(ev)


func _send_enter(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _focus_owner() -> Node:
	return _main.get_viewport().gui_get_focus_owner()


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		0:
			if _frame > 5 and _main.get_node("UILayer/LaunchOverlay").is_done():
				_main._toggle_board()
				_phase = 1
				_frame = 0
		1:
			if _frame == 25:
				_board = _main.board_panel
				_attr = _main.attr_panel
				_cells = _board.get_cells()
				_ok(_board.state == _board.State.SHOWN, "board shown")
				_ok(_cells.size() >= 8, "grid has at least 8 cells")
				_cells[7].grab_focus()
				_ok(_board.focused_cell_index() == 7, "cell7 focused")
				_send_menu()
				_phase = 2
				_frame = 0
		2:
			if _frame == 3:
				_ok(_attr.is_open(), "menu opens attr popup in board")
				var dim: Control = _attr.find_child("Dim", true, false)
				_ok(dim != null and not dim.visible, "no dim overlay")
				var panel: Control = _attr.find_child("Panel", true, false)
				var r := panel.get_global_rect()
				var vp: Vector2 = _main.get_viewport_rect().size
				var c: Rect2 = _cells[7].get_global_rect()
				_ok(
					r.position.x >= -0.5 and r.end.x <= vp.x + 0.5
					and r.position.y >= -0.5 and r.end.y <= vp.y + 0.5,
					"popup fully inside viewport"
				)
				_ok(r.end.x <= c.position.x + 0.5, "right-edge cell pops to the left")
				_ok(not r.intersects(c.grow(4.0)), "popup does not cover cell7")
				_ok(_board.state == _board.State.SHOWN, "board stays shown while popup open")
				var sp: Button = _attr.find_child("SizePlus", true, false)
				var sm: Button = _attr.find_child("SpeedMinus", true, false)
				for i in 20:
					sp.pressed.emit()
				for i in 40:
					sm.pressed.emit()
				_attr.close()
				_phase = 3
				_frame = 0
		3:
			if _frame == 3:
				_ok(not _attr.is_open(), "attr popup closed")
				_ok(_board.state == _board.State.SHOWN, "board still shown after close")
				_ok(_focus_owner() == _cells[7], "focus returns to cell7")
				var item7: Dictionary = _board.item_at(7)
				var before: int = _main.ball_container.get_child_count()
				_main.spawn_item(item7)
				var ball = _main.ball_container.get_child(
					_main.ball_container.get_child_count() - 1
				)
				_ok(_main.ball_container.get_child_count() == before + 1, "spawn succeeded")
				_ok(is_equal_approx(ball.get_size_factor(), 3.0), "preset size 3.0 applied")
				_ok(is_equal_approx(ball.get_speed(), 60.0), "preset speed 60 applied")
				_cells[0].grab_focus()
				_ball_before = _main.ball_container.get_child_count()
				_send_enter(true)
				_phase = 4
				_frame = 0
		4:
			if _frame == 70:
				_ok(_attr.is_open(), "long press confirms attr popup")
				_ok(_main._attr_from_board, "popup bound to board item")
				_send_enter(false)
				_phase = 5
				_frame = 0
		5:
			if _frame == 3:
				_ok(_main.ball_container.get_child_count() == _ball_before, "long press does not spawn")
				_attr.close()
				_phase = 6
				_frame = 0
		6:
			if _frame == 3:
				_cells[1].grab_focus()
				_ball_before = _main.ball_container.get_child_count()
				_send_enter(true)
				_phase = 7
				_frame = 0
		7:
			if _frame == 4:
				_send_enter(false)
				_phase = 8
				_frame = 0
		8:
			if _frame == 3:
				_ok(_main.ball_container.get_child_count() == _ball_before + 1, "short press spawns")
				_cells[0].grab_focus()
				_send_menu()
				_phase = 9
				_frame = 0
		9:
			if _frame == 3:
				var panel: Control = _attr.find_child("Panel", true, false)
				var r := panel.get_global_rect()
				var c: Rect2 = _cells[0].get_global_rect()
				_ok(r.position.x >= c.end.x - 0.5, "left-edge cell pops to the right")
				_ok(not r.intersects(c.grow(4.0)), "popup does not cover cell0")
				_ok(_board.state == _board.State.SHOWN, "board still shown for left cell")
				_attr.close()
				_phase = 10
				_frame = 0
		10:
			if _frame == 3:
				_main._toggle_board()
				_phase = 11
				_frame = 0
		11:
			if _frame == 45:
				# 新规则：幕布场景（board closed）弹珠也不能被焦点框选
				_ok(_focus_owner() == null, "board closed, NO ball focus (task 4 rule)")
				# 新规则：菜单键仅桌板内可开属性面板（task 4 rule），幕布下调用应无效
				_send_menu()
				_phase = 12
				_frame = 0
		12:
			if _frame == 3:
				_ok(not _attr.is_open(), "menu key ignored when board hidden (task 4 rule)")
				_phase = 13
				_frame = 0
		13:
			if _frame == 3:
				print("[TEST] attr_board done failures=%d" % _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				quit()
				return true
	return false
