extends SceneTree
## 阶段三自动化验证：数据源、无信号框、Emoji 接入、Tab 过滤、点击生成、上限淘汰
## 运行：godot --headless --path <proj> --script res://tests/stage3_verify.gd

var _main: Node2D
var _board
var _frame := 0
var _phase := 0
var _fail := 0
var _center := Vector2(960, 540)
var _count_before_accept := 0

const AppCfg = preload("res://scripts/app_config.gd")


func _initialize() -> void:
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_board = _main.get_node("UILayer/BoardPanel")
	print("[TEST] main scene instantiated")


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


## 模拟遥控器确认键（KEY_ENTER 与 Android DPAD_CENTER 映射一致），可触发 Button.pressed
func _press() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_ENTER
	down.physical_keycode = KEY_ENTER
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventKey.new()
	up.keycode = KEY_ENTER
	up.physical_keycode = KEY_ENTER
	up.pressed = false
	Input.parse_input_event(up)


func _container() -> Node2D:
	return _main.get_node("WorldLayer/BallContainer")


func _balls() -> int:
	return _container().get_child_count()


func _process(_delta: float) -> bool:
	_frame += 1

	match _phase:
		0:  # 数据源断言（无需开板）
			if _frame == 3:
				_ok(ItemsDB.count("all") == 481, "ItemsDB all=481 (got %d)" % ItemsDB.count("all"))
				_ok(ItemsDB.count("tv") == 1, "ItemsDB tv=1 (got %d)" % ItemsDB.count("tv"))
				_ok(ItemsDB.count("emoji") == 480, "ItemsDB emoji=480 (got %d)" % ItemsDB.count("emoji"))

				var all := ItemsDB.get_items("all")
				var ids := {}
				var assets := {}
				var dup_id := false
				var dup_asset := false
				var bad_field := false
				var placeholder_hit := false
				for it in all:
					var id := String(it["id"])
					if ids.has(id):
						dup_id = true
					ids[id] = true
					for key in ["id", "name", "category", "render", "asset", "size"]:
						if not it.has(key):
							bad_field = true
					if String(it["name"]).find("占位") >= 0:
						placeholder_hit = true
					if String(it["render"]) == "glyph":
						var a := String(it["asset"])
						if assets.has(a):
							dup_asset = true
						assets[a] = true
				_ok(not dup_id, "no duplicate item id")
				_ok(not dup_asset, "no duplicate emoji glyph")
				_ok(not bad_field, "all items have required fields")
				_ok(not placeholder_hit, "no placeholder name in data source")

				var emoji_glyphs := 0
				for it in ItemsDB.get_items("emoji"):
					if String(it["render"]) == "glyph":
						emoji_glyphs += 1
				_ok(emoji_glyphs == 480, "all emoji items render=glyph")

				_ok(EmojiFont.get_font() != null, "emoji font resolved (color/system or bundled)")

				# 列表已按当前 Tab 构建：不应再有占位文本
				var cells: Array = _board.get_cells()
				_ok(cells.size() == 481, "ALL tab builds 481 cells (got %d)" % cells.size())
				var placeholder_cell := false
				for i in cells.size():
					if _board.cell_text(i).find("占位") >= 0:
						placeholder_cell = true
				_ok(not placeholder_cell, "no placeholder cell in list")
				_send("ui_cancel")
				_phase = 1
				_frame = 0

		1:  # 桌板呼出完成后，切到「电视」Tab 验证过滤 + 无信号框
			if _frame == 40:
				_ok(_board.state == _board.State.SHOWN, "board SHOWN")
				_board.select_tab(1, false)
				_phase = 2
				_frame = 0

		2:
			if _frame == 3:
				var tv_cells: Array = _board.get_cells()
				_ok(tv_cells.size() == 1, "TV tab shows only 1 item (got %d)" % tv_cells.size())
				var cell: Control = tv_cells[0]
				_ok(_board.cell_text(0) == "无信号", "TV cell text is 无信号 (got %s)" % _board.cell_text(0))
				# 视觉由自绘层承担：断言其使用的样式（1px 白边）
				var sb: StyleBoxFlat = _board.cell_stylebox(0)
				_ok(sb != null and sb.border_width_top == 1 and sb.border_width_bottom == 1, "TV cell 1px border")
				_ok(sb != null and sb.border_color == Color(1, 1, 1, 1), "TV cell white border")
				# 点击条目：桌板保持呼出，屏幕中心生成无信号框
				cell.grab_focus()
				_press()
				_phase = 3
				_frame = 0

		3:
			if _frame == 2:
				_ok(_balls() == 1, "click TV item spawns 1 ball (got %d)" % _balls())
				_ok(_board.state == _board.State.SHOWN, "board stays SHOWN after item press")
				if _balls() > 0:
					var ball = _container().get_child(_balls() - 1)
					_ok(ball.position.distance_to(_center) < 30.0, "spawned at screen center (got %s)" % str(ball.position))
					_ok(ball.half_size == Vector2(160, 90), "no_signal half_size=(160,90) (got %s)" % str(ball.half_size))
					var frame_panel: Panel = null
					var frame_label: Label = null
					for ch in ball.get_children():
						if ch is Panel:
							frame_panel = ch
							for sub in ch.get_children():
								if sub is Label:
									frame_label = sub
					_ok(frame_panel != null, "no_signal ball has Panel frame")
					var fsb: StyleBoxFlat = frame_panel.get_theme_stylebox("panel") if frame_panel else null
					_ok(fsb != null and fsb.border_width_top == 1, "no_signal frame 1px border")
					_ok(frame_label != null and frame_label.text == "无信号", "no_signal frame label 无信号")
				_board.select_tab(2, false)
				_phase = 4
				_frame = 0

		4:
			if _frame == 3:
				var em_cells: Array = _board.get_cells()
				_ok(em_cells.size() == 480, "Emoji tab shows 480 items (got %d)" % em_cells.size())
				var first: Control = em_cells[0]
				var font := EmojiFont.get_font()
				_ok(_board.cell_font(0) == font, "emoji cell uses resolved emoji font")
				_ok(_board.cell_text(0).length() > 0 and _board.cell_text(0).find("占位") < 0, "emoji cell shows glyph (got %s)" % _board.cell_text(0))
				# 连按 5 次确认：批量召唤，桌板不收起
				first.grab_focus()
				for i in 5:
					_press()
				_phase = 5
				_frame = 0

		5:
			if _frame == 3:
				_ok(_balls() == 6, "5 presses spawn 5 more (total 6, got %d)" % _balls())
				_ok(_board.state == _board.State.SHOWN, "board still SHOWN after 5 presses")
				if _balls() > 0:
					var ball = _container().get_child(_balls() - 1)
					_ok(ball.half_size == Vector2(40, 40), "emoji half_size=(40,40) (got %s)" % str(ball.half_size))
					var gl: Label = null
					for ch in ball.get_children():
						if ch is Label:
							gl = ch
					_ok(gl != null and gl.text.length() > 0, "emoji ball has glyph Label")
					_ok(gl != null and gl.get_theme_font("font") == EmojiFont.get_font(), "emoji ball uses emoji font")
				# 回到「全部」：全量条目
				_board.select_tab(0, false)
				_phase = 6
				_frame = 0

		6:
			if _frame == 3:
				_ok(_board.get_cells().size() == 481, "ALL tab back to 481 items")
				# 收起桌板 → 确认键不得再生成物体（生成仅限列表点击）
				_send("ui_cancel")
				_phase = 7
				_frame = 0

		7:
			if _frame == 40:
				_ok(_board.state == _board.State.HIDDEN, "board HIDDEN")
				_count_before_accept = _balls()
				_send("ui_accept")
				_phase = 8
				_frame = 0

		8:
			if _frame == 3:
				_ok(_balls() == _count_before_accept, "ui_accept spawns nothing when board hidden")
				# 上限淘汰：批量直调 spawn_item，计数不得超过 120
				for i in 130:
					_main.spawn_item({"render": "rect", "size": [64, 64]})
				_phase = 9
				_frame = 0

		9:
			if _frame == 3:
				_ok(_balls() == 120, "MAX_BALLS cap held at 120 (got %d)" % _balls())
				print("[TEST] failures=", _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				return true

	return false
