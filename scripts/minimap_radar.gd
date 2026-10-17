class_name MinimapRadar
extends Control
## ============================================================================
## MINIMAP RADAR — 2D-радар для 3D-сцены
## CLASS: MinimapRadar (Attached to UI CanvasLayer)
## ENGINE VERSION: Godot 4.x (CanvasItem.draw_* — GPU-рендеринг)
## ============================================================================
## Отображает мини-карту в правом верхнем углу.
## Игрок — белый треугольник, враги — красные точки.
## Обновляется через CanvasItem.draw_* (GPU, без ImageTexture пересоздания).

const RADAR_SIZE := Vector2(180, 180)
const RADAR_MARGIN := Vector2(16, 16)
const MAX_RADIUS := 30.0  # метры на радаре

var _radar_rect: TextureRect
var _player_ref: AdvancedPlayerController
var _enemies: Array[Node3D] = []
var _cache_timer := 0.0
const CACHE_UPDATE_INTERVAL := 0.1  # обновляем кэш врагов 10 Гц


func _ready() -> void:
	_setup_radar()
	BugTracker.step("MinimapRadar ready (CanvasItem.draw_*). Size: %dx%d, Radius: %.0fm." % [RADAR_SIZE.x, RADAR_SIZE.y, MAX_RADIUS])


func _setup_radar() -> void:
	# Сам Control — это зона радара: рисование идёт на нём (self.draw), поэтому
	# у Control обязаны быть размер и позиция. Без них get_rect() = (0,0,0,0):
	# точки врагов не проходили проверку радиуса, а треугольник игрока
	# рисовался в углу (0,0) экрана вместо радара.
	position = Vector2(
		get_viewport_rect().size.x - RADAR_SIZE.x - RADAR_MARGIN.x,
		RADAR_MARGIN.y
	)
	size = RADAR_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Фон радара — тёмный прямоугольник, заполняет Control целиком.
	_radar_rect = TextureRect.new()
	_radar_rect.size = RADAR_SIZE
	_radar_rect.position = Vector2.ZERO
	_radar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_radar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_rect.texture = _create_bg_texture()
	add_child(_radar_rect)
	
	# Включаем отрисовку на этом Control.
	self.draw.connect(_on_radar_draw)


## Создаём статическую текстуру фона один раз (тёмный круг с сеткой).
func _create_bg_texture() -> ImageTexture:
	var img := Image.create(
		int(RADAR_SIZE.x),
		int(RADAR_SIZE.y),
		false,
		Image.FORMAT_RGBA8
	)
	img.fill(Color(0.02, 0.02, 0.04, 0.85))
	
	# Сетка (рисуется один раз при создании текстуры).
	var w := img.get_width()
	var h := img.get_height()
	for i in range(0, w, 20):
		var col := Color(0.08, 0.08, 0.12, 0.5)
		for y in range(0, h, 20):
			if i < w:
				img.set_pixel(i, y, col)
			if y < h:
				img.set_pixel(y, i, col)
	
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	# Ищем игрока один раз.
	if _player_ref == null:
		for node in get_tree().get_nodes_in_group("player"):
			if node is AdvancedPlayerController:
				_player_ref = node
				break
	# Кэш врагов обновляем 10 Гц вместо 60 — этого достаточно
	# для миникарты (180px круг, враг виден как точка 4px).
	_update_enemy_cache(delta)


func _update_enemy_cache(delta: float) -> void:
	_cache_timer += delta
	if _cache_timer < CACHE_UPDATE_INTERVAL:
		return
	_cache_timer = 0.0
	
	_enemies.clear()
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	for node in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(node):
			_enemies.append(node)
	# Радар перерисовывается при каждом обновлении кэша (10 Гц) — иначе
	# позиции врагов и разворот игрока замирают до первого draw.
	queue_redraw()


## Чистый маппинг: смещение врага относительно игрока (мир, метры) → точка
## на радаре в локальных координатах Control. Вынесен для unit-теста
## (tests/test_minimap.gd): центр радара = RADAR_SIZE / 2, масштаб =
## RADAR_SIZE.x / (MAX_RADIUS * 2) пикселей на метр.
static func world_offset_to_radar_px(offset: Vector3) -> Vector2:
	var scale: float = RADAR_SIZE.x / (MAX_RADIUS * 2.0)
	return Vector2(offset.x, offset.z) * scale + RADAR_SIZE / 2.0


## Отрисовка радарного канваса через GPU (CanvasItem.draw_*).
func _on_radar_draw() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	var rect := get_rect()
	var center := rect.size / 2.0
	
	# Враги (красные точки).
	for enemy in _enemies:
		var offset := enemy.global_position - _player_ref.global_position
		if offset.length() > MAX_RADIUS:
			continue
		var screen_pos := world_offset_to_radar_px(offset)
		if screen_pos.distance_to(center) < rect.size.x * 0.48:
			draw_circle(screen_pos, 4.0, Color(1.0, 0.2, 0.15))
	
	# Игрок (белый треугольник).
	if _player_ref != null and _player_ref.alive:
		var dir := _player_ref.get_facing_direction()
		var angle := atan2(dir.x, dir.z)
		_draw_player_triangle(center, 6.0, angle, Color.WHITE)


func _draw_player_triangle(center: Vector2, size: float, angle: float, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(cos(angle), sin(angle)) * size,
		center + Vector2(cos(angle + 2.5), sin(angle + 2.5)) * size,
		center + Vector2(cos(angle - 2.5), sin(angle - 2.5)) * size
	])
	draw_colored_polygon(points, color)
