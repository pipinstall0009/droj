extends RefCounted
class_name FieldWorldBuilder

## ============================================================================
# FieldWorldBuilder — Растительность, пропы, заборы, арена (без примитивов)
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Спавнит траву, цветы, деревья,
## кусты, валуны, забор, тестовую арену и интерактивные объекты.
## Зависимости: FieldWorldData, ProceduralMeshBuilder, FieldEnums, FieldMath.
## ============================================================================

var grass_chunks: Array[MeshInstance3D] = []
var total_grass_instances: int = 0
var total_flower_instances: int = 0
var total_prop_instances: int = 0
var interactables: Array = []

var _world_data: FieldWorldData
var _rng: FieldMath.SeededRNG
var _shader_lib: ProceduralShaderLibrary

func _init(parent: Node3D, wd: FieldWorldData, shader_lib: ProceduralShaderLibrary, rng: FieldMath.SeededRNG) -> void:
	_world_data = wd
	_rng = rng
	_shader_lib = shader_lib


func build_all(root: Node3D, grass_chunk_grid: int, grass_blades_per_chunk: int,
		flower_count: int, tree_count: int, bush_count: int, boulder_count: int,
		fence_enabled: bool) -> void:
	_build_grass_chunks(root, grass_chunk_grid, grass_blades_per_chunk)
	_build_flowers(root, flower_count)
	_build_trees(root, tree_count)
	_build_bushes(root, bush_count)
	_build_boulders(root, boulder_count)
	if fence_enabled:
		_build_fence(root)
	_build_test_arena(root)


func _build_grass_chunks(root: Node3D, chunk_grid: int, blades_per_chunk: int) -> void:
	var half: float = _world_data.size * 0.5

	for cz in range(chunk_grid):
		for cx in range(chunk_grid):
			var cx_min: float = -half + float(cx) / float(chunk_grid) * _world_data.size
			var cz_min: float = -half + float(cz) / float(chunk_grid) * _world_data.size
			var cx_max: float = -half + float(cx + 1) / float(chunk_grid) * _world_data.size
			var cz_max: float = -half + float(cz + 1) / float(chunk_grid) * _world_data.size

			var multi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			multi.name = "GrassChunk_%d_%d" % [cx, cz]
			var mm: MultiMesh = MultiMesh.new()
			mm.mesh = _make_grass_blade_mesh()
			mm.instance_count = blades_per_chunk
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.color_format = MultiMesh.COLOR_NONE
			mm.custom_a_format = MultiMesh.CUSTOM_A_NONE

			var transforms: Array[Transform3D] = []
			for _i in range(blades_per_chunk):
				var rx: float = _rng.randf_range(cx_min, cx_max)
				var rz: float = _rng.randf_range(cz_min, cz_max)
				var h: float = _world_data.get_height_at(rx, rz)
				if h < _world_data.water_level + 0.5:
					continue
				var n: Vector3 = _world_data.get_normal_at(rx, rz)
				if n.y < 0.7:
					continue
				var scale: float = _rng.randf_range(0.8, 1.2)
				var rot: float = _rng.randf_range(0.0, TAU)
				var t: Transform3D = Transform3D(Basis(Vector3.UP, rot), Vector3(rx, h + 0.05, rz))
				t = t * Transform3D(Basis.IDENTITY, Vector3(scale, scale, scale))
				transforms.append(t)
				total_grass_instances += 1

			mm.set_instance_array(transforms)
			multi.multimesh = mm
			root.add_child(multi)
			grass_chunks.append(multi)


func _make_grass_blade_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w: float = 0.04
	var h: float = 0.55
	var verts: Array[Vector3] = [
		Vector3(-w * 0.5, 0.0, 0.0),
		Vector3(w * 0.5, 0.0, 0.0),
		Vector3(0.0, h, 0.0),
	]
	var norms: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP]
	var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)]
	for i in range(3):
		st.set_normal(norms[i])
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])
	st.add_index(0)
	st.add_index(1)
	st.add_index(2)
	var m: Mesh = st.commit()
	return m


func _build_flowers(root: Node3D, count_target: int) -> void:
	var flower_mesh: Mesh = _make_flower_mesh()
	var count: int = 0
	for _i in range(count_target):
		var rx: float = _rng.randf_range(-_world_data.half_size, _world_data.half_size)
		var rz: float = _rng.randf_range(-_world_data.half_size, _world_data.half_size)
		var h: float = _world_data.get_height_at(rx, rz)
		if h < _world_data.water_level + 0.8:
			continue
		var n: Vector3 = _world_data.get_normal_at(rx, rz)
		if n.y < 0.75:
			continue
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.mesh = flower_mesh
		inst.position = Vector3(rx, h + 0.02, rz)
		inst.rotation.y = _rng.randf_range(0.0, TAU)
		var scale: float = _rng.randf_range(0.7, 1.1)
		inst.scale = Vector3(scale, scale, scale)
		root.add_child(inst)
		count += 1
	total_flower_instances = count


func _make_flower_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = 0.06
	var h: float = 0.25
	var verts: Array[Vector3] = [
		Vector3(-r, 0.0, 0.0), Vector3(r, 0.0, 0.0), Vector3(0.0, h, 0.0),
		Vector3(-r, h * 0.5, 0.0), Vector3(r, h * 0.5, 0.0), Vector3(0.0, h * 1.5, 0.0),
	]
	for i in range(6):
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(verts[i])
	st.add_index(0)
	st.add_index(1)
	st.add_index(2)
	st.add_index(3)
	st.add_index(4)
	st.add_index(5)
	return st.commit()


func _build_trees(root: Node3D, count_target: int) -> void:
	var tree_mesh: Mesh = _make_tree_mesh()
	for _i in range(count_target):
		var rx: float = _rng.randf_range(-_world_data.half_size + 10.0, _world_data.half_size - 10.0)
		var rz: float = _rng.randf_range(-_world_data.half_size + 10.0, _world_data.half_size - 10.0)
		var h: float = _world_data.get_height_at(rx, rz)
		if h < _world_data.water_level + 1.0:
			continue
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.mesh = tree_mesh
		inst.position = Vector3(rx, h, rz)
		inst.rotation.y = _rng.randf_range(0.0, TAU)
		var scale: float = _rng.randf_range(0.8, 1.4)
		inst.scale = Vector3(scale, scale, scale)
		root.add_child(inst)


func _make_tree_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshBuilder._add_cylinder_static(st, 0.15, 2.5, Vector3(0.0, 0.0, 0.0), Vector3.ZERO)
	for _ in range(4):
		var oy: float = _rng.randf_range(1.5, 3.0)
		var ox: float = _rng.randf_range(-0.6, 0.6)
		var oz: float = _rng.randf_range(-0.6, 0.6)
		var tr: float = _rng.randf_range(0.7, 1.2)
		var ty: float = _rng.randf_range(0.8, 1.2)
		var tz: float = _rng.randf_range(0.7, 1.2)
		ProceduralMeshBuilder._add_box_static(st, Vector3(tr, ty, tz), Vector3(ox, oy + ty * 0.5, oz), Vector3.ZERO)
	return st.commit()


func _build_bushes(root: Node3D, count_target: int) -> void:
	var bush_mesh: Mesh = _make_bush_mesh()
	for _i in range(count_target):
		var rx: float = _rng.randf_range(-_world_data.half_size + 8.0, _world_data.half_size - 8.0)
		var rz: float = _rng.randf_range(-_world_data.half_size + 8.0, _world_data.half_size - 8.0)
		var h: float = _world_data.get_height_at(rx, rz)
		if h < _world_data.water_level + 0.8:
			continue
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.mesh = bush_mesh
		inst.position = Vector3(rx, h + 0.2, rz)
		inst.scale = Vector3(_rng.randf_range(0.6, 1.0), _rng.randf_range(0.5, 0.8), _rng.randf_range(0.6, 1.0))
		root.add_child(inst)


func _make_bush_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshBuilder._add_cylinder_static(st, 0.4, 0.6, Vector3.ZERO, Vector3.ZERO)
	return st.commit()


func _build_boulders(root: Node3D, count_target: int) -> void:
	var rock_mesh: Mesh = _make_boulder_mesh()
	for _i in range(count_target):
		var rx: float = _rng.randf_range(-_world_data.half_size + 8.0, _world_data.half_size - 8.0)
		var rz: float = _rng.randf_range(-_world_data.half_size + 8.0, _world_data.half_size - 8.0)
		var h: float = _world_data.get_height_at(rx, rz)
		var n: Vector3 = _world_data.get_normal_at(rx, rz)
		if n.y < 0.7:
			continue
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.mesh = rock_mesh
		inst.position = Vector3(rx, h, rz)
		var scale: float = _rng.randf_range(0.5, 1.2)
		inst.scale = Vector3(scale, scale * 0.6, scale)
		root.add_child(inst)


func _make_boulder_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshBuilder._add_box_static(st, Vector3(1.0, 0.7, 1.0), Vector3.ZERO, Vector3.ZERO)
	return st.commit()


func _build_fence(root: Node3D) -> void:
	var post_mesh: Mesh = _make_fence_post_mesh()
	var rail_mesh: Mesh = _make_fence_rail_mesh()
	var fence_len: float = 160.0
	var spacing: float = 3.0
	for i in range(int(fence_len / spacing)):
		var x: float = -80.0 + float(i) * spacing
		var z: float = 72.0
		var h: float = _world_data.get_height_at(x, z)
		var post: MeshInstance3D = MeshInstance3D.new()
		post.mesh = post_mesh
		post.position = Vector3(x, h + 0.7, z)
		root.add_child(post)
		var rail: MeshInstance3D = MeshInstance3D.new()
		rail.mesh = rail_mesh
		rail.position = Vector3(x, h + 1.2, z)
		root.add_child(rail)


func _make_fence_post_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshBuilder._add_cylinder_static(st, 0.08, 1.4, Vector3.ZERO, Vector3.ZERO)
	return st.commit()


func _make_fence_rail_mesh() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshBuilder._add_box_static(st, Vector3(2.8, 0.06, 0.06), Vector3.ZERO, Vector3.ZERO)
	return st.commit()


func _build_test_arena(root: Node3D) -> void:
	var centre: Vector2 = _world_data.test_arena_center
	var radius: float = _world_data.test_arena_radius
	var h: float = _world_data.get_height_at(centre.x, centre.y)

	var pad: MeshInstance3D = MeshInstance3D.new()
	pad.mesh = _make_arena_pad_mesh(radius)
	pad.position = Vector3(centre.x, h + 0.02, centre.y)
	root.add_child(pad)

	var wall: MeshInstance3D = MeshInstance3D.new()
	wall.mesh = _make_arena_wall_mesh(radius)
	wall.position = Vector3(centre.x, h + 1.0, centre.y)
	root.add_child(wall)


func _make_arena_pad_mesh(radius: float) -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = 32
	for i in range(seg):
		var a1: float = float(i) / float(seg) * TAU
		var a2: float = float(i + 1) / float(seg) * TAU
		var p1: Vector2 = Vector2(cos(a1), sin(a1)) * radius
		var p2: Vector2 = Vector2(cos(a2), sin(a2)) * radius
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(p1.x, 0.0, p1.y))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0.0, 0.0, 0.0))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(p2.x, 0.0, p2.y))
	return st.commit()


func _make_arena_wall_mesh(radius: float) -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = 32
	var h: float = 1.2
	var thickness: float = 0.15
	for i in range(seg):
		var a1: float = float(i) / float(seg) * TAU
		var a2: float = float(i + 1) / float(seg) * TAU
		var p1: Vector2 = Vector2(cos(a1), sin(a1)) * radius
		var p2: Vector2 = Vector2(cos(a2), sin(a2)) * radius
		var n1: Vector3 = Vector3(p1.x, 0.0, p1.y).normalized()
		var n2: Vector3 = Vector3(p2.x, 0.0, p2.y).normalized()
		st.set_normal(n1)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(p1.x + n1.x * thickness, 0.0, p1.y + n1.y * thickness))
		st.set_normal(n1)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(Vector3(p1.x + n1.x * thickness, h, p1.y + n1.y * thickness))
		st.set_normal(n2)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(Vector3(p2.x + n2.x * thickness, h, p2.y + n2.y * thickness))
		st.set_normal(n1)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(p1.x + n1.x * thickness, 0.0, p1.y + n1.y * thickness))
		st.set_normal(n2)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(Vector3(p2.x + n2.x * thickness, h, p2.y + n2.y * thickness))
		st.set_normal(n2)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(Vector3(p2.x, 0.0, p2.y))
	return st.commit()


static func _add_cylinder_static(st: SurfaceTool, radius: float, height: float, offset: Vector3, rot: Vector3) -> void:
	var basis: Basis = Rotated(Vector3.RIGHT, rot.x) * Rotated(Vector3.UP, rot.y) * Rotated(Vector3.FRONT, rot.z)
	var h2: float = height * 0.5
	for i in range(12):
		var a1: float = float(i) / 12.0 * TAU
		var a2: float = float(i + 1) / 12.0 * TAU
		var p1: Vector2 = Vector2(cos(a1), sin(a1)) * radius
		var p2: Vector2 = Vector2(cos(a2), sin(a2)) * radius
		var n1: Vector3 = basis * Vector3(p1.x, 0.0, p1.y).normalized()
		var n2: Vector3 = basis * Vector3(p2.x, 0.0, p2.y).normalized()
		st.set_normal(n1)
		st.add_vertex(basis * Vector3(p1.x, h2, p1.y) + offset)
		st.set_normal(n1)
		st.add_vertex(basis * Vector3(p1.x, -h2, p1.y) + offset)
		st.set_normal(n2)
		st.add_vertex(basis * Vector3(p2.x, -h2, p2.y) + offset)
		st.set_normal(n1)
		st.add_vertex(basis * Vector3(p1.x, h2, p1.y) + offset)
		st.set_normal(n2)
		st.add_vertex(basis * Vector3(p2.x, -h2, p2.y) + offset)
		st.set_normal(n2)
		st.add_vertex(basis * Vector3(p2.x, h2, p2.y) + offset)


static func _add_box_static(st: SurfaceTool, size: Vector3, offset: Vector3, rot: Vector3) -> void:
	var s2: Vector3 = size * 0.5
	var verts: Array[Vector3] = [
		Vector3(-s2.x, -s2.y, -s2.z), Vector3(s2.x, -s2.y, -s2.z), Vector3(s2.x, s2.y, -s2.z), Vector3(-s2.x, s2.y, -s2.z),
		Vector3(-s2.x, -s2.y, s2.z), Vector3(s2.x, -s2.y, s2.z), Vector3(s2.x, s2.y, s2.z), Vector3(-s2.x, s2.y, s2.z),
	]
	var norms: Array[Vector3] = [
		Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1),
		Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1),
		Vector3(-1, 0, 0), Vector3(-1, 0, 0), Vector3(-1, 0, 0), Vector3(-1, 0, 0),
		Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0),
		Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0),
		Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0),
	]
	var uvs: Array[Vector2] = [
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0),
		Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0),
		Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0),
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0),
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1),
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1),
	]
	var indices: Array[int] = [
		0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11,
		12, 13, 14, 12, 14, 15, 16, 17, 18, 16, 18, 19, 20, 21, 22, 20, 22, 23,
	]
	var basis: Basis = Basis(rot)
	for i in range(24):
		st.set_normal(norms[i])
		st.set_uv(uvs[i])
		st.add_vertex(basis * verts[i] + offset)
	for i in range(0, indices.size(), 3):
		st.add_index(indices[i])
		st.add_index(indices[i + 1])
		st.add_index(indices[i + 2])