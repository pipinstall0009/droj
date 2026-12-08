class_name TerrainBuilder
extends RefCounted
## Рельеф и растительность (вынесено из WorldBuilder): холмы, камни, трава, скалы,
## деревья и забор — всё через MultiMesh (1 draw call на тип), плюс подложка
## коллизий GPU-частиц. Ничего не знает о раскладке посёлка сверх готового плана.

const WIND_SHADER := preload("res://shaders/wind.gdshader")


## Собирает весь рельеф и растительность в world_node. layout — готовый план
## VillageLayout; is_free — Callable(xz-позиция, радиус, запас) для проверки,
## что камень не встал на постройку; rng_seed продолжает последовательность
## раскладки, чтобы у каждого мира были свои камни/трава.
func build_terrain(world_node: Node3D, layout: Dictionary, is_free: Callable,
		rng_seed: int) -> void:
	var tree_trunks: Array[Transform3D] = []
	var tree_crowns: Array[Transform3D] = []
	var rock_transforms: Array[Transform3D] = []
	var grass_transforms: Array[Transform3D] = []
	var fence_rails: Array[Transform3D] = []
	var cliff_transforms: Array[Transform3D] = []

	# Холмы — перепады высот (крупные объекты, остаются отдельными мешами).
	for hill: Dictionary in layout["hills"]:
		_build_hill(world_node, hill["pos"], hill["radius"], hill["height"], hill["color"])

	var rng := RandomNumberGenerator.new()
	# Сид продолжает последовательность раскладки: у каждого мира свои камни/трава.
	rng.seed = rng_seed

	# --- Камни: 1 MultiMesh вместо 16 MeshInstance3D.
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 2.0
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 5
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.25, 0.26, 0.28)
	rock_mat.roughness = 0.95
	for i in range(16):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(4.0, 20.0)
		var p := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		# Камни не ставим на поляну спавна, дороги и места построек.
		if not is_free.call(p, 1.0, 0.2):
			continue
		var r := rng.randf_range(0.35, 1.1)
		var b := Basis.IDENTITY.rotated(Vector3.UP, rng.randf_range(-PI, PI))
		b = b.scaled(Vector3(r, r * 0.7, r))
		rock_transforms.append(Transform3D(b, p + Vector3(0, r * 0.7, 0)))
	_commit_multimesh(world_node, rock_mesh, rock_transforms, 45.0, 6.0)

	# --- Трава: 1 MultiMesh вместо 144 лезвий (шейдер ветра работает в MultiMesh).
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.015
	blade_mesh.bottom_radius = 0.035
	blade_mesh.height = 0.8
	blade_mesh.radial_segments = 5
	var grass_mat := _make_wind_material(Color(0.12, 0.22, 0.11))
	for i in range(36):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(2.0, 24.0)
		var px := cos(ang) * rad
		var pz := sin(ang) * rad
		var s := rng.randf_range(0.5, 1.3)
		for b_i in range(4):
			var bh := rng.randf_range(0.6, 1.25) / 0.8
			var bb := Basis.IDENTITY.rotated(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))
			bb = bb.rotated(Vector3.FORWARD, rng.randf_range(-0.28, 0.28))
			bb = bb.scaled(Vector3(s, bh, s))
			var bp := Vector3(px + rng.randf_range(-0.25, 0.25), bh * 0.4, pz + rng.randf_range(-0.25, 0.25))
			grass_transforms.append(Transform3D(bb, bp))
	_commit_multimesh(world_node, blade_mesh, grass_transforms, 22.0, 4.0)

	# --- Скалы: 1 MultiMesh + коллизии-оболочки на периметре карты.
	var cliff_mesh := SphereMesh.new()
	cliff_mesh.radius = 4.0
	cliff_mesh.height = 8.0
	cliff_mesh.radial_segments = 7
	cliff_mesh.rings = 3
	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_color = Color(0.16, 0.17, 0.19)
	cliff_mat.roughness = 1.0
	for i in range(14):
		var ang := TAU * float(i) / 14.0
		var p := Vector3(cos(ang) * 41.0, 0.0, sin(ang) * 41.0)
		var h := rng.randf_range(2.5, 4.5)
		var b := Basis(Vector3.UP, ang).scaled(Vector3(1.4, 1.0, 0.8))
		cliff_transforms.append(Transform3D(b, p + Vector3(0, h * 0.4, 3.5)))
		var sb := StaticBody3D.new()
		sb.position = p + Vector3(0, h * 0.4, 3.5)
		sb.rotation.y = ang
		world_node.add_child(sb)
		var col := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = 4.0
		col.shape = shape
		col.scale = Vector3(1.4, 1.0, 0.8)
		sb.add_child(col)
	_commit_multimesh(world_node, cliff_mesh, cliff_transforms, 120.0, 15.0)

	# --- Деревья: 2 MultiMesh (стволы + кроны) и капсульные коллизии стволов.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 2.2
	trunk_mesh.radial_segments = 8
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.2, 0.13, 0.08)
	trunk_mat.roughness = 1.0
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.25
	crown_mesh.height = 2.2
	crown_mesh.radial_segments = 6
	crown_mesh.rings = 4
	var leaf_mat := _make_wind_material(Color(0.1, 0.19, 0.12))
	crown_mesh.material = leaf_mat
	for t: Vector3 in layout["trees"]:
		var s := rng.randf_range(0.8, 1.5)
		tree_trunks.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(t.x, 1.1 * s, t.z)))
		tree_crowns.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 0.85, s)), Vector3(t.x, 3.0 * s, t.z)))
		var sb := StaticBody3D.new()
		sb.position = t
		world_node.add_child(sb)
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.height = 3.4 * s
		shape.radius = 0.9 * s
		col.shape = shape
		col.position.y = 1.7 * s
		sb.add_child(col)
	_commit_multimesh(world_node, trunk_mesh, tree_trunks, 65.0, 10.0)
	_commit_multimesh(world_node, crown_mesh, tree_crowns, 65.0, 10.0)

	# --- Забор: рейки одним MultiMesh (коллизии остаются у земли).
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(3.2, 0.08, 0.1)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.24, 0.17, 0.1)
	wood.roughness = 1.0
	var fence_side: int = int(layout.get("fence_side", 0))
	for i in range(-12, 13, 3):
		if i == 0:
			continue
		for y in [0.5, 1.0, 1.5]:
			var rail_basis: Basis = Basis.IDENTITY
			var rail_pos: Vector3 = Vector3(float(i), y, 12.0)
			match fence_side:
				1:
					rail_pos = Vector3(float(i), y, -12.0)
				2:
					rail_basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
					rail_pos = Vector3(12.0, y, float(i))
				3:
					rail_basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
					rail_pos = Vector3(-12.0, y, float(i))
			fence_rails.append(Transform3D(rail_basis, rail_pos))
	_commit_multimesh(world_node, rail_mesh, fence_rails, 35.0, 5.0)


## Материал с вершинным шейдером ветра — живые кроны и трава вместо кладбища геометрии.
func _make_wind_material(base_color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WIND_SHADER
	mat.set_shader_parameter("albedo", base_color)
	return mat


## Коммит массива трансформов в один MultiMeshInstance3D (1 draw call вместо N).
## visibility_range_end — дистанция, за которой рендерер выбрасывает инстансы.
## Экономит primitives/DC на траве, камнях, деревьях, которые всё равно не видны.
func _commit_multimesh(world_node: Node3D, base_mesh: PrimitiveMesh,
		transforms: Array[Transform3D], visibility_range_end: float = 0.0,
		visibility_range_margin: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = base_mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if visibility_range_end > 0.0:
		mmi.visibility_range_end = visibility_range_end
		mmi.visibility_range_end_margin = visibility_range_margin
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	world_node.add_child(mmi)


func _build_hill(world_node: Node3D, pos: Vector3, radius: float, height: float, col: Color) -> void:
	var hill := StaticBody3D.new()
	hill.position = pos
	world_node.add_child(hill)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 1.0
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = height * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	sm.material = mat
	m.mesh = sm
	m.position.y = height * 0.45
	hill.add_child(m)
	var col3 := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius * 0.95
	col3.shape = shape
	col3.position.y = height * 0.45
	hill.add_child(col3)


## Подложка коллизий для GPU-частиц: кубические осколки отскакивают от пола
## силами видеокарты (ParticleProcessMaterial.COLLISION_RIGID) — Physics Overload
## от CPU-линков RigidBody3D полностью исключён.
func setup_gpu_particle_collisions(world_node: Node3D) -> void:
	var gpu_col := GPUParticlesCollisionBox3D.new()
	gpu_col.name = "GlobalVoxelParticleCollision"
	gpu_col.size = Vector3(95.0, 2.0, 95.0)
	gpu_col.position = Vector3(0.0, -1.0, 0.0)
	world_node.add_child(gpu_col)
