extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## КАМЕНЬ — валун в снегу (use_large: true — крупный валун).
## Основа — SphereMesh на 7–9 гранях с джиттером вершин (0.06–0.1 м):
## идеальная сфера ломается в «рубленый» камень с плоскими нормалями.
## Сверху — снежная шапка, у основания — сугробы.
## ============================================================================

## Крупный валун: больше по габаритам и выше над снегом.
var use_large: bool = false


func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.3 if use_large else -0.2
	add_child(body)

	var radius: float = rng.randf_range(1.1, 1.5) if use_large else rng.randf_range(0.55, 0.85)
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * rng.randf_range(1.3, 1.7)
	mesh.radial_segments = rng.randi_range(7, 9)
	mesh.rings = rng.randi_range(4, 6)
	rock.mesh = mesh
	rock.material_override = make_material(pick_color(Palette.STONE))
	# Приплюснутость и наклон: валун не читается как шар.
	rock.scale = Vector3(
		rng.randf_range(0.9, 1.2),
		rng.randf_range(0.7, 0.95),
		rng.randf_range(0.9, 1.2)
	)
	rock.rotation = Vector3(
		rng.randf_range(-0.15, 0.15),
		rng.randf() * TAU,
		rng.randf_range(-0.15, 0.15)
	)
	rock.position.y = mesh.height * 0.5
	body.add_child(rock)
	jitter_primitive(rock, 0.1 if use_large else 0.06)

	var top_y: float = mesh.height * 0.5 + mesh.height * 0.5 * rock.scale.y
	add_snow_cap(body, radius * rock.scale.x * 0.85, radius * rock.scale.z * 0.85, top_y)
	add_snow_drifts(self, radius * 1.2)
