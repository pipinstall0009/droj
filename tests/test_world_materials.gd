extends Node
## ============================================================================
## WORLD MATERIALS TEST — кэш материалов мира после выноса из world_builder.
## Проверяет:
##   • один ключ — один Resource (повторный вызов возвращает тот же объект);
##   • разные ключи — разные материалы;
##   • параметры первого вызова не перезаписываются вторым;
##   • emission включается только при emission_energy > 0;
##   • roughness_texture появляется только при enable_detail = true.
## Запуск: godot --headless --path . res://scenes/tests/test_world_materials.tscn
## ============================================================================

const WorldMaterials := preload("res://scripts/world/props/terrain_materials_overview.gd")

var _failures: int = 0


func _ready() -> void:
	var kit := WorldMaterials.new()
	kit.enable_detail = false

	var wall_a := kit.get_or_create(&"wall", Color(0.3, 0.25, 0.2), 0.9)
	var wall_b := kit.get_or_create(&"wall", Color(0.3, 0.25, 0.2), 0.9)
	_expect(wall_a == wall_b, "один ключ должен давать один Resource")
	_expect(kit.size() == 1, "кэш должен содержать 1 материал, а не %d" % kit.size())

	var roof := kit.get_or_create(&"roof", Color(0.2, 0.2, 0.22), 0.7)
	_expect(roof != wall_a, "разные ключи не должны делить Resource")
	_expect(kit.size() == 2, "кэш должен содержать 2 материала")

	# Повторный вызов с другим альбедо не перезаписывает первый вариант.
	var wall_c := kit.get_or_create(&"wall", Color(1.0, 0.0, 0.0), 0.2)
	_expect(wall_c == wall_a, "повторный ключ обязан вернуть первый Resource")
	_expect(wall_c.albedo_color.is_equal_approx(Color(0.3, 0.25, 0.2)),
		"альбедо первого материала не должно меняться")
	_expect(is_equal_approx(wall_c.roughness, 0.9), "roughness не должен перезаписываться")

	# Emission.
	var plain := kit.get_or_create(&"plain", Color(0.5, 0.5, 0.5), 1.0)
	_expect(not plain.emission_enabled, "без emission_energy эмиссия выключена")
	var glow := kit.get_or_create(&"glow", Color(1.0, 0.8, 0.5), 1.0, 0.0,
		Color(1.0, 0.7, 0.3), 1.7)
	_expect(glow.emission_enabled, "при emission_energy > 0 эмиссия включена")
	_expect(is_equal_approx(glow.emission_energy_multiplier, 1.7),
		"энергия эмиссии должна сохраняться")

	# Детализация шероховатости.
	_expect(plain.roughness_texture == null, "при enable_detail = false текстуры нет")
	var detailed_kit := WorldMaterials.new()
	detailed_kit.enable_detail = true
	var detailed := detailed_kit.get_or_create(&"detail", Color(0.4, 0.4, 0.4), 0.95)
	_expect(detailed.roughness_texture != null, "при enable_detail = true нужна текстура")
	_expect(detailed.uv1_triplanar and detailed.uv1_world_triplanar,
		"трипланар обязателен: у примитивов нет UV")

	if _failures == 0:
		print("[materials-test] PASS: кэш, эмиссия, трипланар и детализация — ок")
		get_tree().quit(0)
	else:
		printerr("[materials-test] FAIL: %d проверок провалено" % _failures)
		get_tree().quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("[materials-test] FAIL: " + message)
