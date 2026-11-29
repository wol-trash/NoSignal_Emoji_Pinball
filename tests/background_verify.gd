extends SceneTree
## v1.0 背景回归：冷启动、启动遮罩结束、桌板、设置及三档逻辑分辨率均为纯黑。
## 运行：godot --headless --fixed-fps 60 --path <proj> --script res://tests/background_verify.gd

const AppCfg = preload("res://scripts/app_config.gd")

var _main: Node2D
var _bg: ColorRect
var _frame := 0
var _fail := 0


func _initialize() -> void:
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_bg = _main.get_node("Background") as ColorRect


func _check_black(label: String) -> void:
	var logical_size := Vector2(root.content_scale_size)
	var covered := _bg.get_global_rect().encloses(Rect2(Vector2.ZERO, logical_size))
	var ok: bool = (
		_bg.is_visible_in_tree()
		and _bg.color == Color(0, 0, 0, 1)
		and covered
		and ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color") == Color(0, 0, 0, 1)
	)
	if ok:
		print("[TEST] OK   ", label, " logical=", logical_size, " background=", _bg.size)
	else:
		_fail += 1
		print("[TEST] FAIL ", label, " logical=", logical_size, " background=", _bg.get_global_rect(), " color=", _bg.color)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_check_black("cold startup")
		80:
			_check_black("after launch overlay")
			_main._toggle_board()
		110:
			_check_black("board shown")
			_main._open_settings()
		115:
			_check_black("settings shown")
			_main._on_resolution_requested()
		120:
			_check_black("resolution panel")
			AppCfg.apply_resolution(0)
		123:
			_check_black("720p preview")
			AppCfg.apply_resolution(1)
		126:
			_check_black("900p preview")
			AppCfg.apply_resolution(2)
		129:
			_check_black("1080p restored")
			print("[TEST] ", "PASS" if _fail == 0 else "FAIL (%d)" % _fail)
			return true
	return false
