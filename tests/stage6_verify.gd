extends SceneTree
## 阶段六自动化验证：设置中心 / 清空弹珠 / 分辨率预览与超时回退 / 教程持久化 / 应用降级
## 运行：godot --headless --fixed-fps 60 --path <proj> --script res://tests/stage6_verify.gd
##
## 配置隔离：使用 user://settings_stage6.cfg，绝不读写真实 user://settings.cfg

const AppCfg = preload("res://scripts/app_config.gd")
const AppsRepo = preload("res://scripts/apps_repo.gd")

var _tmp_cfg := ""
var _main: Node2D
var _board
var _settings: Control
var _resolution: Control
var _tutorial: Control
var _about: Control
var _confirm: Control
var _frame := 0
var _phase := 0
var _fail := 0


func _initialize() -> void:
	# user:// 在本机受目录权限限制，改用系统临时目录验证真实持久化路径
	_tmp_cfg = OS.get_temp_dir().path_join("nosignal_stage6.cfg")
	AppCfg.set_path_for_test(_tmp_cfg)
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_board = _main.get_node("UILayer/BoardPanel")
	_settings = _main.get_node("ModalLayer/SettingsPanel")
	_resolution = _main.get_node("ModalLayer/ResolutionPanel")
	_tutorial = _main.get_node("ModalLayer/TutorialPanel")
	_about = _main.get_node("ModalLayer/AboutPanel")
	_confirm = _main.get_node("ModalLayer/ConfirmDialog")
	print("[TEST] stage6 scene instantiated")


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


func _press() -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ENTER
		ev.physical_keycode = KEY_ENTER
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _row(key: String) -> Button:
	return _settings.find_child("Row_" + key, true, false) as Button


func _dialog_btn(node_name: String) -> Button:
	return _confirm.find_child(node_name, true, false) as Button


func _balls() -> Array:
	return _main.get_node("WorldLayer/BallContainer").get_children()


func _saved(key: String) -> Variant:
	var cf := ConfigFile.new()
	if cf.load(_tmp_cfg) != OK:
		return null
	return cf.get_value("app", key, null)


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		0:  # 初始态：所有弹层隐藏
			if _frame == 3:
				_ok(not _settings.visible, "settings hidden on start")
				_ok(not _resolution.visible, "resolution hidden on start")
				_ok(not _tutorial.visible, "tutorial hidden (already done)")
				_ok(not _about.visible, "about hidden on start")
				_ok(not _confirm.is_open(), "confirm hidden on start")
				_send("ui_cancel")
				_phase = 1
				_frame = 0
		1:  # 从桌板「设置」按钮打开设置中心
			if _frame == 40:
				_ok(_board.state == _board.State.SHOWN, "board shown")
				_board.settings_button.grab_focus()
				_press()
				_phase = 2
				_frame = 0
		2:  # 设置面板结构 + 焦点隔离
			if _frame == 5:
				_ok(_settings.visible, "settings visible after pressing 设置")
				_ok(root.gui_get_focus_owner() == _row("clear"), "focus on clear row")
				_ok(_board.tabs[0].focus_mode == Control.FOCUS_NONE, "board focus disabled behind settings")
				for i in 3:
					_main.spawn_item({"render": "rect", "size": [64, 64]})
				_ok(_balls().size() == 3, "3 balls spawned (got %d)" % _balls().size())
				_press()  # 再次确认 → 清空确认弹窗
				_phase = 3
				_frame = 0
		3:  # 清空确认弹窗：默认取消，取消后弹珠保留
			if _frame == 5:
				_ok(_confirm.is_open(), "clear confirm opened")
				_ok(root.gui_get_focus_owner() == _dialog_btn("CancelButton"), "confirm default focus = cancel")
				var msg: Label = _confirm.find_child("Message", true, false)
				_ok(msg != null and msg.text.contains("3"), "confirm message contains count")
				_press()  # 取消
				_phase = 4
				_frame = 0
		4:  # 取消后保留；再次确认后真正清空
			if _frame == 5:
				_ok(not _confirm.is_open(), "confirm closed by cancel")
				_ok(_balls().size() == 3, "balls kept after cancel")
				_ok(root.gui_get_focus_owner() == _row("clear"), "focus back to clear row")
				_row("clear").pressed.emit()
				_dialog_btn("ConfirmButton").grab_focus()
				_press()
				_phase = 5
				_frame = 0
		5:
			if _frame == 5:
				_ok(_balls().size() == 0, "all balls cleared (got %d)" % _balls().size())
				_ok(not _confirm.is_open(), "confirm closed after clear")
				_ok(root.gui_get_focus_owner() == _row("clear"), "focus back after clearing")
				_main._on_resolution_requested()
				_phase = 6
				_frame = 0
		6:  # 分辨率面板：选 720p 触发实时预览 + 倒计时
			if _frame == 5:
				_ok(_resolution.visible and not _settings.visible, "resolution panel replaces settings")
				_ok(root.content_scale_size == Vector2i(1920, 1080), "current logical size 1080p")
				_resolution.find_child("Res0", true, false).pressed.emit()
				_phase = 7
				_frame = 0
		7:
			if _frame == 3:
				_ok(root.content_scale_size == Vector2i(1280, 720), "720p preview applied")
				_ok(_confirm.is_open(), "confirm dialog opened for resolution")
				_ok(_confirm.get_countdown_left() > 9.0, "countdown starts near 10s (%.2f)" % _confirm.get_countdown_left())
				_ok(_resolution.find_child("Res0", true, false).focus_mode == Control.FOCUS_NONE, "resolution focus locked during confirm")
				_confirm.set_countdown_left(0.03)
				_phase = 8
				_frame = 0
		8:  # 超时 → 自动回退
			if _frame == 6:
				_ok(not _confirm.is_open(), "countdown auto-closed confirm")
				_ok(root.content_scale_size == Vector2i(1920, 1080), "auto reverted to 1080p")
				_ok(AppCfg.get_resolution_index() == 2, "stored index unchanged after revert")
				_ok(_resolution.visible, "resolution panel remains open after revert")
				_resolution.find_child("Res1", true, false).pressed.emit()
				_phase = 9
				_frame = 0
		9:  # 900p 确认 → 持久化
			if _frame == 3:
				_ok(root.content_scale_size == Vector2i(1600, 900), "900p preview applied")
				_dialog_btn("ConfirmButton").grab_focus()
				_press()
				_phase = 10
				_frame = 0
		10:
			if _frame == 5:
				_ok(AppCfg.get_resolution_index() == 1, "resolution index persisted = 900p")
				_ok(root.content_scale_size == Vector2i(1600, 900), "logical size stays 900p")
				_ok(int(_saved("resolution_index") if _saved("resolution_index") != null else -1) == 1, "settings file has index 1")
				_main._handle_back()
				_phase = 11
				_frame = 0
		11:  # 回到设置中心：行文案/可见性
			if _frame == 5:
				_ok(not _resolution.visible and _settings.visible, "back returns to settings")
				_ok(root.gui_get_focus_owner() == _row("resolution"), "focus restored to resolution row")
				var lbl: Label = _row("resolution").get_node("CellLabel")
				_ok(lbl.text.contains("900p"), "resolution row shows 900p (%s)" % lbl.text)
				_ok(_row("home").visible == false, "home row hidden without native plugin")
				_ok(_row("about").visible == OS.has_feature("release"), "about row visibility follows release build")
				_row("tutorial").pressed.emit()
				_phase = 12
				_frame = 0
		12:  # 手动教程：三页后完成并持久化
			if _frame == 3:
				_ok(_tutorial.visible and not _settings.visible, "tutorial opened from settings")
				var next := _tutorial.find_child("NextButton", true, false) as Button
				next.pressed.emit()
				next.pressed.emit()
				next.pressed.emit()
				_phase = 13
				_frame = 0
		13:
			if _frame == 3:
				_ok(not _tutorial.visible, "tutorial closed after finishing")
				_ok(AppCfg.is_tutorial_done(), "tutorial done in memory")
				_ok(_saved("tutorial_done") != null and bool(_saved("tutorial_done")), "tutorial done persisted")
				_ok(_settings.visible, "settings reopened after tutorial")
				_ok(root.gui_get_focus_owner() == _row("tutorial"), "focus back to tutorial row")
				# 设置页「重置教程触发状态」
				_ok(_row("tutorial_reset").get_node("CellLabel").text.contains("已关闭"), "reset row shows done state")
				_row("tutorial_reset").pressed.emit()
				_ok(not AppCfg.is_tutorial_done(), "reset row clears done flag")
				_ok(_saved("tutorial_done") != null and not bool(_saved("tutorial_done")), "reset state persisted")
				_main._handle_back()
				_phase = 14
				_frame = 0
		14:  # 关闭设置 → 关闭桌板 → 模拟启动遮罩结束 → 自动教程
			if _frame == 5:
				_ok(not _settings.visible, "settings closed by back")
				_ok(_board.state == _board.State.SHOWN, "board still shown")
				_ok(root.gui_get_focus_owner() == _board.settings_button, "focus back to settings button")
				_send("ui_cancel")
				_phase = 15
				_frame = 0
		15:
			if _frame == 40:
				_ok(_board.state == _board.State.HIDDEN, "board hidden")
				_main._on_launch_finished()
				_phase = 16
				_frame = 0
		16:
			if _frame == 3:
				_ok(_tutorial.visible, "first-launch tutorial auto-opened")
				_tutorial.find_child("SkipButton", true, false).pressed.emit()
				_ok(not _tutorial.visible, "skip closes tutorial")
				_ok(_saved("tutorial_done") != null and bool(_saved("tutorial_done")), "skip also persists done state")
				_phase = 17
				_frame = 0
		17:  # 应用列表：无插件降级 → 测试数据映射
			if _frame == 3:
				AppsRepo.set_test_provider(func(): return [])
				AppsRepo.refresh()
				_ok(AppsRepo.count() == 0, "test provider empty list")
				_ok(AppsRepo.last_error() == "未发现可添加的应用", "empty list error text = %s" % AppsRepo.last_error())
				_board.select_tab(3, false)
				_ok(_board.item_count() == 0, "app tab empty without data")
				_ok(_board.painter.empty_text != "", "app tab shows fallback text")
				AppsRepo.set_test_provider(
					func():
						return [
							{"package": "com.example.alpha", "label": "Alpha", "system": false},
							{"package": "com.mitv.tvhome", "label": "TVHome", "system": true},
							{"package": "com.nosignal.emojipinball", "label": "Self", "system": false},
						]
				)
				AppsRepo.refresh()
				_ok(AppsRepo.count() == 1, "system apps and self filtered (count=%d)" % AppsRepo.count())
				_ok(String(AppsRepo.items()[0]["name"]) == "Alpha", "app label mapped")
				_board.rebuild_current()
				_ok(_board.item_count() == 1, "app tab rebuilt with 1 item")
				_ok(_board.cell_text(0) == "Alpha", "app cell shows label")
				_main.spawn_item(AppsRepo.items()[0])
				_phase = 18
				_frame = 0
		18:
			if _frame == 3:
				var list := _balls()
				_ok(list.size() == 1, "app ball spawned")
				var ball = list[0] if list.size() > 0 else null
				_ok(ball != null and ball.get_child_count() >= 3, "app ball has card + initial + name")
				AppsRepo.set_test_provider(Callable())
				AppsRepo.refresh()
				AppCfg.set_resolution_index(2, false)
				AppCfg.apply_resolution(2)
				DirAccess.remove_absolute(_tmp_cfg)
				print("[TEST] stage6 done failures=%d" % _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				quit()
				return true
	return false
