extends RefCounted
## ============================================================================
## HERO MODEL — процедурная low-poly модель главного героя в духе референса:
## странник в кожаном плаще, меховая накидка, капюшон, пояс с сумками,
## высокие сапоги, меч в правой руке. Ступни на y = 0, лицо смотрит в -Z.
##
## Отдельный модуль, чтобы модель можно было собрать и на витрине
## (scenes/dev/hero_preview.tscn), и у игрока — без камеры и FSM контроллера.
## Части — именованные MeshInstance3D: будущая анимация ищет их по именам,
## поэтому сливать их в один меш нельзя.
## ============================================================================

const STEEL := Color(0.7, 0.74, 0.8)


## Собрать модель в parent. Возвращает пивот меча (для боевых твинов).
static func build(parent: Node3D) -> Node3D:
	var coat := _mat(Color(0.24, 0.18, 0.12), 0.88)
	var coat_dark := _mat(Color(0.16, 0.12, 0.09), 0.92)
	var fur := _mat(Color(0.44, 0.4, 0.34), 1.0)
	var leather := _mat(Color(0.13, 0.1, 0.08), 0.75)
	var skin := _mat(Color(0.72, 0.57, 0.47), 0.95)
	var steel := _mat(STEEL, 0.3, 0.8)
	var eyes := _mat(Color(0.95, 0.8, 0.4), 0.4, 0.0, Color(1.0, 0.75, 0.25), 2.0)

	# --- Торс, ремень, сумки.
	_part(parent, "Torso", Vector3(0.36, 0.48, 0.24), Vector3(0.0, 1.2, 0.0), coat)
	_part(parent, "ChestStrap", Vector3(0.08, 0.56, 0.26), Vector3(0.1, 1.22, 0.0), leather)
	_part(parent, "Belt", Vector3(0.39, 0.08, 0.27), Vector3(0.0, 0.96, 0.0), leather)
	_part(parent, "Buckle", Vector3(0.08, 0.06, 0.03), Vector3(0.0, 0.96, -0.14), steel)
	_part(parent, "PouchL", Vector3(0.11, 0.13, 0.09), Vector3(-0.17, 0.87, -0.04), leather)
	_part(parent, "PouchR", Vector3(0.1, 0.12, 0.09), Vector3(0.18, 0.87, 0.02), leather)
	_part(parent, "Dagger", Vector3(0.04, 0.24, 0.04), Vector3(-0.21, 0.82, 0.02), leather)

	# --- Юбка плаща: четыре клина, расходящихся книзу.
	for i in 4:
		var angle: float = TAU * float(i) / 4.0 + PI * 0.25
		var panel := _part(parent, "CoatPanel%d" % i, Vector3(0.22, 0.5, 0.04),
			Vector3(cos(angle) * 0.14, 0.73, sin(angle) * 0.11), coat_dark)
		panel.rotation_degrees = Vector3(0.0, angle * 57.3, sin(angle) * 6.0)

	# --- Плащ за спиной.
	var cape := _part(parent, "Cape", Vector3(0.42, 0.98, 0.03), Vector3(0.0, 1.0, 0.16), coat_dark)
	cape.rotation_degrees.x = -6.0
	var cape_l := _part(parent, "CapeL", Vector3(0.16, 0.86, 0.03), Vector3(-0.24, 0.98, 0.13), coat_dark)
	cape_l.rotation_degrees = Vector3(-4.0, 14.0, 4.0)
	var cape_r := _part(parent, "CapeR", Vector3(0.16, 0.86, 0.03), Vector3(0.24, 0.98, 0.13), coat_dark)
	cape_r.rotation_degrees = Vector3(-4.0, -14.0, -4.0)

	# --- Меховая накидка на плечах: сегменты вокруг шеи.
	for i in 4:
		var a: float = TAU * float(i) / 4.0
		var seg := _part(parent, "FurMantle%d" % i, Vector3(0.2, 0.09, 0.12),
			Vector3(cos(a) * 0.14, 1.46, sin(a) * 0.1), fur)
		seg.rotation_degrees = Vector3(0.0, a * 57.3, 0.0)

	# --- Голова и капюшон.
	_part(parent, "Head", Vector3(0.19, 0.23, 0.19), Vector3(0.0, 1.62, -0.02), skin)
	_part(parent, "EyeL", Vector3(0.035, 0.02, 0.02), Vector3(-0.045, 1.65, -0.11), eyes)
	_part(parent, "EyeR", Vector3(0.035, 0.02, 0.02), Vector3(0.045, 1.65, -0.11), eyes)
	var hood_back := _part(parent, "HoodBack", Vector3(0.27, 0.32, 0.14), Vector3(0.0, 1.63, 0.11), coat_dark)
	hood_back.rotation_degrees.x = 8.0
	var hood_top := _part(parent, "HoodTop", Vector3(0.26, 0.14, 0.26), Vector3(0.0, 1.75, 0.0), coat)
	hood_top.rotation_degrees.x = 6.0
	_part(parent, "HoodBrim", Vector3(0.22, 0.05, 0.1), Vector3(0.0, 1.73, -0.12), coat_dark)
	_part(parent, "HoodL", Vector3(0.08, 0.28, 0.22), Vector3(-0.12, 1.59, 0.02), coat)
	_part(parent, "HoodR", Vector3(0.08, 0.28, 0.22), Vector3(0.12, 1.59, 0.02), coat)

	# --- Руки в A-позе.
	for side in [-1.0, 1.0]:
		var s: String = "L" if side < 0.0 else "R"
		# Рука собрана по диагонали перекрывающимися блоками: повороты
		# разносили части и силуэт рассыпался.
		_part(parent, "Shoulder" + s, Vector3(0.16, 0.17, 0.2),
			Vector3(0.21 * side, 1.39, 0.0), coat)
		_part(parent, "UpperArm" + s, Vector3(0.13, 0.26, 0.14),
			Vector3(0.25 * side, 1.22, 0.0), coat)
		_part(parent, "Forearm" + s, Vector3(0.11, 0.24, 0.12),
			Vector3(0.28 * side, 1.02, -0.01), coat_dark)
		_part(parent, "FurCuff" + s, Vector3(0.13, 0.06, 0.14),
			Vector3(0.29 * side, 0.89, -0.01), fur)
		_part(parent, "Grip" + s, Vector3(0.1, 0.13, 0.12),
			Vector3(0.3 * side, 0.79, -0.01), leather)

	# --- Ноги и сапоги.
	for side in [-1.0, 1.0]:
		var s: String = "L" if side < 0.0 else "R"
		_part(parent, "Thigh" + s, Vector3(0.16, 0.38, 0.18), Vector3(0.11 * side, 0.72, 0.0), coat_dark)
		_part(parent, "Shin" + s, Vector3(0.14, 0.34, 0.16), Vector3(0.11 * side, 0.36, 0.0), leather)
		_part(parent, "BootCuff" + s, Vector3(0.16, 0.09, 0.18), Vector3(0.11 * side, 0.25, 0.0), fur)
		_part(parent, "Boot" + s, Vector3(0.15, 0.17, 0.23), Vector3(0.11 * side, 0.085, -0.02), leather)

	# --- Меч: пивот в правой кисти.
	var sword := Node3D.new()
	sword.name = "Sword"
	sword.position = Vector3(0.42, 0.78, -0.05)
	sword.rotation.z = 0.2
	parent.add_child(sword)
	_part(sword, "Blade", Vector3(0.05, 0.92, 0.02), Vector3(0.0, 0.5, 0.0), steel)
	_part(sword, "Guard", Vector3(0.24, 0.05, 0.06), Vector3(0.0, 0.0, 0.0), steel)
	_part(sword, "Hilt", Vector3(0.06, 0.17, 0.06), Vector3(0.0, -0.1, 0.0), leather)
	_part(sword, "Pommel", Vector3(0.08, 0.08, 0.08), Vector3(0.0, -0.2, 0.0), steel)
	# ???? ?????? ?????: 45 ??????? ? ??????? ????? ???? ?????? draw call,
	# ? ????? ?????? ???????? ?? ????????? ? ?????????? ??????.
	for node in parent.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sword


static func _part(parent: Node3D, part_name: String, size: Vector3, at: Vector3,
		material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = material
	mi.position = at
	parent.add_child(mi)
	return mi


static func _mat(color: Color, roughness: float, metallic: float = 0.0,
		emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat
