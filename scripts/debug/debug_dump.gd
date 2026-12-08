class_name DebugDump
extends RefCounted
## ============================================================================
## DEBUG DUMP — журнал и расширенные дампы для BugTracker (вынесено из
## debug_tracker.gd).
##
## Отвечает только за чёрный ящик: держит открытый дескриптор лога, копит
## историю последних шагов и печатает многострочный профиль железа/движка.
## Детекторы аномалий остаются в BugTracker (autoload-фасад), а логирование
## делегируется сюда.
##
## Пишет в res://ai_debug.log; в экспортной сборке — fallback на user://.
## ============================================================================

const LOG_FILE_PATH: String = "res://ai_debug.log"
const MAX_HISTORY_CAPACITY: int = 30

var _history: Array[String] = []
var _log_path: String = LOG_FILE_PATH
# Кэш открытого файла лога: дозапись без переоткрытия на каждую запись.
var _log_file: FileAccess = null


func _init() -> void:
	_clear_previous_log()


## Фиксация шага геймплея. Только debug-сборка: в release нет ни файла, ни
## консоли — пошаговое логирование (строка + flush на каждый шаг) не должно
## стоить кадра.
func step(action_description: String) -> void:
	if not OS.is_debug_build():
		return
	var timestamp: String = Time.get_time_string_from_system()
	var formatted_log: String = "[%s] [AI-STEP]: %s" % [timestamp, action_description]
	push_history(formatted_log)
	write_line(formatted_log)
	print_rich("[color=cyan]%s[/color]" % formatted_log)


## Расширенный дамп для ИИ: полная картина железа, движка и рендера.
func dump_critical_error(error_context: String, script_origin: String = "Unknown") -> void:
	var timestamp: String = Time.get_datetime_string_from_system()
	push_error("[AI-DIAGNOSTICS] [%s] -> %s" % [script_origin, error_context])

	var dump: Array[String] = []
	dump.append("\n==============================================================================")
	dump.append("!!! LEAD-LEVEL AUTOMATED PROFILER REPORT FOR AI AGENT !!!")
	dump.append("TIMESTAMP: %s | COMPONENT: %s" % [timestamp, script_origin])
	dump.append("CRITICAL METRIC VIOLATION: %s" % error_context)
	dump.append("------------------------------------------------------------------------------")
	dump.append("HARDWARE & ENGINE STATS:")
	dump.append("  - Current FPS                  : %d" % Performance.get_monitor(Performance.TIME_FPS))
	dump.append("  - Process Time (Frametime)     : %.4f ms" % (float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0))
	dump.append("  - Physics Time                 : %.4f ms" % (float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0))
	dump.append("  - VRAM (Video Memory Used)     : %.2f MB" % float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
	dump.append("  - RAM (Static System Memory)   : %.2f MB" % (float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0 / 1024.0))
	dump.append("  - Total Active Nodes in Hierarchy: %d" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	dump.append("  - Dead Nodes (Orphans) In Limbo: %d" % Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	dump.append("  - Engine Time Scale            : %.3f" % Engine.time_scale)
	dump.append("------------------------------------------------------------------------------")
	dump.append("3D RENDER ENGINE DATA:")
	dump.append("  - Draw Calls (Render Passes)   : %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	dump.append("  - Polygons/Triangles Rendered  : %d" % Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	dump.append("  - 3D Mesh Instances in Frame   : %d" % Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	dump.append("------------------------------------------------------------------------------")
	dump.append("LAST %d ACTIONS IN CHRONOLOGICAL ORDER:" % _history.size())
	for action in _history:
		dump.append("  %s" % action)
	dump.append("==============================================================================\n")

	for line in dump:
		write_line(line)


## Добавляет строку в историю, удерживая окно из последних MAX_HISTORY_CAPACITY.
func push_history(log_line: String) -> void:
	_history.append(log_line)
	trim_history()


## Обрезает историю до лимита (страховка для аудита целостности данных).
func trim_history() -> void:
	while _history.size() > MAX_HISTORY_CAPACITY:
		_history.pop_front()


## Записывает одну строку в лог (с дозаписью и flush).
func write_line(text: String) -> void:
	var file := _ensure_log_file()
	if file == null:
		return
	file.seek_end()
	file.store_line(text)
	file.flush()


func close() -> void:
	if _log_file != null and _log_file.is_open():
		_log_file.close()
		_log_file = null


## Открывает лог один раз и держит дескриптор до выгрузки — вместо
## FileAccess.open()/close() на каждую запись (сильное трение на диске в бою).
func _ensure_log_file() -> FileAccess:
	if _log_file != null and _log_file.is_open():
		return _log_file
	_log_file = FileAccess.open(_log_path, FileAccess.READ_WRITE)
	if _log_file == null and _log_path == LOG_FILE_PATH:
		_log_path = "user://ai_debug.log"
		_log_file = FileAccess.open(_log_path, FileAccess.READ_WRITE)
	return _log_file


func _clear_previous_log() -> void:
	var file := FileAccess.open(_log_path, FileAccess.WRITE)
	if file:
		file.store_line("[SYSTEM INITIALIZATION] New Debug Session Started: " + Time.get_datetime_string_from_system())
		file.close()
