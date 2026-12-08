class_name MapPanel
extends HUDPanel
## ============================================================================
## MAP PANEL — топ-даун карта мира.
## SubViewport рендерит мир только когда карта открыта (UPDATE_DISABLED в покое);
## туман войны — маска R8, обновление чанками; маркеры появляются каскадом.
## ============================================================================

const FOG_SHADER: Shader = preload("res://ui/shaders/fog_of_war.gdshader")
const WORLD_SIZE: float = 500.0
const CHUNK_SIZE: float = 16.0
const REVEAL_RADIUS: float = 24.0
const ZOOM_MIN: float = 60.0
const ZOOM_MAX: float = 500.0
const ZOOM_STEP: float = 40.0
const CAMERA_HEIGHT: float = 200.0

var _viewport: SubViewport = null
var _camera: Camera3D = null
var _map_rect: TextureRect = null
var _fog_rect: ColorRect = null
var _marker_layer: Control = null
var _fog_image: Image = null
var _fog_texture: ImageTexture = null
var _last_chunk: Vector2i = Vector2i(9999, 9999)
var _markers_built: bool = false
var _zoom: float = 240.0
var _pan: Vector2 = Vector2.ZERO
var _dragging: bool = false

func on_open() -> void:
	_build_once()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_build_markers()
	_reveal_around_player(true)
	if not HUDDataBridge.player_position_changed.is_connected(_on_player_moved):
		HUDDataBridge.player_position_changed.connect(_on_player_moved)

func on_close() -> void:
	super()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if HUDDataBridge.player_position_changed.is_connected(_on_player_moved):
		HUDDataBridge.player_position_changed.disconnect(_on_player_moved)

func _build_once() -> void:
	if _viewport != null:
		return
	_viewport = SubViewport.new()
	_viewport.name = "MapViewport"
	_viewport.size = Vector2i(UIDesignTokens.MAP_RENDER_SIZE, UIDesignTokens.MAP_RENDER_SIZE)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.world_3d = get_viewport().world_3d
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = _zoom
	_camera.position = Vector3(0.0, CAMERA_HEIGHT, 0.0)
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_viewport.add_child(_camera)
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content().add_child(holder)
	_map_rect = TextureRect.new()
	_map_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_map_rect.texture = _viewport.get_texture()
	holder.add_child(_map_rect)
	_fog_image = Image.create(UIDesignTokens.FOG_RESOLUTION, UIDesignTokens.FOG_RESOLUTION, false, Image.FORMAT_R8)
	_fog_image.fill(Color(0, 0, 0, 1))
	_fog_texture = ImageTexture.create_from_image(_fog_image)
	_fog_rect = ColorRect.new()
	_fog_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fog_mat := ShaderMaterial.new()
	fog_mat.shader = FOG_SHADER
	fog_mat.set_shader_parameter("mask_tex", _fog_texture)
	fog_mat.set_shader_parameter("fog_color", Color(UIDesignTokens.BG_DEEP, 0.92))
	_fog_rect.material = fog_mat
	holder.add_child(_fog_rect)
	_marker_layer = Control.new()
	_marker_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marker_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_marker_layer)
	holder.gui_input.connect(_on_map_input)
	if HUDDataBridge.world == null:
		push_warning("[MapPanel] Мир не привязан — HUDDataBridge.bind_world()") # TODO: [WINTER]

func _build_markers() -> void:
	if _markers_built:
		return
	_markers_built = true
	var cascade: Array = []
	for marker: Dictionary in HUDDataBridge.markers:
		var widget := UIIcon.new()
		widget.icon_name = marker.get("icon", &"marker_poi")
		_marker_layer.add_child(widget)
		widget.position = _world_to_map(marker["pos"]) - Vector2(UIDesignTokens.ICON_SIZE, UIDesignTokens.ICON_SIZE) * 0.5
		cascade.append(widget)
	UITweenLibrary.stagger_cascade(cascade, Vector2(0.0, float(UIDesignTokens.S16)))
	for widget: Control in cascade:
		UITweenLibrary.scale_pop(widget)

func _world_to_map(world_xz: Vector2) -> Vector2:
	var rect_size: Vector2 = _map_rect.size
	var rel: Vector2 = (world_xz - _pan) / _zoom
	return rect_size * 0.5 + rel * rect_size

func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom = maxf(ZOOM_MIN, _zoom - ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = minf(ZOOM_MAX, _zoom + ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		_camera.size = _zoom
		_camera.position = Vector3(_pan.x, CAMERA_HEIGHT, _pan.y)
		_reposition_markers()
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event
		_pan -= mm.relative / _map_rect.size * _zoom
		_camera.position = Vector3(_pan.x, CAMERA_HEIGHT, _pan.y)
		_reposition_markers()

func _reposition_markers() -> void:
	var i: int = 0
	for marker: Dictionary in HUDDataBridge.markers:
		if i < _marker_layer.get_child_count():
			var widget: Control = _marker_layer.get_child(i)
			widget.position = _world_to_map(marker["pos"]) - widget.size * 0.5
		i += 1

func _on_player_moved(world_pos: Vector3) -> void:
	_reveal_around_player(false, world_pos)

## Туман обновляется чанками: stamp только при пересечении границы CHUNK_SIZE.
func _reveal_around_player(force: bool, world_pos: Vector3 = Vector3.ZERO) -> void:
	if not force and HUDDataBridge.world == null:
		return
	var chunk := Vector2i(int(world_pos.x / CHUNK_SIZE), int(world_pos.z / CHUNK_SIZE))
	if not force and chunk == _last_chunk:
		return
	_last_chunk = chunk
	var res: int = UIDesignTokens.FOG_RESOLUTION
	var center := Vector2(world_pos.x, world_pos.z) / WORLD_SIZE * float(res) + Vector2(res, res) * 0.5
	var radius_px: float = REVEAL_RADIUS / WORLD_SIZE * float(res)
	var min_i := Vector2i(maxi(0, int(center.x - radius_px)), maxi(0, int(center.y - radius_px)))
	var max_i := Vector2i(mini(res - 1, int(center.x + radius_px)), mini(res - 1, int(center.y + radius_px)))
	for y: int in range(min_i.y, max_i.y + 1):
		for x: int in range(min_i.x, max_i.x + 1):
			var d: float = Vector2(x, y).distance_to(center)
			if d < radius_px:
				var prev: float = _fog_image.get_pixel(x, y).r
				_fog_image.set_pixel(x, y, Color(maxf(prev, 1.0 - d / radius_px), 0, 0, 1))
	_fog_texture.update(_fog_image)
