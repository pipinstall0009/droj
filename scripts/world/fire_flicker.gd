extends Node3D
## ============================================================================
## МЕРЦАНИЕ ОГНЯ — один _process на все костры сцены.
## Синусоиды разной частоты + лёгкий рандом, БЕЗ аллокаций в кадре:
## массивы переиспользуются, мёртвые ссылки (чанк выгружен) выбрасываются
## на месте. Свет создаётся стримером чанков, сюда только регистрируется.
## ============================================================================

var _lights: Array[OmniLight3D] = []
var _base_energy: Array[float] = []
var _phase: Array[float] = []
var _time: float = 0.0


## Зарегистрировать источник (базовая энергия запоминается как опорная).
func register(light: OmniLight3D) -> void:
	_lights.append(light)
	_base_energy.append(light.light_energy)
	_phase.append(randf() * TAU)


func active_count() -> int:
	return _lights.size()


func _process(delta: float) -> void:
	_time += delta
	for i in range(_lights.size() - 1, -1, -1):
		var light := _lights[i]
		if not is_instance_valid(light):
			_lights.remove_at(i)
			_base_energy.remove_at(i)
			_phase.remove_at(i)
			continue
		var phase := _phase[i]
		# 0.88 … 1.04 — тление и всплески, без заметного «стробоскопа».
		var k := 0.88 + 0.08 * sin(_time * 7.3 + phase) \
			+ 0.04 * sin(_time * 13.1 + phase * 1.7) \
			+ randf_range(-0.02, 0.02)
		light.light_energy = _base_energy[i] * k
