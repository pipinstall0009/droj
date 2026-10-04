class_name MinimapRadar
extends Control
## ============================================================================
## MINIMAP RADAR — 2D-радар для 3D-сцены
## CLASS: MinimapRadar (Attached to UI CanvasLayer)
## ENGINE VERSION: Godot 4.x (TextureRect + CanvasItem)
## ============================================================================
## Отображает мини-карту в правом верхнем углу.
## Игрок — белый треугольник, враги — красные точки.
## Обновляется каждый кадр через CanvasItem.draw().

const RADAR_SIZE := Vector2(180, 180)
const RADAR_MARGIN := Vector2(16, 16)
const MAX_RADIUS := 30.0  # метры на радаре

var _radar_rect: TextureRect
var _radar_canvas: Control
var _player_ref: AdvancedPlayerController
var _enemies: Array[Node3D] = []
var _radar_texture: ImageTexture


func _ready() -> void:
	_setup_radar()
	BugTracker.step("MinimapRadar ready. Size: %dx%d, Radius: %.0fm." % [RADAR_SIZE.x, RADAR_SIZE.y, MAX_RADIUS])


func _setup_radar() -> void:
	# Фон радара.
	_radar_rect = TextureRect.new()
	_radar_rect.size = RADAR_SIZE
	_radar_rect.position = Vector2(
		get_viewport_rect().size.x - RADAR_SIZE.x - RADAR_MARGIN.x,
		RADAR_MARGIN.y
	)
	_radar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_radar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Контейнер поверх текстуры радара (CanvasItem абстрактный — берём Control).
	_radar_canvas = Control.new()
	_radar_canvas.name = "RadarCanvas"
	_radar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_rect.add_child(_radar_canvas)
	add_child(_radar_rect)
	
	# Создать текстуру.
	var img := Image.create(
		int(RADAR_SIZE.x),
		int(RADAR_SIZE.y),
		false,
		Image.FORMAT_RGBA8
	)
	img.fill(Color(0.02, 0.02, 0.04, 0.85))
	_radar_texture = ImageTexture.create_from_image(img)
	_radar_rect.texture = _radar_texture


func _process(delta: float) -> void:
	_update_radar()


func _update_radar() -> void:
	if not is_instance_valid(_radar_rect):
		return
	
	# Обновить текстуру.
	var img := _radar_texture.get_image()
	var w := img.get_width()
	var h := img.get_height()
	var center := Vector2(w / 2.0, h / 2.0)
	
	# Очистить.
	img.fill(Color(0.02, 0.02, 0.04, 0.85))
	
	# Сетка.
	for i in range(0, w, 20):
		var col := Color(0.08, 0.08, 0.12, 0.5)
		for y in range(h):
			img.set_pixel(i, y, col)
			img.set_pixel(y, i, col)
	
	# Круглая граница.
	var scale := float(w) / (MAX_RADIUS * 2.0)
	
	# Получить игрока.
	if _player_ref == null:
		for node in get_tree().get_nodes_in_group("player"):
			if node is AdvancedPlayerController:
				_player_ref = node
				break
	
	if _player_ref != null:
		# Враги (красные точки).
		_enemies = []
		for node in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(node):
				_enemies.append(node)
		
		for enemy in _enemies:
			var dir := enemy.global_position - _player_ref.global_position
			if dir.length() > MAX_RADIUS:
				continue
			var screen_pos := center + Vector2(dir.x, dir.z) * scale
			if screen_pos.distance_to(center) < w * 0.48:
				_draw_dot(img, int(screen_pos.x), int(screen_pos.y), 4, Color(1.0, 0.2, 0.15))
	
	# Игрок (белый треугольник).
	if _player_ref != null and _player_ref.alive:
		_draw_triangle(img, int(center.x), int(center.y), 6, Color.WHITE)
	
	# Обновить текстуру.
	_radar_texture = ImageTexture.create_from_image(img)
	_radar_rect.texture = _radar_texture


func _draw_dot(img: Image, x: int, y: int, radius: int, color: Color) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy <= radius * radius:
				var px := x + dx
				var py := y + dy
				if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
					img.set_pixel(px, py, color)


func _draw_triangle(img: Image, cx: int, cy: int, size: int, color: Color) -> void:
	# Рисуем треугольник, указывающий направление взгляда.
	var dir := -_player_ref._mesh_root.global_transform.basis.z
	var angle := atan2(dir.x, dir.z)
	
	for i in range(size):
		var r := float(i) / float(size)
		var x1 := cx + cos(angle - 2.5) * i
		var y1 := cy + sin(angle - 2.5) * i
		var x2 := cx + cos(angle + 2.5) * i
		var y2 := cy + sin(angle + 2.5) * i
		var x3 := cx + cos(angle) * (i + 1)
		var y3 := cy + sin(angle) * (i + 1)
		
		# Линии.
		_draw_line(img, int(x1), int(y1), int(x2), int(y2), color)
	
	if cx >= 0 and cx < img.get_width() and cy >= 0 and cy < img.get_height():
		img.set_pixel(cx, cy, color)


func _draw_line(img: Image, x0: int, y0: int, x1: int, y1: int, color: Color) -> void:
	var steps: int = maxi(absi(x1 - x0), absi(y1 - y0))
	if steps <= 0:
		return
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var px := int(round(lerp(float(x0), float(x1), t)))
		var py := int(round(lerp(float(y0), float(y1), t)))
		if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
			img.set_pixel(px, py, color)
