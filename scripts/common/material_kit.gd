extends RefCounted
## ============================================================================
## MATERIAL KIT — единая фабрика плоских материалов в стиле проекта.
##
## До рефакторинга было три почти одинаковых реализации
## (`_make_material` в контроллере, `_mat` в модели героя, `make_material`
## в PropGenerator). Здесь общая база для первых двух; PropGenerator
## оставлен со своей (там roughness рандомится для вариации пропов).
##
## Стиль: плоский цвет, roughness 0.9–1.0 у пропов, металл только у стали,
## эмиссия — только у тёплых акцентов и глаз.
## ============================================================================


## Плоский материал. emission_energy > 0 включает эмиссию.
static func flat(color: Color, roughness: float, metallic: float = 0.0,
		emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = emission_energy
	return material
