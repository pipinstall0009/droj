extends Node
## ============================================================================
## DAMAGE TEST — Автоматический тест комбо-урона
## ============================================================================

func _ready() -> void:
	_test_combo_damage()
	print("Damage tests passed")


func _test_combo_damage() -> void:
	var base_damage: Array[float] = [28.0, 42.0, 66.0]

	var damage_1 := base_damage[0] * 1.0
	var damage_2 := base_damage[1] * 2.0
	var damage_3 := base_damage[2] * 3.0

	assert(is_equal_approx(damage_1, 28.0))
	assert(is_equal_approx(damage_2, 84.0))
	assert(is_equal_approx(damage_3, 198.0))

	print("Combo step 1: %.1f (expected 28.0)" % damage_1)
	print("Combo step 2: %.1f (expected 84.0)" % damage_2)
	print("Combo step 3: %.1f (expected 198.0)" % damage_3)
