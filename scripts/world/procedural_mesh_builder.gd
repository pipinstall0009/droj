extends RefCounted
class_name ProceduralMeshBuilder

## ============================================================================
# ProceduralMeshBuilder — Геометрия через SurfaceTool / ArrayMesh (Zero Primitives)
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Строит рельеф, воду, коробки,
## цилиндры и другие фигуры без использования BoxMesh/SphereMesh и т.п.
## Зависимости: FieldWorldData.
## ============================================================================

## Построить меш рельефа из высотной сетки FieldWorldData.
static func build_terrain_mesh(wd: FieldWorldData, mat: Material) -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sub: int = wd.subdivisions
	var stride: int = sub + 1
	var step: float = wd.size / float(sub)

	for gz in range(sub + 1):
		var wz: float = -wd.half_size + float(gz) * step
		for gx in range(sub + 1):
			var wx: float = -wd.half_size + float(gx) * step
			var idx: int = gz * stride + gx
			var h: float = wd.height_grid[idx]
			var n: Vector3 = wd.get_normal_at(wx, wz)
			var p_mask: float = wd.path_mask_grid[idx]
			var m_mask: float = wd.moisture_grid[idx]
			st.set_color(Color(p_mask, m_mask, 0.0, 1.0))
			st.set_normal(n)
			st.set_uv(Vector2(float(gx) / float(sub), float(gz) / float(sub)))
			st.add_vertex(Vector3(wx, h, wz))

	for gz in range(sub):
		for gx in range(sub):
			var i0: int = gz * stride + gx
			var i1: int = i0 + 1
			var i2: int = (gz + 1) * stride + gx
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	st.generate_tangents()
	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.name = "FieldTerrainMesh"
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mesh_inst


## Построить коллизию рельефа (HeightMapShape3D).
static func build_terrain_collision(wd: FieldWorldData) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "FieldTerrainCollision"
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = wd.subdivisions + 1
	shape.map_depth = wd.subdivisions + 1
	shape.map_data = wd.height_grid

	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = shape
	var scale_xz: float = wd.size / float(wd.subdivisions)
	col.scale = Vector3(scale_xz, 1.0, scale_xz)
	body.add_child(col)
	return body


## Процедурная сетка поверхности воды (без PlaneMesh).
static func build_water_mesh(wd: FieldWorldData, mat: Material) -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size_x: float = wd.pond_radius.x * 2.35
	var size_z: float = wd.pond_radius.y * 2.35
	var seg_x: int = 38
	var seg_z: int = 38

	for iz in range(seg_z + 1):
		var v: float = float(iz) / float(seg_z)
		var pz: float = (v - 0.5) * size_z
		for ix in range(seg_x + 1):
			var u: float = float(ix) / float(seg_x)
			var px: float = (u - 0.5) * size_x
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(px, 0.0, pz))

	var stride: int = seg_x + 1
	for iz in range(seg_z):
		for ix in range(seg_x):
			var i0: int = iz * stride + ix
			var i1: int = i0 + 1
			var i2: int = (iz + 1) * stride + ix
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	st.generate_tangents()
	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.name = "FieldWaterMesh"
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_inst


## Добавить бокс к StaticBody3D через SurfaceTool (замена BoxMesh).
static func _add_box(body: StaticBody3D, size: Vector3, offset: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
		0, 1, 2, 0, 2, 3,      # back
		4, 5, 6, 4, 6, 7,      # front
		8, 9, 10, 8, 10, 11,   # left
		12, 13, 14, 12, 14, 15,# right
		16, 17, 18, 16, 18, 19,# bottom
		20, 21, 22, 20, 22, 23,# top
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

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)


## Добавить цилиндр к StaticBody3D через SurfaceTool (замена CylinderMesh).
static func _add_cylinder(body: StaticBody3D, radius: float, height: float, offset: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, segments: int = 12) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var basis: Basis = Rotated(Vector3.RIGHT, rot.x) * Rotated(Vector3.UP, rot.y) * Rotated(Vector3.FRONT, rot.z)
	var h2: float = height * 0.5

	# Крышки
	for cap in [true, false]:
		var cy: float = h2 if cap else -h2
		for i in range(segments):
			var a1: float = float(i) / float(segments) * TAU
			var a2: float = float(i + 1) / float(segments) * TAU
			var p1: Vector2 = Vector2(cos(a1), sin(a1)) * radius
			var p2: Vector2 = Vector2(cos(a2), sin(a2)) * radius
			st.set_normal(Vector3(0.0, 1.0 if cap else -1.0, 0.0))
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(basis * Vector3(p1.x, cy, p1.y) + offset)
			st.set_normal(Vector3(0.0, 1.0 if cap else -1.0, 0.0))
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(basis * Vector3(0.0, cy, 0.0) + offset)
			st.set_normal(Vector3(0.0, 1.0 if cap else -1.0, 0.0))
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(basis * Vector3(p2.x, cy, p2.y) + offset)

	# Боковая поверхность
	for i in range(segments):
		var a1: float = float(i) / float(segments) * TAU
		var a2: float = float(i + 1) / float(segments) * TAU
		var p1: Vector2 = Vector2(cos(a1), sin(a1)) * radius
		var p2: Vector2 = Vector2(cos(a2), sin(a2)) * radius
		var n1: Vector3 = basis * Vector3(p1.x, 0.0, p1.y).normalized()
		var n2: Vector3 = basis * Vector3(p2.x, 0.0, p2.y).normalized()
		st.set_normal(n1)
		st.set_uv(Vector2(float(i) / float(segments), 0.0))
		st.add_vertex(basis * Vector3(p1.x, h2, p1.y) + offset)
		st.set_normal(n1)
		st.set_uv(Vector2(float(i) / float(segments), 1.0))
		st.add_vertex(basis * Vector3(p1.x, -h2, p1.y) + offset)
		st.set_normal(n2)
		st.set_uv(Vector2(float(i + 1) / float(segments), 1.0))
		st.add_vertex(basis * Vector3(p2.x, -h2, p2.y) + offset)
		st.set_normal(n1)
		st.set_uv(Vector2(float(i) / float(segments), 0.0))
		st.add_vertex(basis * Vector3(p1.x, h2, p1.y) + offset)
		st.set_normal(n2)
		st.set_uv(Vector2(float(i + 1) / float(segments), 1.0))
		st.add_vertex(basis * Vector3(p2.x, -h2, p2.y) + offset)
		st.set_normal(n2)
		st.set_uv(Vector2(float(i + 1) / float(segments), 0.0))
		st.add_vertex(basis * Vector3(p2.x, h2, p2.y) + offset)

	st.generate_tangents()
	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)