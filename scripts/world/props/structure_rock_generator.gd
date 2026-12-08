extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## КАМЕНЬ — приплюснутая сфера на 6–8 гранях с джиттером вершин.
## use_large = true — валун (для композиции у дороги).
## ============================================================================

var use_large: bool = false

func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.3          # утоплен в снег
	add_child(body)

	var radius: float = rng.randf_range(0.8, 1.1) if use_large else rng.randf_range(0.45, 0.65)
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 1.5
	mesh.radial_segments = rng.randi_range(6, 8)
	mesh.rings = rng.randi_range(4, 5)
	rock.mesh = mesh
	rock.material_override = make_material(pick_color(Palette.STONE))
	rock.position.y = radius * 0.45
	body.add_child(rock)
	jitter_primitive(rock, 0.08)

	add_snow_cap(body, radius * 0.8, radius * 0.8, rock.position.y + radius * 0.62)
	add_snow_drifts(self, radius * 1.4)
