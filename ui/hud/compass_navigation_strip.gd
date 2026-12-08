class_name CompassStrip
extends Control
## ============================================================================
## COMPASS STRIP — компас-полоса: риски, стороны света, маркеры.
## Курс — пространственные данные камеры (не счётчик статов), поэтому
## читается в _process осознанно и только при изменении.
## ============================================================================

const FOV_DEG: float = 75.0
const TICK_STEP_DEG: float = 15.0

var _tokens: UIDesignTokens = UIDesignTokens.new()
var _last_heading: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(UIDesignTokens.COMPASS_WIDTH, UIDesignTokens.COMPASS_HEIGHT)

func _process(_delta: float) -> void:
	var heading: float = _camera_heading()
	if absf(heading - _last_heading) > 0.0005:
		_last_heading = heading
		queue_redraw()

func _camera_heading() -> float:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var fwd: Vector3 = -cam.global_transform.basis.z
	return atan2(fwd.x, -fwd.z)

func _draw() -> void:
	var font: Font = _tokens.font_for(&"micro")
	var fsize: int = _tokens.font_size(&"micro")
	var cx: float = size.x * 0.5
	var fov: float = deg_to_rad(FOV_DEG)
	var cardinals: Dictionary[float, StringName] = {
		0.0: &"hud.compass.n", PI * 0.5: &"hud.compass.e",
		PI: &"hud.compass.s", PI * 1.5: &"hud.compass.w",
	}
	for k: int in 24:
		var a: float = deg_to_rad(float(k) * TICK_STEP_DEG)
		var rel: float = wrapf(a - _last_heading, -PI, PI)
		if absf(rel) > fov:
			continue
		var x: float = cx + rel / fov * (cx - float(UIDesignTokens.S16))
		var major: bool = k % 6 == 0
		draw_line(Vector2(x, size.y * 0.6), Vector2(x, size.y * (0.9 if major else 0.75)),
			UIDesignTokens.EDGE_ICE, UIDesignTokens.LINE_THIN)
		if major:
			draw_string(font, Vector2(x - float(UIDesignTokens.S4), size.y * 0.45),
				HUDText.t(cardinals[deg_to_rad(float(k) * TICK_STEP_DEG)]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, UIDesignTokens.TEXT_SECONDARY)
	var cam_pos: Vector3 = Vector3.ZERO
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		cam_pos = cam.global_position
	for marker: Dictionary in HUDDataBridge.markers:
		var pos: Vector2 = marker["pos"]
		var a: float = atan2(pos.x - cam_pos.x, -(pos.y - cam_pos.z))
		var rel: float = wrapf(a - _last_heading, -PI, PI)
		if absf(rel) > fov:
			continue
		var x: float = cx + rel / fov * (cx - float(UIDesignTokens.S16))
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, size.y * 0.55), Vector2(x + 3.0, size.y * 0.7),
			Vector2(x, size.y * 0.85), Vector2(x - 3.0, size.y * 0.7)]), UIDesignTokens.ACCENT_ICE)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 4.0, 0.0), Vector2(cx + 4.0, 0.0), Vector2(cx, 6.0)]),
		UIDesignTokens.ACCENT_ICE_BRIGHT)
