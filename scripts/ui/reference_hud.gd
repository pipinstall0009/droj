extends CanvasLayer
## ============================================================================
## REFERENCE HUD — интерфейс по референсу (зимнее тёмное фэнтези):
##   • круглая миникарта в резном кольце (слева сверху) с компасом, метками
##     деревни и руин, точками врагов и стрелкой игрока;
##   • панель активного квеста (справа сверху): цель и расстояние до ориентира;
##   • полоса жизни и стамины с медальоном-сердцем по центру (снизу);
##   • три слота способностей (слева) и два слота предметов (справа);
##   • подсказка действия над полосой; F1 — панель управления.
##
## Всё рисуется кодом (CanvasItem.draw_*), внешних ассетов нет — только
## системный шрифт с засечками. Слой выше UIDirector (layer 11): легаси-виджеты
## либо скрыты, либо перекрыты.
## ============================================================================

const PlayerController := preload("res://scripts/twin_stick_player_controller.gd")
const PlayerQuery := preload("res://scripts/common/player_query.gd")

const MINIMAP_SIZE: float = 180.0
const MINIMAP_MARGIN: Vector2 = Vector2(28.0, 22.0)
const QUEST_SIZE: Vector2 = Vector2(330.0, 124.0)
const VITALS_SIZE: Vector2 = Vector2(520.0, 74.0)
const SLOT_SIZE: float = 52.0
const SLOT_GAP: float = 8.0
const EDGE: float = 26.0
## Радиус обзора миникарты (метры на круге радиусом 90 px).
const MAP_VIEW_RADIUS: float = 60.0

const GOLD := Color(0.78, 0.66, 0.42)
const TEXT := Color(0.93, 0.92, 0.88)
const TEXT_DIM := Color(0.72, 0.71, 0.66)

const LANDMARK_NAMES: Array[String] = [
	"Старый дуб", "Разрушенная башня", "Болотный алтарь",
	"Маяк", "Каменная арка", "Обелиск",
]
const LANDMARK_POINTS: Array[Vector2] = [
	Vector2(0.0, -72.0), Vector2(70.0, 5.0), Vector2(5.0, 72.0),
	Vector2(-70.0, -5.0), Vector2(-65.0, -65.0), Vector2(85.0, -85.0),
]

## Круглый клип: всё, что рисует миникарта, обрезается по кругу.
const CIRCLE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r2 = dot(d, d);
	if (r2 > 0.25) {
		discard;
	}
	COLOR.a *= smoothstep(0.25, 0.248, r2);
}
"""

var _root: Control
var _minimap: MinimapView
var _quest_panel: LegacyQuestPanel
var _objective_label: Label
var _progress_label: Label
var _vitals: VitalsPanel
var _prompt: Label
var _abilities: SlotRow
var _items: SlotRow
var _help: Control

var _player: AdvancedPlayerController = null
var _font: Font


func _ready() -> void:
	layer = 11
	_font = _make_font()

	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.resized.connect(_layout)

	_build_minimap()
	_build_quest()
	_build_vitals()
	_build_slots()
	_build_help()
	_bind_events()
	_layout()

	BugTracker.step("ReferenceHUD built: circular minimap, quest panel, vitals, slots.")


func _make_font() -> Font:
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Times New Roman"])
	return system


# ------------------------------------------------------------------ сборка

func _build_minimap() -> void:
	_minimap = MinimapView.new()
	_minimap.name = "Minimap"
	_minimap.size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.view_radius = MAP_VIEW_RADIUS
	_root.add_child(_minimap)


func _build_quest() -> void:
	_quest_panel = LegacyQuestPanel.new()
	_quest_panel.name = "QuestPanel"
	_quest_panel.size = QUEST_SIZE
	_quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_quest_panel)

	_add_label(_quest_panel, "АКТИВНЫЙ КВЕСТ", 15, GOLD, Vector2(20.0, 12.0))
	_add_label(_quest_panel, "ЭХО ЛЕДНИКОВ", 17, TEXT, Vector2(20.0, 32.0))
	_add_label(_quest_panel, "ЦЕЛЬ:", 13, TEXT_DIM, Vector2(20.0, 62.0))
	_objective_label = _add_label(_quest_panel, "—", 14, TEXT, Vector2(20.0, 80.0))
	_progress_label = _add_label(_quest_panel, "ЗАЧИЩЕНО: 0 / %d" % TargetManager.total_targets, 12, GOLD, Vector2(20.0, 98.0))


func _build_vitals() -> void:
	_vitals = VitalsPanel.new()
	_vitals.name = "Vitals"
	_vitals.size = VITALS_SIZE
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_vitals)

	_prompt = _add_label(_root, "ЛКМ — атака", 14, TEXT, Vector2.ZERO)
	_prompt.size = Vector2(VITALS_SIZE.x, 22.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_slots() -> void:
	_abilities = SlotRow.new()
	_abilities.name = "AbilitySlots"
	_abilities.slots = 3
	_abilities.icon_kind = SlotRow.ICON_ABILITY
	_abilities.size = Vector2(3.0 * SLOT_SIZE + 2.0 * SLOT_GAP, SLOT_SIZE)
	_root.add_child(_abilities)

	_items = SlotRow.new()
	_items.name = "ItemSlots"
	_items.slots = 2
	_items.icon_kind = SlotRow.ICON_ITEM
	_items.size = Vector2(2.0 * SLOT_SIZE + SLOT_GAP, SLOT_SIZE)
	_root.add_child(_items)


## F1 — панель управления (в референсе её нет, поэтому по умолчанию скрыта).
func _build_help() -> void:
	_help = Control.new()
	_help.name = "Help"
	_help.size = Vector2(420.0, 172.0)
	_help.visible = false
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_help)

	var plate := HelpPanel.new()
	plate.size = _help.size
	_help.add_child(plate)

	var lines: Array[String] = [
		"WASD — движение",
		"Мышь — обзор камеры",
		"ЛКМ — атака (комбо ×3)",
		"Space / ЛКМ — рывок",
		"Esc — курсор · Ctrl+R — заново",
		"F1 — скрыть подсказку",
	]
	for i in lines.size():
		_add_label(_help, lines[i], 14, TEXT, Vector2(18.0, 14.0 + float(i) * 24.0))


func _layout() -> void:
	var view: Vector2 = _root.size
	if view.x <= 0.0:
		return
	_minimap.position = MINIMAP_MARGIN
	_quest_panel.position = Vector2(view.x - QUEST_SIZE.x - 28.0, 22.0)

	var vitals_pos := Vector2((view.x - VITALS_SIZE.x) * 0.5, view.y - VITALS_SIZE.y - EDGE)
	_vitals.position = vitals_pos
	_prompt.position = vitals_pos + Vector2(0.0, -28.0)

	_abilities.position = Vector2(28.0, view.y - SLOT_SIZE - EDGE)
	_items.position = Vector2(view.x - _items.size.x - 28.0, view.y - SLOT_SIZE - EDGE)
	_help.position = Vector2((view.x - _help.size.x) * 0.5, view.y - _help.size.y - VITALS_SIZE.y - 56.0)


# ------------------------------------------------------------------ данные

func _bind_events() -> void:
	if not is_instance_valid(EventBus):
		return
	EventBus.player_hp_changed.connect(_on_hp_changed)
	EventBus.target_progress_changed.connect(_on_target_progress)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_F1:
			_help.visible = not _help.visible


func _process(_delta: float) -> void:
	if _player == null:
		_player = PlayerQuery.find_player(get_tree())
	if _player != null and is_instance_valid(_player):
		var cd: float = float(_player.get("dash_cd"))
		_vitals.stamina = clampf(1.0 - cd / PlayerController.DASH_COOLDOWN, 0.0, 1.0)
		_vitals.hp = _player.hp
		_vitals.hp_max = _player.MAX_HP
		_update_objective()
		_minimap.player_position = Vector2(_player.global_position.x, _player.global_position.z)
		var fwd: Vector3 = _player.get_facing_direction()
		_minimap.player_yaw = atan2(fwd.x, -fwd.z)
		_collect_enemies()
	_vitals.queue_redraw()
	_minimap.queue_redraw()


func _collect_enemies() -> void:
	var points: Array[Vector2] = []
	var center := _minimap.player_position
	for node in PlayerQuery.collect_enemies(get_tree()):
		var pos: Vector3 = node.global_position
		var offset := Vector2(pos.x - center.x, pos.z - center.y)
		if offset.length() <= MAP_VIEW_RADIUS:
			points.append(offset)
	_minimap.enemies = points


func _on_hp_changed(hp: float, max_hp: float) -> void:
	_vitals.hp = hp
	_vitals.hp_max = max_hp


func _on_target_progress(cleared: int, total: int) -> void:
	_progress_label.text = "ЗАЧИЩЕНО: %d / %d" % [cleared, total]


func _update_objective() -> void:
	var pos := Vector2(_player.global_position.x, _player.global_position.z)
	var best_index: int = -1
	var best_dist: float = INF
	for i in LANDMARK_POINTS.size():
		var d: float = pos.distance_to(LANDMARK_POINTS[i])
		if d < best_dist:
			best_dist = d
			best_index = i
	if best_index >= 0:
		_objective_label.text = "%s (%d м)" % [LANDMARK_NAMES[best_index], int(best_dist)]


func _add_label(parent: Node, text: String, size: int, color: Color,
		pos: Vector2) -> Label:
	var label := Label.new()
	label.text = text
	label.position = pos
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label



# ------------------------------------------------------------------ рисование

## Круглая карта: пергамент, рельеф, метки, точки врагов, стрелка игрока, кольцо.
class MinimapView extends Control:
	var player_position: Vector2 = Vector2.ZERO
	var player_yaw: float = 0.0
	var view_radius: float = 60.0
	var enemies: Array[Vector2] = []

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5
		var scale: float = (r - 16.0) / view_radius

		# Основа карты: пергамент с затемнением по краю.
		draw_circle(c, r - 3.0, Color(0.80, 0.80, 0.76))
		for i in 5:
			draw_arc(c, r - 3.0 - float(i) * 5.0, 0.0, TAU, 64,
				Color(0.5, 0.52, 0.52, 0.05), 5.0, true)

		var ink := Color(0.40, 0.42, 0.46, 0.75)
		# Горные гряды и река — намёк на рельеф вокруг лагеря.
		_draw_peak(c + Vector2(-27.0, -30.0), 20.0, ink)
		_draw_peak(c + Vector2(8.0, -46.0), 15.0, ink)
		_draw_peak(c + Vector2(-5.0, 8.0), 11.0, Color(0.40, 0.42, 0.46, 0.5))
		var river := PackedVector2Array([
			c + Vector2(30.0, -44.0), c + Vector2(18.0, -12.0),
			c + Vector2(24.0, 18.0), c + Vector2(10.0, 46.0),
		])
		draw_polyline(river, Color(0.44, 0.56, 0.66, 0.7), 2.0, true)
		draw_circle(c + Vector2(-46.0, 30.0), 12.0, Color(0.36, 0.42, 0.36, 0.35))

		# Метки деревни и арки.
		_draw_house(c + Vector2(-38.0, 22.0))
		_draw_arch(c + Vector2(40.0, -10.0))

		# Враги в радиусе обзора.
		for offset in enemies:
			var p: Vector2 = c + offset * scale
			draw_circle(p, 2.6, Color(0.72, 0.12, 0.1, 0.95))

		# Игрок в центре — стрелка по курсу.
		var dir := Vector2(sin(player_yaw), -cos(player_yaw))
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([
			c + dir * 8.0, c - dir * 5.0 + side * 5.0, c - dir * 5.0 - side * 5.0,
		]), Color(0.2, 0.42, 0.72, 1.0))

		# Кольцо карты с засечками.
		draw_arc(c, r - 2.0, 0.0, TAU, 96, Color(0.78, 0.66, 0.42, 0.98), 3.0, true)
		draw_arc(c, r - 6.0, 0.0, TAU, 96, Color(0.05, 0.06, 0.08, 0.9), 4.0, true)
		draw_arc(c, r - 10.0, 0.0, TAU, 96, Color(0.45, 0.37, 0.24, 0.8), 1.5, true)
		for i in 4:
			var angle: float = TAU * float(i) / 4.0 - PI * 0.5
			var d := Vector2(cos(angle), sin(angle))
			draw_line(c + d * (r - 12.0), c + d * (r - 1.0),
				Color(0.78, 0.66, 0.42, 0.9), 2.0)
			var tick: Vector2 = c + d * (r - 7.0)
			draw_colored_polygon(PackedVector2Array([
				tick + Vector2(0.0, -3.0), tick + Vector2(3.0, 0.0),
				tick + Vector2(0.0, 3.0), tick + Vector2(-3.0, 0.0),
			]), Color(0.86, 0.74, 0.5, 0.95))

	## Остриё горной гряды: ломаная из трёх точек.
	func _draw_peak(base: Vector2, height: float, color: Color) -> void:
		var left := base + Vector2(-height * 0.9, 0.0)
		var right := base + Vector2(height * 0.9, 0.0)
		var top := base + Vector2(0.0, -height)
		draw_polyline(PackedVector2Array([left, top, right]), color, 1.6, true)
		draw_line(top, base + Vector2(0.0, 0.0), Color(color.r, color.g, color.b, color.a * 0.5), 1.0)
		draw_line(top + Vector2(-height * 0.3, height * 0.4), base + Vector2(-height * 0.55, 0.0),
			Color(color.r, color.g, color.b, color.a * 0.4), 1.0)

	func _draw_house(pos: Vector2) -> void:
		var gold := Color(0.62, 0.42, 0.12, 0.95)
		draw_rect(Rect2(pos + Vector2(-5.0, -1.0), Vector2(10.0, 8.0)), gold)
		draw_colored_polygon(PackedVector2Array([
			pos + Vector2(-7.0, -1.0), pos + Vector2(0.0, -7.0), pos + Vector2(7.0, -1.0),
		]), gold)

	func _draw_arch(pos: Vector2) -> void:
		draw_rect(Rect2(pos + Vector2(-7.0, -5.0), Vector2(14.0, 11.0)),
			Color(0.16, 0.17, 0.2, 0.95))
		draw_arc(pos + Vector2(0.0, -4.0), 6.5, PI, TAU, 24,
			Color(0.35, 0.36, 0.4, 0.95), 2.0, true)


## Панель квеста: тёмная плашка с золотой обводкой и срезанным углом.
class LegacyQuestPanel extends Control:
	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cut: float = 14.0
		var points := PackedVector2Array([
			Vector2(cut, 0.0), Vector2(w, 0.0), Vector2(w, h),
			Vector2(0.0, h), Vector2(0.0, cut),
		])
		draw_colored_polygon(points, Color(0.05, 0.06, 0.08, 0.82))
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		draw_polyline(outline, Color(0.78, 0.66, 0.42, 0.9), 2.0, true)
		draw_line(Vector2(20.0, 54.0), Vector2(w - 20.0, 54.0),
			Color(0.45, 0.37, 0.24, 0.9), 1.0)
		var d := Vector2(w - 20.0, 18.0)
		draw_colored_polygon(PackedVector2Array([
			d + Vector2(0.0, -4.0), d + Vector2(4.0, 0.0),
			d + Vector2(0.0, 4.0), d + Vector2(-4.0, 0.0),
		]), Color(0.86, 0.74, 0.5, 0.9))


## Полосы жизни и стамины с медальоном-сердцем по центру.
class VitalsPanel extends Control:
	var hp: float = 150.0
	var hp_max: float = 150.0
	var stamina: float = 1.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var bar_h: float = 18.0
		var bar_y: float = h * 0.5 - bar_h * 0.5
		var left_w: float = 196.0
		var right_w: float = 168.0
		var heart_r: float = 22.0
		var center := Vector2(w * 0.5, h * 0.5)

		var back := PackedVector2Array([
			Vector2(10.0, 0.0), Vector2(w - 10.0, 0.0),
			Vector2(w, h * 0.5), Vector2(w - 10.0, h),
			Vector2(10.0, h), Vector2(0.0, h * 0.5),
		])
		draw_colored_polygon(back, Color(0.04, 0.045, 0.06, 0.78))
		var outline := PackedVector2Array(back)
		outline.append(back[0])
		draw_polyline(outline, Color(0.78, 0.66, 0.42, 0.85), 1.5, true)

		var hp_x: float = center.x - heart_r - 14.0 - left_w
		var st_x: float = center.x + heart_r + 14.0

		_draw_trough(Rect2(hp_x, bar_y, left_w, bar_h))
		var ratio: float = clampf(hp / maxf(hp_max, 1.0), 0.0, 1.0)
		draw_rect(Rect2(hp_x + 2.0, bar_y + 2.0, (left_w - 4.0) * ratio, bar_h - 4.0),
			Color(0.62, 0.12, 0.12, 0.95))
		draw_rect(Rect2(hp_x + 2.0, bar_y + 2.0, (left_w - 4.0) * ratio, (bar_h - 4.0) * 0.45),
			Color(0.86, 0.3, 0.24, 0.85))
		draw_rect(Rect2(hp_x, bar_y, left_w, bar_h), Color(0.78, 0.66, 0.42, 0.9), false, 1.5)

		var st_h: float = 10.0
		var st_y: float = center.y - st_h * 0.5
		_draw_trough(Rect2(st_x, st_y, right_w, st_h))
		draw_rect(Rect2(st_x + 2.0, st_y + 2.0, (right_w - 4.0) * stamina, st_h - 4.0),
			Color(0.58, 0.82, 0.95, 0.95))
		draw_rect(Rect2(st_x, st_y, right_w, st_h), Color(0.78, 0.66, 0.42, 0.8), false, 1.2)

		draw_circle(center, heart_r + 4.0, Color(0.05, 0.05, 0.07, 0.95))
		draw_arc(center, heart_r + 3.0, 0.0, TAU, 48, Color(0.78, 0.66, 0.42, 0.95), 2.0, true)
		var s: float = heart_r * 0.55
		var heart := PackedVector2Array([
			center + Vector2(0.0, s * 1.05),
			center + Vector2(-s, -s * 0.1),
			center + Vector2(-s * 0.55, -s * 0.8),
			center + Vector2(0.0, -s * 0.2),
			center + Vector2(s * 0.55, -s * 0.8),
			center + Vector2(s, -s * 0.1),
		])
		draw_colored_polygon(heart, Color(0.72, 0.16, 0.16, 0.95))

	func _draw_trough(rect: Rect2) -> void:
		draw_rect(rect, Color(0.02, 0.025, 0.035, 0.9))
		draw_rect(rect, Color(0.45, 0.37, 0.24, 0.7), false, 1.0)


## Ряд слотов: три способности (слева) или два предмета (справа).
class SlotRow extends Control:
	const ICON_ABILITY := 0
	const ICON_ITEM := 1

	var slots: int = 3
	var icon_kind: int = ICON_ABILITY

	func _draw() -> void:
		var size_px := 52.0
		var gap := 8.0
		for i in slots:
			var rect := Rect2(Vector2(float(i) * (size_px + gap), 0.0), Vector2(size_px, size_px))
			draw_rect(rect, Color(0.04, 0.05, 0.065, 0.85))
			draw_rect(rect, Color(0.78, 0.66, 0.42, 0.75), false, 1.5)
			var c: Vector2 = rect.position + Vector2(size_px, size_px) * 0.5
			if icon_kind == ICON_ABILITY:
				_draw_snowflake(c, size_px * 0.28, Color(0.62, 0.85, 1.0, 0.95))
			elif i == 0:
				_draw_potion(c)
			else:
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0.0, -5.0), c + Vector2(5.0, 0.0),
					c + Vector2(0.0, 5.0), c + Vector2(-5.0, 0.0),
				]), Color(0.3, 0.3, 0.32, 0.6))

	func _draw_snowflake(c: Vector2, r: float, color: Color) -> void:
		for i in 6:
			var a: float = TAU * float(i) / 6.0
			var dir := Vector2(cos(a), sin(a))
			draw_line(c, c + dir * r, color, 1.6)
			var tip: Vector2 = c + dir * r * 0.62
			var side: Vector2 = Vector2(-dir.y, dir.x) * r * 0.22
			draw_line(tip, tip + dir * r * 0.22 + side, color, 1.3)
			draw_line(tip, tip + dir * r * 0.22 - side, color, 1.3)

	func _draw_potion(c: Vector2) -> void:
		draw_rect(Rect2(c + Vector2(-5.0, -2.0), Vector2(10.0, 9.0)),
			Color(0.55, 0.18, 0.22, 0.95))
		draw_rect(Rect2(c + Vector2(-5.0, -2.0), Vector2(10.0, 4.0)),
			Color(0.85, 0.35, 0.3, 0.95))
		draw_rect(Rect2(c + Vector2(-3.0, -9.0), Vector2(6.0, 7.0)),
			Color(0.38, 0.3, 0.2, 0.95))


## Подложка панели подсказок (F1).
class HelpPanel extends Control:
	func _draw() -> void:
		var points := PackedVector2Array([
			Vector2(12.0, 0.0), Vector2(size.x, 0.0), Vector2(size.x, size.y),
			Vector2(0.0, size.y), Vector2(0.0, 12.0),
		])
		draw_colored_polygon(points, Color(0.05, 0.06, 0.08, 0.9))
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		draw_polyline(outline, Color(0.78, 0.66, 0.42, 0.9), 1.5, true)
