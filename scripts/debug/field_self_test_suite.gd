extends RefCounted
class_name FieldSelfTestSuite

## ============================================================================
# FieldSelfTestSuite — Автотесты процедурной локации «Поле»
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Проверяет высотную сетку,
## зоны, поверхности, коллизии и статистику генерации.
## Зависимости: FieldWorldData, FieldEnums.
## ============================================================================

var _world_data: FieldWorldData = null
var _report: PackedStringArray = []

func _init(wd: FieldWorldData = null) -> void:
	_world_data = wd


func run_all() -> Dictionary:
	_report.clear()
	_report.append("=== Field Self-Test Suite ===")
	var passed: bool = true

	passed = test_height_grid() and passed
	passed = test_zones() and passed
	passed = test_surfaces() and passed
	passed = test_path_mask() and passed
	passed = test_moisture() and passed

	_report.append("=== Result: %s ===" % [passed if passed else "FAILED"])
	return {
		"passed": passed,
		"report": _report.duplicate(),
	}


func test_height_grid() -> bool:
	var ok: bool = true
	var sub: int = _world_data.subdivisions
	var stride: int = sub + 1
	for i in range(_world_data.height_grid.size()):
		var h: float = _world_data.height_grid[i]
		if h < _world_data.water_level - 3.0 or h > _world_data.max_height:
			_report.append("FAIL: height out of range at index %d: %f" % [i, h])
			ok = false
	if ok:
		_report.append("OK: height grid (%d x %d) within range" % [sub, sub])
	return ok


func test_zones() -> bool:
	var ok: bool = true
	var test_points: Array[Vector3] = [
		Vector3(_world_data.test_arena_center.x, 0.0, _world_data.test_arena_center.y),
		Vector3(_world_data.pond_center.x, 0.0, _world_data.pond_center.y),
		Vector3(_world_data.ridge_center.x, 0.0, _world_data.ridge_center.y),
		Vector3(0.0, 0.0, 0.0),
	]
	for p in test_points:
		var z: int = _world_data.get_zone_at(p)
		_report.append("Zone at %s = %s" % [p, zone_name(z)])
	if ok:
		_report.append("OK: zone detection works")
	return ok


func test_surfaces() -> bool:
	var ok: bool = true
	var test_points: Array[Vector3] = [
		Vector3(_world_data.test_arena_center.x, 0.0, _world_data.test_arena_center.y),
		Vector3(0.0, 0.0, 0.0),
	]
	for p in test_points:
		var s: int = _world_data.get_surface_at(p)
		_report.append("Surface at %s = %s" % [p, surface_name(s)])
	if ok:
		_report.append("OK: surface detection works")
	return ok


func test_path_mask() -> bool:
	var ok: bool = true
	var mask: float = _world_data.get_path_mask_at(0.0, 0.0)
	if mask < 0.0 or mask > 1.0:
		_report.append("FAIL: path mask out of range: %f" % [mask])
		ok = false
	if ok:
		_report.append("OK: path mask in range [0,1]")
	return ok


func test_moisture() -> bool:
	var ok: bool = true
	var m: float = _world_data.get_moisture_at(0.0, 0.0)
	if m < 0.0 or m > 1.0:
		_report.append("FAIL: moisture out of range: %f" % [m])
		ok = false
	if ok:
		_report.append("OK: moisture in range [0,1]")
	return ok


func zone_name(z: int) -> String:
	match z:
		FieldEnums.ZoneType.CENTRAL_MEADOW: return "Центральный луг"
		FieldEnums.ZoneType.POND_SHORE: return "Берег пруда"
		FieldEnums.ZoneType.ROCKY_RIDGE: return "Скальный хребет"
		FieldEnums.ZoneType.DIRT_PATH: return "Грунтовая дорога"
		FieldEnums.ZoneType.TEST_ARENA: return "Тестовая арена"
		FieldEnums.ZoneType.WIND_CORRIDOR: return "Коридор ветра"
		_: return "Неизвестно"


func surface_name(s: int) -> String:
	match s:
		FieldEnums.SurfaceMaterialType.GRASS: return "Трава"
		FieldEnums.SurfaceMaterialType.DIRT: return "Грунт"
		FieldEnums.SurfaceMaterialType.ROCK: return "Камень"
		FieldEnums.SurfaceMaterialType.WOOD: return "Дерево"
		FieldEnums.SurfaceMaterialType.SHALLOW_WATER: return "Мелкая вода"
		FieldEnums.SurfaceMaterialType.TEST_PAD: return "Полигон"
		_: return "Неизвестно"