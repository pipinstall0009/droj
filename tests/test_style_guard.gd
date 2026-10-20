extends Node
## ============================================================================
## STYLE GUARD TEST — дешёвый страж текста в наших скриптах.
##
## Ловит ровно тот класс порчи, который уже случался: ASCII-патчи затирали
## кириллицу в комментариях и строках в «????». Также ловит BOM в начале файла
## (Godot его терпит, но диффы и grep от него страдают).
##
## Границы: только res://scripts и res://tests, без addons и стороннего MCP.
## Запуск: godot --headless --path . res://scenes/tests/test_style_guard.tscn
## ============================================================================

const SCAN_DIRS: Array[String] = ["res://scripts", "res://tests"]
const SKIP_PATHS: Array[String] = [
	"scripts/mcp_interaction_server.gd",
	# сам страж содержит «????» в документации и в проверке — себя не сканирует
	"tests/test_style_guard.gd",
]

var _failures: int = 0
var _checked: int = 0


func _ready() -> void:
	for dir in SCAN_DIRS:
		_scan_dir(dir)
	if _failures == 0:
		print("[style-test] PASS: %d файлов, ни «????», ни BOM — ок" % _checked)
		get_tree().quit(0)
	else:
		printerr("[style-test] FAIL: %d нарушений в %d файлах" % [_failures, _checked])
		get_tree().quit(1)


func _scan_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		_fail("каталог не открылся: " + path)
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := path.path_join(entry)
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		if dir.current_is_dir():
			_scan_dir(full)
		elif entry.ends_with(".gd") or entry.ends_with(".tscn") or entry.ends_with(".tres"):
			_check_file(full)
		entry = dir.get_next()
	dir.list_dir_end()


func _check_file(path: String) -> void:
	var rel := path.trim_prefix("res://")
	for skip in SKIP_PATHS:
		if rel == skip:
			return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail("файл не открылся: " + rel)
		return
	var bytes := file.get_buffer(file.get_length())
	_checked += 1
	if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
		_fail("BOM в начале файла: " + rel)
	var text := bytes.get_string_from_utf8()
	var lines := text.split("\n")
	for i in lines.size():
		if lines[i].contains("????"):
			_fail("%s:%d — кириллица затёрта в «????»" % [rel, i + 1])


func _fail(message: String) -> void:
	_failures += 1
	printerr("[style-test] FAIL: " + message)
