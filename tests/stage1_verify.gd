extends SceneTree
## 阶段一自动化验证 v1.1：速度区间 60~200 + 速度守恒锁定 + 上限淘汰
## 运行：godot --headless --path <proj> --script res://tests/stage1_verify.gd

var _main: Node2D
var _frame := 0
var _first_positions := {}
var _initial_speeds := {}
var _speed_range_ok := true
var _conserve_ok := true

const AppCfg = preload("res://scripts/app_config.gd")


func _initialize() -> void:
	# 测试隔离：内存态默认值，不读写真实 user://settings.cfg，并跳过首次教程
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	print("[TEST] main scene instantiated")


func _spawn(times: int) -> void:
	# 阶段一测试占位入口已移除：测试直接调用生产生成接口（与列表点击同一条链路）
	for i in times:
		_main.spawn_item({"render": "rect", "size": [64, 64]})


func _ball_container() -> Node2D:
	return _main.get_node("WorldLayer/BallContainer")


func _process(_delta: float) -> bool:
	_frame += 1

	if _frame == 5:
		_spawn(3)

	if _frame == 7:
		var n := _ball_container().get_child_count()
		print("[TEST] ball_count_after_3_accepts=", n, " expect=3")
		if n != 3:
			print("[TEST] FAIL spawn count")
			return true
		for b in _ball_container().get_children():
			_first_positions[b.get_instance_id()] = b.position
			_initial_speeds[b.get_instance_id()] = b.target_speed
			var s: float = b.wander_velocity.length()
			print("[TEST] spawn speed=", snappedf(s, 0.01), " target=", snappedf(b.target_speed, 0.01))
			if s < 60.0 or s > 200.0:
				_speed_range_ok = false

	if _frame == 90:
		var moved := 0
		for b in _ball_container().get_children():
			var from: Vector2 = _first_positions.get(b.get_instance_id(), b.position)
			if b.position.distance_to(from) > 5.0:
				moved += 1
		print("[TEST] moved_balls=", moved, " expect>=3")

	# 900 帧长测：多次碰撞后速度模长必须恒等于 target_speed
	if _frame == 900:
		for b in _ball_container().get_children():
			var init_s: float = _initial_speeds.get(b.get_instance_id(), -1.0)
			if init_s < 0.0:
				continue
			var now_s: float = b.wander_velocity.length()
			var drift: float = absf(now_s - init_s)
			print("[TEST] conserve: target=", snappedf(init_s, 0.001), " now=", snappedf(now_s, 0.001), " drift=", snappedf(drift, 0.0001))
			if drift > 0.01:
				_conserve_ok = false
			if now_s < 60.0 or now_s > 200.0:
				_speed_range_ok = false

	if _frame == 902:
		_spawn(130)
	if _frame == 904:
		var n := _ball_container().get_child_count()
		print("[TEST] ball_count_after_130_more=", n, " expect=120")
		var cap_ok := n == 120
		print("[TEST] speed_range_ok=", _speed_range_ok, " conserve_ok=", _conserve_ok, " cap_ok=", cap_ok)
		var passed := _speed_range_ok and _conserve_ok and cap_ok
		print("[TEST] ", "PASS" if passed else "FAIL")
		return true

	return false
