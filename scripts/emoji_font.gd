class_name EmojiFont
extends RefCounted
## Emoji 字形来源：系统彩色字体优先 → 内置彩色 Twemoji(COLR) → 内置单色 NotoEmoji 兜底（阶段三）
## 说明：Android TV 若无可用 Emoji 字体，字形会渲染成豆腐块，故必须多层保障

const COLOR_PATH := "res://assets/fonts/Twemoji.ttf"
const FALLBACK_PATH := "res://assets/fonts/NotoEmoji-Regular.ttf"
const PROBE_CHARS := [0x1F600, 0x1F680, 0x2764, 0x1F4A9]

static var _font: Font = null
static var _resolved := false


static func get_font() -> Font:
	if _resolved:
		return _font
	_resolved = true

	# 1. 系统彩色 Emoji 字体
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray([
		"Noto Color Emoji", "NotoColorEmoji", "Noto Emoji",
		"Segoe UI Emoji", "Apple Color Emoji",
	])
	if _covers(sys):
		_font = sys
		print("[EmojiFont] 选用系统字体 name=%s" % _font.get_font_name())
		return _font

	# 2. 内置彩色字体（Twemoji COLRv0，黄脸表情）
	var color = load(COLOR_PATH)
	if color is Font and _covers(color):
		_font = color
		print("[EmojiFont] 选用内置彩色字体 name=%s" % _font.get_font_name())
		return _font

	# 3. 内置单色字体兜底
	var res = load(FALLBACK_PATH)
	if res is Font and _covers(res):
		_font = res
		print("[EmojiFont] 选用内置单色字体 name=%s" % _font.get_font_name())
		return _font

	# 4. 全不可用：返回 null，调用方回退文字呈现
	push_warning("[EmojiFont] 无可用 Emoji 字体，回退文字渲染")
	_font = null
	return null


static func _covers(f: Font) -> bool:
	for cp in PROBE_CHARS:
		if not f.has_char(cp):
			return false
	return true
