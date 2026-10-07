class_name PerfOverlay
extends CanvasLayer

@onready var _label: Label = $Label

const SAMPLE_INTERVAL: float = 0.25
var _accum: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 128

func _process(delta: float) -> void:
	_accum += delta
	if _accum < SAMPLE_INTERVAL:
		return
	_accum = 0.0

	var fps: int = Engine.get_frames_per_second()
	var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prim: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objs: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var mem_static: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0

	_label.text = "FPS %d | DC %d | Prim %d | Obj %d\nProc %.2f ms | Phys %.2f ms | Nodes %d | Mem %.0f MB" % [
		fps, dc, prim, objs, proc_ms, phys_ms, node_count, mem_static
	]

	# Красная подсветка, если FPS падает ниже 45
	_label.modulate = Color.RED if fps < 45 else Color.WHITE
