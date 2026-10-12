extends Node
## ============================================================================
## DAMAGE TEST — функциональный тест боевого пути урона.
## Поднимает реальный Enemy и вызывает take_damage(): проверяет уменьшение HP
## и летальный исход, а не только арифметику комбо-множителей.
## Запуск: главной сценой (res://scenes/tests/test_damage.tscn).
## ============================================================================

const NON_LETHAL_DAMAGE: float = 28.0
const COMBO_MULTIPLIER: float = 2.0


func _ready() -> void:
	var failures: int = 0
	failures += _test_damage_reduces_hp()
	failures += _test_lethal_damage_kills()
	if failures == 0:
		print("Damage tests passed")
	else:
		printerr("Damage tests FAILED (failures=%d)" % failures)


## Один нелетальный удар: HP падает на damage * combo_multiplier.
func _test_damage_reduces_hp() -> int:
	var enemy: Enemy = _spawn_enemy()
	var start_hp: float = enemy.get_hp()
	enemy.take_damage(NON_LETHAL_DAMAGE, enemy.global_position + Vector3(0.0, 1.0, 0.0), COMBO_MULTIPLIER)
	var expected_hp: float = maxf(start_hp - NON_LETHAL_DAMAGE * COMBO_MULTIPLIER, 0.0)
	var ok: bool = enemy.get_is_alive() and is_equal_approx(enemy.get_hp(), expected_hp)
	if ok:
		print("take_damage (combo x%.1f): %.1f -> %.1f OK" % [COMBO_MULTIPLIER, start_hp, enemy.get_hp()])
	else:
		printerr("take_damage: expected HP %.1f, got %.1f (alive=%s)" % [expected_hp, enemy.get_hp(), str(enemy.get_is_alive())])
	enemy.queue_free()
	return 0 if ok else 1


## Летальный урон: HP не уходит ниже нуля, враг помечен мёртвым.
func _test_lethal_damage_kills() -> int:
	var enemy: Enemy = _spawn_enemy()
	enemy.take_damage(enemy.get_max_hp() + 1.0, enemy.global_position)
	var ok: bool = not enemy.get_is_alive() and is_zero_approx(enemy.get_hp())
	if ok:
		print("lethal take_damage: HP=%.1f, alive=false OK" % enemy.get_hp())
	else:
		printerr("lethal take_damage: HP=%.1f, alive=%s (expected HP=0.0 и смерть)" % [enemy.get_hp(), str(enemy.get_is_alive())])
	enemy.queue_free()
	return 0 if ok else 1


## Минимально валидный враг: MeshRoot обязателен для _ready(), иначе Enemy
## пишет критический дамп о ненайденном MeshRoot.
func _spawn_enemy() -> Enemy:
	var enemy: Enemy = Enemy.new()
	var mesh_root := Node3D.new()
	mesh_root.name = "MeshRoot"
	enemy.add_child(mesh_root)
	add_child(enemy)
	return enemy
