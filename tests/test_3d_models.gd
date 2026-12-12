extends Node
## ============================================================================
## TEST 3D MODELS — проверка загрузки и инстанцирования GLB-моделей из
## assets/3д модели пробный вариант/.
##
## Проверяет:
##   • каждый файл существует (ResourceLoader.exists);
##   • каждый файл загружается как PackedScene;
##   • каждая сцена инстанцируется без ошибок;
##   • у каждой инстанции есть хотя бы один MeshInstance3D.
##
## Запуск (без окна, exit code 0 = pass, 1 = fail):
##   godot --headless --path . res://scenes/tests/test_3d_models.tscn
## ============================================================================

const MODELS_DIR := "res://assets/3д модели пробный вариант/"

## Имена файлов (уже переименованы, без UUID).
const MODEL_FILES: Array[String] = [
	"cp-hd.glb",
	"point_cloud.glb",
	"tripo_pbr_model.glb",
	"tripo_retarget_01.glb",
	"tripo_retarget_02.glb",
	"tripo_retarget_02_copy.glb",
	"tripo_rigging.glb",
]

## Расстояние между моделями при расстановке на полу.
const SPACING: float = 2.5

var _failures: int = 0


func _ready() -> void:
	var model_root: Node3D = Node3D.new()
	model_root.name = "ModelRoot"
	add_child(model_root)

	for i in MODEL_FILES.size():
		var file_name: String = MODEL_FILES[i]
		var full_path: String = MODELS_DIR + file_name
		_failures += _check_model(full_path, model_root, i)

	if _failures == 0:
		print("[3d-models-test] PASS: все %d моделей загружены и инстанцированы" % MODEL_FILES.size())
		get_tree().quit(0)
	else:
		printerr("[3d-models-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


## Проверяет одну модель: существует → загружается → инстанцируется → есть меши.
func _check_model(path: String, parent: Node3D, index: int) -> int:
	var failures: int = 0

	if not ResourceLoader.exists(path):
		printerr("[3d-models-test] FAIL: файл не найден: %s" % path)
		return 1

	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		printerr("[3d-models-test] FAIL: не загружается как PackedScene: %s" % path)
		return 1

	var instance: Node = packed.instantiate()
	if instance == null:
		printerr("[3d-models-test] FAIL: не инстанцируется: %s" % path)
		return 1

	# Размещаем модель на полу с отступом по индексу.
	if instance is Node3D:
		instance.position = Vector3(float(index) * SPACING, 0.0, 0.0)
	parent.add_child(instance)

	# Проверяем наличие хотя бы одного меша.
	var mesh_count: int = 0
	for node in instance.get_children():
		if node is MeshInstance3D:
			mesh_count += 1
		mesh_count += _count_meshes_recursive(node)

	if mesh_count == 0:
		printerr("[3d-models-test] FAIL: в '%s' нет MeshInstance3D" % path)
		failures += 1
	else:
		print("[3d-models-test] OK: %s — %d меш(а/ей)" % [path.get_file(), mesh_count])

	return failures


func _count_meshes_recursive(node: Node) -> int:
	var count: int = 0
	for child in node.get_children():
		if child is MeshInstance3D:
			count += 1
		count += _count_meshes_recursive(child)
	return count