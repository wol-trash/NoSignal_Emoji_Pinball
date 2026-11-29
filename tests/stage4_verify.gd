extends SceneTree
## 阶段四自动化验证：ExitConfirm 弹窗结构、默认焦点、四向聚焦隔离、BACK/ESC 取消、焦点归还
## 运行：godot --headless --path <proj> --script res://tests/stage4_verify.gd
##
## BACK 模拟说明：Android 真机 BACK 由引擎派发到 NOTIFICATION_WM_GO_BACK_REQUEST，
## headless 无 Activity，直接调用该通知等价于引擎派发（与 stage2 真机结论一致的接入点）。

var _main: Node2D
var _board
var _modal: Control
var _cancel: Button
var _confirm: Button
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
	_modal = _main.get_node("ModalLayer/ExitConfirm")
	# 弹窗子节点由 _ready→_build 动态生成，_ready 在首帧才执行；按钮改在 phase 0（第 40 帧）解析
	print("[TEST] stage4 scene instantiated")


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


## 模拟遥控器确认键（KEY_ENTER 与 DPAD_CENTER 映射一致）
func _press() -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ENTER
		ev.physical_keycode = KEY_ENTER
		ev.pressed = pressed
		Input.parse_input_event(ev)


## 模拟方向键（驱动 GUI 焦点导航）
func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _focus_owner() -> Node:
	return _main.get_viewport().gui_get_focus_owner()


func _literal(node: Node) -> String:
	return node.get_node("CellLabel").text if node.has_node("CellLabel") else ""


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		0:
			if _frame == 40:
				_cancel = _modal.find_child("CancelButton", true, false)
				_confirm = _modal.find_child("ConfirmButton", true, false)
				_ok(_cancel != null and _confirm != null, "modal buttons built")
				_ok(_modal != null, "ExitConfirm node exists")
				_ok(not _modal.visible, "modal hidden on start")
				_ok(_board.state == _board.State.HIDDEN, "board hidden on start")
				_send("ui_cancel")
				_phase = 1
				_frame = 0
		1:
			if _frame == 40:
				_ok(_board.state == _board.State.SHOWN, "board shown")
				_ok(_board.painter.focus_index == -1, "Tab focused: no phantom cell focus ring")
				_ok(_board.exit_button != null, "exit button exists")
				_board.exit_button.grab_focus()
				_press()
				_phase = 2
				_frame = 0
		2:
			if _frame == 3:
				_ok(_modal.visible and _modal.is_open(), "exit button opens modal")
				_ok(_focus_owner() == _cancel, "default focus is 取消")
				_ok(_literal(_cancel) == "取消" and _literal(_confirm) == "退出", "button labels 取消/退出")
				_ok(_cancel.focus_neighbor_right == _cancel.get_path_to(_confirm), "cancel right -> confirm")
				_ok(_confirm.focus_neighbor_left == _confirm.get_path_to(_cancel), "confirm left -> cancel")
				_ok(_confirm.focus_neighbor_bottom != NodePath(""), "modal focus never escapes")
				_key(KEY_RIGHT)
				_phase = 3
				_frame = 0
		3:
			if _frame == 3:
				_ok(_focus_owner() == _confirm, "RIGHT moves focus to 退出")
				_key(KEY_LEFT)
			elif _frame == 6:
				_ok(_focus_owner() == _cancel, "LEFT moves focus back to 取消")
				# BACK：仅关闭弹窗，桌板保持呼出
				_main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
				_phase = 4
				_frame = 0
		4:
			if _frame == 3:
				_ok(not _modal.visible, "BACK closes modal")
				_ok(_board.state == _board.State.SHOWN, "BACK keeps board shown")
				_ok(_focus_owner() == _board.exit_button, "focus returned to exit button")
				_press()
				_phase = 5
				_frame = 0
		5:
			if _frame == 3:
				_ok(_modal.visible and _modal.is_open(), "reopen modal works")
				_send("ui_cancel")
				_phase = 6
				_frame = 0
		6:
			if _frame == 3:
				_ok(not _modal.visible, "ESC closes modal")
				_ok(_board.state == _board.State.SHOWN, "ESC keeps board shown")
				_ok(_focus_owner() == _board.exit_button, "focus returned after ESC")
				_press()
				_phase = 7
				_frame = 0
		7:
			if _frame == 3:
				_ok(_modal.visible, "modal open for confirm-path check")
				_ok(_modal.confirmed.get_connections().size() > 0, "confirmed signal wired to main")
				_ok(_modal.canceled.get_connections().size() > 0, "canceled signal wired to main")
				_modal.close()
				_phase = 8
				_frame = 0
		8:
			if _frame >= 1:
				_ok(not _modal.visible, "modal closed at end")
				print("[TEST] stage4 done failures=%d" % _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				quit()
				return true
	return false
