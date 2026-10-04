class_name Enemy
extends CharacterBody3D
## Кубический робот-гуманоид («ведьмак»): низкополигональная модель,
## полноценный участник физического мира с оглушением (stagger) и смертью.

signal died(enemy: Enemy)
signal health_changed(current: float, max_value: float)

const SPEED := 2.6
const CHASE_RANGE := 22.0
const ATTACK_RANGE := 1.9
const ATTACK_COOLDOWN := 1.8
const DAMAGE := 5.0
const STAGGER_DURATION_MS := 400.0
const KNOCKBACK := 4.5
const MAX_HP := 110.0

var hp := MAX_HP
var alive := true
var attack_ready := 0.0
var staggered_until := 0.0
var wander_target := Vector3.ZERO
var wander_timer := 0.0
var target: Node3D = null
var _last_attack_id: int = -1

var _mesh_root: Node3D
var _eye_l: MeshInstance3D
var _eye_r: MeshInstance3D
var _chest_strip: MeshInstance3D


func _ready() -> void:
	add_to_group("enemies")
	_build_mesh()
	collision_layer = 2
	# Маска без слоя врагов: роботы не толкают друг друга — дешевле физика
	# (нет N×N парных коллизий) и враги не «слипаются» в кучу вокруг игрока.
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.height = 2.0
	cap.radius = 0.45
	shape.shape = cap
	shape.position.y = 1.0
	add_child(shape)
	_wander_pick()

	# Регистрация спавна в шину: TargetManager/UI слушают enemy_spawned реактивно.
	if is_instance_valid(EventBus):
		EventBus.enemy_spawned.emit(self)


func _build_mesh() -> void:
	_mesh_root = Node3D.new()
	add_child(_mesh_root)

	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.28, 0.3, 0.34)
	grey.metallic = 0.55
	grey.roughness = 0.45

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.13, 0.14, 0.16)
	dark.metallic = 0.7
	dark.roughness = 0.35

	var red_glow := StandardMaterial3D.new()
	red_glow.albedo_color = Color(1.0, 0.15, 0.1)
	red_glow.emission_enabled = true
	red_glow.emission = Color(1.0, 0.12, 0.08)
	red_glow.emission_energy_multiplier = 4.0

	# Торс — главный «куб».
	var torso := _box(Vector3(0.72, 0.9, 0.55), grey)
	torso.position.y = 1.05
	_mesh_root.add_child(torso)

	# Голова — куб поменьше.
	var head := _box(Vector3(0.42, 0.4, 0.4), dark)
	head.position.y = 1.72
	_mesh_root.add_child(head)

	# Светящиеся глаза — два маленьких кубика.
	_eye_l = _box(Vector3(0.09, 0.07, 0.06), red_glow)
	_eye_l.position = Vector3(-0.11, 1.76, -0.21)
	_mesh_root.add_child(_eye_l)
	_eye_r = _box(Vector3(0.09, 0.07, 0.06), red_glow)
	_eye_r.position = Vector3(0.11, 1.76, -0.21)
	_mesh_root.add_child(_eye_r)

	# Эмиссивная полоса на корпусе — враг читается в темноте, работает с Glow.
	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color(1.0, 0.2, 0.12)
	strip_mat.emission_enabled = true
	strip_mat.emission = Color(1.0, 0.16, 0.08)
	strip_mat.emission_energy_multiplier = 3.0
	_chest_strip = _box(Vector3(0.44, 0.07, 0.04), strip_mat)
	_chest_strip.position = Vector3(0.0, 1.08, -0.28)
	_mesh_root.add_child(_chest_strip)

	# Руки — цилиндры-«манипуляторы».
	var arm_l := _cylinder(0.09, 0.85, dark)
	arm_l.position = Vector3(-0.52, 1.3, 0.0)
	arm_l.rotation.z = 0.18
	_mesh_root.add_child(arm_l)
	var arm_r := _cylinder(0.09, 0.85, dark)
	arm_r.position = Vector3(0.52, 1.3, 0.0)
	arm_r.rotation.z = -0.18
	_mesh_root.add_child(arm_r)

	# Ноги.
	for s in [-0.2, 0.2]:
		var leg := _cylinder(0.11, 0.7, dark)
		leg.position = Vector3(s, 0.35, 0.0)
		_mesh_root.add_child(leg)


static func _cylinder(radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.material = mat
	m.mesh = mesh
	return m


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	return m


func _physics_process(delta: float) -> void:
	if not alive:
		return
	attack_ready = maxf(0.0, attack_ready - delta)

	# Логика полностью блокируется во время оглушения (stagger).
	if Time.get_ticks_msec() < staggered_until:
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, KNOCKBACK * 6.0 * delta)
		move_and_slide()
		return

	var dir := Vector3.ZERO
	var player: Node3D = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player):
		var to_p: Vector3 = player.global_position - global_position
		var dist := to_p.length()
		if dist < CHASE_RANGE:
			target = player
			dir = to_p.normalized()
			if dist < ATTACK_RANGE and attack_ready <= 0.0:
				_do_attack(player)
	else:
		# Блуждание.
		wander_timer -= delta
		if wander_timer <= 0.0 or global_position.distance_to(wander_target) < 1.5:
			_wander_pick()
		dir = (wander_target - global_position).normalized()

	if dir != Vector3.ZERO:
		velocity.x = dir.x * SPEED
		velocity.z = dir.z * SPEED
		_mesh_root.rotation.y = lerp_angle(_mesh_root.rotation.y, atan2(dir.x, dir.z), delta * 8.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, SPEED * 4.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, SPEED * 4.0 * delta)
	move_and_slide()


func _wander_pick() -> void:
	wander_timer = randf_range(2.0, 5.0)
	wander_target = global_position + Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-7.0, 7.0))


func _do_attack(player: Node) -> void:
	attack_ready = ATTACK_COOLDOWN
	if player.has_method("take_damage"):
		player.take_damage(DAMAGE)


## Урон от меча игрока. combo_multiplier — множитель от ступени комбо.
## attack_id — уникальный ID атаки для защиты от двойного нанесения урона.
func take_damage(
	amount: float,
	from_pos: Vector3,
	combo_multiplier: float = 1.0,
	attack_id: int = -1
) -> void:
	if not alive:
		return

	# Защита от двойного хита одной атакой.
	if attack_id >= 0 and attack_id == _last_attack_id:
		return
	_last_attack_id = attack_id

	hp -= amount * combo_multiplier
	health_changed.emit(hp, MAX_HP)
	EventBus.enemy_damaged.emit(self, hp, MAX_HP)

	# Механика Stagger: жёсткий ступор на stagger_duration_ms.
	staggered_until = Time.get_ticks_msec() + STAGGER_DURATION_MS

	# Физический отклик: импульс от точки удара + визуальное сжатие меша.
	var kb_dir := (global_position - from_pos)
	kb_dir.y = 0.0
	if kb_dir.length_squared() < 0.0001:
		kb_dir = -_mesh_root.global_transform.basis.z
	kb_dir = kb_dir.normalized()
	velocity = kb_dir * KNOCKBACK
	velocity.y = 1.5

	# Утечкозащищённая фабрика осколков: минимум CPU-обломков при ранении
	# (полный взрыв робота выполняется на GPU из world.gd — VoxelExplosion_GPU).
	DebrisFactory.spawn_robot_shards(get_tree(), global_position, 2)

	var tw := create_tween()
	tw.tween_property(_mesh_root, "scale", Vector3(0.82, 0.7, 0.82), 0.08)
	tw.tween_property(_mesh_root, "scale", Vector3.ONE, 0.22)
	tw.tween_callback(func() -> void:
		if alive:
			_mesh_root.scale = Vector3.ONE)

	if hp <= 0.0:
		_die()


func _die() -> void:
	# CPU-обломки при смерти убраны: финальный разлёт корпуса делает аппаратный
	# GPU-взрыв VoxelExplosion_GPU из world.gd (ноль нагрузки на CPU-физику).
	alive = false
	remove_from_group("enemies")
	collision_layer = 0
	health_changed.emit(0.0, MAX_HP)
	EventBus.enemy_died.emit(self)
	BugTracker.step("Robot '%s' destroyed: toppled to ground, removed from combat group." % name)

	# Модель физически заваливается на бок и становится low-poly трупом.
	# Светящиеся элементы гаснут: глаза и полоса скрываются.
	_eye_l.visible = false
	_eye_r.visible = false
	_chest_strip.visible = false
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_rotation:x", PI / 2.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "global_position:y", 0.45, 0.45)
	tw.tween_property(_mesh_root, "scale", Vector3(0.9, 0.85, 0.9), 0.45)
	died.emit(self)