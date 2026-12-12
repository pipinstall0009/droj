class_name MinimapRadar
extends Control
## ============================================================================
## MINIMAP + RADAR — 2D-карта зон и радар обнаружения для 3D-сцены
## CLASS: MinimapRadar (Attached to UI CanvasLayer)
## ENGINE VERSION: Godot 4.x (CanvasItem.draw_* — GPU-рендеринг)
## ============================================================================
## Отображает карту в правом верхнем углу: игрок — белый треугольник,
## враги — красные точки. Обновляется через CanvasItem.draw_* (GPU).
##
## РАДАР И КАРТА РАЗДЕЛЕНЫ (решение по ревью части 1):
##   • радар обнаружения — враги в радиусе MAX_RADIUS = 30 м: это геймплейная
##     механика ближней зоны, расширять её до 90 м нельзя — станет «картой»;
##   • карта зон — окно MAP_RADIUS = 95 м: в мире 180×180 игрок должен видеть,
##     в какой зоне он находится. Основа — статическая текстура раскладки зон,
##     построенная один раз из BiomeMap.geometric_zone.
## ============================================================================

const RADAR_SIZE := Vector2(180, 180)
const RADAR_MARGIN := Vector2(16, 16)
const MAX_RADIUS := 30.0  # метры на радаре (обнаружение врагов)
## Метры на карте зон: 95 м в каждую сторону — почти вся карта ±90.
const MAP_RADIUS := 95.0
## Статическая текстура карты: 240 px при 1 px/м — покрывает ±120 м.
const MAP_TEXTURE_SIZE := 240
const MAP_HALF := 120.0

const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")
const PlayerQuery := preload("res://scripts/common/player_query.gd")

var _radar_rect: TextureRect
var _map_texture: ImageTexture
var _zone_label: Label
var _player_ref: AdvancedPlayerController
var _enemies: Array[Node3D] = []
var _cache_timer := 0.0
const CACHE_UPDATE_INTERVAL := 0.1  # обновляем кэш врагов 10 Гц


func _ready() -> void:
	_setup_radar()
	# Генерация карты зон тяжёлая (57 600 сэмплов шума): выносим в call_deferred,
	# чтобы не блокировать первый кадр. Иначе HUD замирает до завершения.
	_create_map_texture.call_deferred()
	BugTracker.step("MinimapRadar ready (CanvasItem.draw_*). Size: %dx%d, радар %.0f м, карта %.0f м." % [
		RADAR_SIZE.x, RADAR_SIZE.y, MAX_RADIUS, MAP_RADIUS])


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

	# Карта зон: строится ОДИН раз из BiomeMap (геометрия зон не зависит от
	# сида — шум искажает только границы, для обзора это несущественно).
	# _map_texture создаётся асинхронно через call_deferred() в _ready(),
	# чтобы не блокировать первый кадр (57 600 сэмплов шума).

	# Подпись текущей зоны под картой.
	_zone_label = Label.new()
	_zone_label.name = "ZoneName"
	_zone_label.position = Vector2(4.0, RADAR_SIZE.y - 20.0)
	_zone_label.add_theme_font_size_override("font_size", 12)
	_zone_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_zone_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_zone_label.add_theme_constant_override("outline_size", 3)
	add_child(_zone_label)

	# Включаем отрисовку на этом Control.
	self.draw.connect(_on_radar_draw)


## Асинхронная генерация карты зон: вынесена из _setup_radar, чтобы не
## блокировать первый кадр (57 600 сэмплов FastNoiseLite ≈ 40–60 мс).
func _create_map_texture() -> void:
	_map_texture = _build_map_texture()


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


## Статическая текстура раскладки зон: 1 px = 1 м, центр мира — центр текстуры.
## geometric_zone — без шума (он только искажает границы): 57 600 сэмплов,
## ~40–60 мс один раз при создании HUD.
func _build_map_texture() -> ImageTexture:
	var img := Image.create(MAP_TEXTURE_SIZE, MAP_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for py in MAP_TEXTURE_SIZE:
		for px in MAP_TEXTURE_SIZE:
			var wx: float = float(px) - MAP_HALF
			var wz: float = float(py) - MAP_HALF
			var zone: int = BiomeMap.geometric_zone(wx, wz)
			var color: Color = BiomeMap.ZONE_COLORS[zone]
			# Притемняем: карта — фон, поверх него точки радара и игрок.
			img.set_pixel(px, py, Color(color.r * 0.55, color.g * 0.55, color.b * 0.55, 1.0))
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	# Ищем игрока один раз.
	if _player_ref == null:
		_player_ref = PlayerQuery.find_player(get_tree())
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
	_update_zone_label()
	# Карта перерисовывается при каждом обновлении кэша (10 Гц) — иначе
	# позиции врагов и разворот игрока замирают до первого draw.
	queue_redraw()


## Подпись зоны под картой (10 Гц, геометрическая зона — без шума).
func _update_zone_label() -> void:
	if _zone_label == null or _player_ref == null:
		return
	var pos: Vector3 = _player_ref.global_position
	var zone: int = BiomeMap.geometric_zone(pos.x, pos.z)
	_zone_label.text = BiomeMap.ZONE_NAMES[zone]
	_zone_label.modulate = BiomeMap.ZONE_COLORS[zone].lightened(0.35)


## Чистый маппинг: смещение врага относительно игрока (мир, метры) → точка
## на радаре в локальных координатах Control. Вынесен для unit-теста
## (tests/test_minimap.gd): центр радара = RADAR_SIZE / 2, масштаб =
## RADAR_SIZE.x / (MAX_RADIUS * 2) пикселей на метр.
static func world_offset_to_radar_px(offset: Vector3) -> Vector2:
	var scale: float = RADAR_SIZE.x / (MAX_RADIUS * 2.0)
	return Vector2(offset.x, offset.z) * scale + RADAR_SIZE / 2.0


## Отрисовка канваса: карта зон → кольцо радара → враги → игрок.
func _on_radar_draw() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		BugTracker.step("MinimapRadar: player reference not available, skipping draw.")
		return
	var rect := get_rect()
	var center := rect.size / 2.0

	_draw_zone_map(rect)

	# Кольцо радара: граница обнаружения 30 м на фоне 95-метровой карты.
	var px_per_m: float = rect.size.x / (MAP_RADIUS * 2.0)
	draw_arc(center, MAX_RADIUS * px_per_m, 0.0, TAU, 48, Color(0.55, 0.7, 0.85, 0.35), 1.0)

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


## Окно карты зон вокруг игрока: вырезаем кусок из статической текстуры.
## За краем текстуры (игрок ушёл дальше ±120 м) — тёмный фон, без ошибок.
func _draw_zone_map(rect: Rect2) -> void:
	draw_rect(Rect2(Vector2.ZERO, rect.size), Color(0.05, 0.06, 0.09, 0.9))
	if _map_texture == null:
		return
	var player_pos: Vector3 = _player_ref.global_position
	var half_px: float = MAP_RADIUS                     # 1 px = 1 м
	var src := Rect2(
		player_pos.x + MAP_HALF - half_px,
		player_pos.z + MAP_HALF - half_px,
		half_px * 2.0,
		half_px * 2.0
	)
	var texture_rect := Rect2(0.0, 0.0, MAP_TEXTURE_SIZE, MAP_TEXTURE_SIZE)
	var clipped: Rect2 = src.intersection(texture_rect)
	if clipped.size.x <= 0.0 or clipped.size.y <= 0.0:
		return
	var scale: float = rect.size.x / src.size.x
	var dest_pos := Vector2(
		(clipped.position.x - src.position.x) * scale,
		(clipped.position.y - src.position.y) * scale
	)
	draw_texture_rect_region(_map_texture, Rect2(dest_pos, clipped.size * scale), clipped)


func _draw_player_triangle(center: Vector2, size: float, angle: float, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(cos(angle), sin(angle)) * size,
		center + Vector2(cos(angle + 2.5), sin(angle + 2.5)) * size,
		center + Vector2(cos(angle - 2.5), sin(angle - 2.5)) * size
	])
	draw_colored_polygon(points, color)
