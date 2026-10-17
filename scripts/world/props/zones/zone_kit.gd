extends RefCounted
## ============================================================================
## ZONE KIT — общие примитивы генераторов зон (2b-lite-friendly).
##
## Правила, чтобы склейка по материалу работала: одна краска на смысловую часть,
## не больше 2–3 материалов на объект, все части — отдельные MeshInstance3D
## с material_override (их сольёт MeshMerger).
## ============================================================================


static func box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3,
		material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, part_name: String, radius_top: float,
		radius_bottom: float, height: float, sides: int, pos: Vector3,
		material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_top
	mesh.bottom_radius = radius_bottom
	mesh.height = height
	mesh.radial_segments = sides
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func blob(parent: Node3D, part_name: String, radius: float, height: float,
		sides: int, rings: int, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = rings
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


## Наклон части вокруг оси X/Z — для обломков, наклонённых стволов, веток.
static func tilt(mi: MeshInstance3D, degrees_x: float, degrees_z: float) -> void:
	mi.rotation_degrees = Vector3(degrees_x, 0.0, degrees_z)


## Один коллайдер-коробка на объект: план запрещает отдельный StaticBody
## на каждый камень, поэтому коллизия ставится только крупным объектам.
static func box_body(parent: Node3D, size: Vector3, pos: Vector3,
		body_name: String = "Body") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	var col := CollisionShape3D.new()
	# Имя обязательно: без него Godot нумерует узел глобальным счётчиком
	# (@CollisionShape3D@N) и дерево пропа перестаёт быть воспроизводимым.
	col.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)
	parent.add_child(body)
	return body


## Капсульная коллизия для стволов деревьев-ориентиров.
static func capsule_body(parent: Node3D, radius: float, height: float,
		pos: Vector3, body_name: String = "Body") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	var col := CollisionShape3D.new()
	col.name = "Shape"
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	col.position = pos
	body.add_child(col)
	parent.add_child(body)
	return body
