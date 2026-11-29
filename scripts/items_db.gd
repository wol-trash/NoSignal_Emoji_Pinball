class_name ItemsDB
extends RefCounted
## 数据源加载器：解析 data/items.json，按分类查询（阶段三）
## 字段：id / name / category(tv|emoji) / render(no_signal|glyph|rect) / asset / size[w,h]

const PATH := "res://data/items.json"
const REQUIRED_FIELDS := ["id", "name", "category", "render", "asset", "size"]

static var _items: Array = []
static var _loaded := false


## 解析并校验；失败时 push_error 并返回已解析部分（不崩溃）
static func load_all() -> Array:
	if _loaded:
		return _items
	_loaded = true

	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_error("[ItemsDB] 无法打开数据文件: %s" % PATH)
		return _items
	var text := f.get_as_text()
	f.close()

	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY or not data.has("items"):
		push_error("[ItemsDB] JSON 结构非法: %s" % PATH)
		return _items

	var seen := {}
	for raw in data["items"]:
		if typeof(raw) != TYPE_DICTIONARY:
			push_error("[ItemsDB] 条目不是字典，已跳过")
			continue
		var valid := true
		for key in REQUIRED_FIELDS:
			if not raw.has(key):
				push_error("[ItemsDB] 条目缺少字段 %s: %s" % [key, str(raw)])
				valid = false
				break
		if not valid:
			continue
		var id := String(raw["id"])
		if seen.has(id):
			push_error("[ItemsDB] 重复 id，已跳过: %s" % id)
			continue
		seen[id] = true
		_items.append(raw.duplicate(true))

	return _items


## category = "all" 返回全量；其余精确匹配
static func get_items(category: String) -> Array:
	var all := load_all()
	if category == "all":
		return all
	var out: Array = []
	for it in all:
		if String(it["category"]) == category:
			out.append(it)
	return out


static func count(category: String) -> int:
	return get_items(category).size()
