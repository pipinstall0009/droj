class_name LootSystem
extends Node3D
## ============================================================================
## LOOT SYSTEM — Зелья, монеты, предметы
## CLASS: LootSystem (Child of World/Scene)
## ENGINE VERSION: Godot 4.x (Area3D + MeshInstance3D)
## ============================================================================
## Спавнит лут при смерти врагов. Игрок подбирает автоматически при контакте.
## Типы: health_potion (HP+), coins (счёт), gems (очки).

enum LootType { HEALTH_POTION, COIN, GEM }

const SPAWN_RADIUS := 0.8
const PICKUP_RADIUS := 1.5
const MAX_LOOT := 50
const PlayerQuery := preload("res://scripts/common/player_query.gd")

var _loot_items: Array[LootItem] = []
var _player_ref: AdvancedPlayerController


func _ready() -> void:
	# Найти игрока (для физики подбора).
	_player_ref = PlayerQuery.find_player(get_tree())
	
	# Подписка на смерть игрока через шину — без жёсткой ссылки.
	if is_instance_valid(EventBus):
		EventBus.player_died.connect(_on_player_died)
	
	BugTracker.step("LootSystem ready. Max loot: %d." % MAX_LOOT)


func _physics_process(delta: float) -> void:
	# Проверить подбор лута.
	if not is_instance_valid(_player_ref) or not _player_ref.alive:
		return
	
	# Идём по массиву с конца: подбор удаляет элемент, и при обходе
	# с начала индексы бы сдвинулись и мы пропустили бы предметы.
	for i in range(_loot_items.size() - 1, -1, -1):
		var item := _loot_items[i]
		# Страховка: предмет мог быть удалён извне (смерть игрока, сброс уровня).
		if not is_instance_valid(item) or item.collected:
			_loot_items.remove_at(i)
			continue

		var dist := (item.global_position - _player_ref.global_position).length()
		if dist < PICKUP_RADIUS:
			_pickup_item(item)
			_loot_items.remove_at(i)


## Спавнить лут в позиции.
func spawn_loot(position: Vector3, loot_type: LootType, quantity: int = 1) -> void:
	if _loot_items.size() >= MAX_LOOT:
		return
	if _player_ref == null:
		BugTracker.step("LootSystem: player reference not set, spawn without player pickup.")
		return
	
	for i in range(quantity):
		var item := LootItem.new()
		item.setup(loot_type, position + Vector3(randf_range(-SPAWN_RADIUS, SPAWN_RADIUS), 0.3, randf_range(-SPAWN_RADIUS, SPAWN_RADIUS)))
		add_child(item)
		_loot_items.append(item)
		
		BugTracker.step("Loot spawned: %s at (%.1f, %.1f)." % [LootType.keys()[loot_type], item.global_position.x, item.global_position.z])


func _pickup_item(item: LootItem) -> void:
	item.collected = true
	
	match item.loot_type:
		LootType.HEALTH_POTION:
			# Зелье идёт в рюкзак; лечим только если места нет — тогда сразу.
			var leftover: int = InventoryManager.add_item(&"health_potion", 1)
			if leftover > 0 and is_instance_valid(_player_ref) and _player_ref.has_method("heal"):
				_player_ref.heal(30.0)
				BugTracker.step("Health potion used on pickup. HP: %.0f/%.0f." % [_player_ref.get_player_hp(), _player_ref.get_player_max_hp()])
			else:
				BugTracker.step("Health potion stored in inventory.")
		
		LootType.COIN:
			InventoryManager.add_item(&"coin", 10)
			if EventBus != null:
				EventBus.player_coins_changed.emit(10)
			BugTracker.step("Coin picked up. +10 coins.")
		
		LootType.GEM:
			InventoryManager.add_item(&"gem", 1)
			if EventBus != null:
				EventBus.player_coins_changed.emit(50)
			BugTracker.step("Gem picked up. +50 gems.")
	
	item.queue_free()


func _on_player_died() -> void:
	# Очистить весь лут.
	for item in _loot_items:
		if is_instance_valid(item):
			item.queue_free()
	_loot_items.clear()
	BugTracker.step("Player died. All loot cleared.")


## Класс предмета лута.
class LootItem extends Node3D:
	var loot_type: LootType
	var collected := false
	var _mesh: MeshInstance3D
	var _bob_timer := 0.0
	
	func setup(type: LootType, spawn_position: Vector3) -> void:
		loot_type = type
		# Локальная позиция: узел ещё не в дереве, и global_position здесь
		# бросал "!is_inside_tree" — лут оставался в точке (0,0,0).
		position = spawn_position
		
		_create_mesh()
	
	func _create_mesh() -> void:
		_mesh = MeshInstance3D.new()
		
		match loot_type:
			LootType.HEALTH_POTION:
				# Красная сфера.
				var sphere := SphereMesh.new()
				sphere.radius = 0.2
				sphere.height = 0.4
				var mat_potion := StandardMaterial3D.new()
				mat_potion.albedo_color = Color(1.0, 0.2, 0.15)
				mat_potion.emission_enabled = true
				mat_potion.emission = Color(1.0, 0.2, 0.15)
				mat_potion.emission_energy_multiplier = 2.0
				_mesh.mesh = sphere
				_mesh.set_surface_override_material(0, mat_potion)
			
			LootType.COIN:
				# Золотой диск.
				var disc := CylinderMesh.new()
				disc.top_radius = 0.15
				disc.height = 0.05
				disc.radial_segments = 12
				var mat_coin := StandardMaterial3D.new()
				mat_coin.albedo_color = Color(1.0, 0.85, 0.2)
				mat_coin.metallic = 0.9
				mat_coin.roughness = 0.2
				_mesh.mesh = disc
				_mesh.set_surface_override_material(0, mat_coin)
			
			LootType.GEM:
				# Зелёный кристалл.
				var crystal := PrismMesh.new()
				crystal.size = Vector3(0.25, 0.35, 0.25)
				var mat_gem := StandardMaterial3D.new()
				mat_gem.albedo_color = Color(0.2, 1.0, 0.4)
				mat_gem.emission_enabled = true
				mat_gem.emission = Color(0.2, 1.0, 0.4)
				mat_gem.emission_energy_multiplier = 3.0
				_mesh.mesh = crystal
				_mesh.set_surface_override_material(0, mat_gem)
		
		_mesh.position.y = 0.3
		add_child(_mesh)
	
	func _process(delta: float) -> void:
		_bob_timer += delta * 2.0
		if _mesh != null:
			_mesh.position.y = 0.3 + sin(_bob_timer) * 0.1
			_mesh.rotation.y += delta * 1.5
