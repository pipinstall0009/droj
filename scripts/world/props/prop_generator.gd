extends Node3D
## ============================================================================
## PROP GENERATOR — базовый класс процедурных объектов зимнего биома.
## Часть 1 из 3: только архитектура генераторов и сами объекты.
## Система чанков, MultiMesh и освещение подключаются отдельно (части 2–3),
## поэтому здесь нет ни чанков, ни пулов, ни источников света.
##
## Детерминизм: setup(seed) вызывается ДО build(); один и тот же сид всегда
## даёт один и тот же объект (включая джиттер вершин и вариации цвета).
## ============================================================================

const Palette := preload("res://scripts/world/props/palette.gd")

## Глубина погружения в снег для объектов без сугробов (0.2–0.3 м).
const SINK_DEPTH: float = 0.25

var rng := RandomNumberGenerator.new()
var seed_value: int = 0


## Задать сид до build(): один сид — один объект.
func setup(prop_seed: int) -> void:
	seed_value = prop_seed
	rng.seed = prop_seed


## Лёгкая вариация яркости базового цвета (±6%) — цвет остаётся «из палитры».
func pick_color(base: Color) -> Color:
	var k: float = 1.0 + rng.randf_range(-0.06, 0.06)
	return Color(
		clampf(base.r * k, 0.0, 1.0),
		clampf(base.g * k, 0.0, 1.0),
		clampf(base.b * k, 0.0, 1.0),
		base.a
	)


## Материал объекта: плоский цвет, шершавый (0.9–1.0), без металла.
## emission задаётся только тёплым акцентом палитры (окна, костёр).
func make_material(color: Color, emission: Color = Color.BLACK,
		emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rng.randf_range(0.9, 1.0)
	mat.metallic = 0.0
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


## Приплюснутая снежная шапка сверху: на 10% шире объекта, чтобы снег
## «свисал» за край. half_width/half_depth — половины габаритов объекта.
func add_snow_cap(parent: Node3D, half_width: float, half_depth: float,
		top_y: float) -> MeshInstance3D:
	var cap := MeshInstance3D.new()
	cap.name = "SnowCap"
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 0.85
	mesh.radial_segments = 8
	mesh.rings = 3
	cap.mesh = mesh
	cap.material_override = make_material(Palette.SNOW)
	cap.scale = Vector3(
		half_width * 1.1,
		maxf(half_width, half_depth) * 0.35,
		half_depth * 1.1
	)
	cap.position = Vector3(0.0, top_y, 0.0)
	parent.add_child(cap)
	return cap


## 2–4 сугроба-«блина» у основания объекта.
func add_snow_drifts(parent: Node3D, footprint: float) -> void:
	var count: int = rng.randi_range(2, 4)
	for i in count:
		var angle: float = rng.randf() * TAU
		var dist: float = footprint * rng.randf_range(0.55, 0.85)
		var radius: float = footprint * rng.randf_range(0.28, 0.5)
		var drift := MeshInstance3D.new()
		drift.name = "SnowDrift%d" % i
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 0.75
		mesh.radial_segments = 7
		mesh.rings = 3
		drift.mesh = mesh
		drift.material_override = make_material(Palette.SNOW)
		drift.position = Vector3(cos(angle) * dist, radius * 0.16, sin(angle) * dist)
		parent.add_child(drift)


## Джиттер вершин примитива: ломает идеальные грани (камни, бочки).
## strength — в метрах (0.05–0.1). Общие вершины смещаются согласованно,
## поэтому меш без трещин; «рубленый» вид дают плоские нормали.
func jitter_primitive(mesh_instance: MeshInstance3D, strength: float) -> void:
	var primitive := mesh_instance.mesh as PrimitiveMesh
	if primitive == null or strength <= 0.0:
		return
	var arrays: Array = primitive.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in verts.size():
		verts[i] += Vector3(
			rng.randf_range(-strength, strength),
			rng.randf_range(-strength, strength),
			rng.randf_range(-strength, strength)
		)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	if indices.is_empty():
		for i in range(0, verts.size(), 3):
			st.add_vertex(verts[i])
			st.add_vertex(verts[i + 1])
			st.add_vertex(verts[i + 2])
	else:
		for idx in indices:
			st.add_vertex(verts[idx])
	st.generate_normals()
	mesh_instance.mesh = st.commit()
