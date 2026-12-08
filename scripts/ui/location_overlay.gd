class_name LocationOverlay
extends MenuOverlay
## ============================================================================
## ОКНО ВЫБОРА ЛОКАЦИИ — список сцен мира из GameFlow.LOCATIONS и карта зон.
##
## Слева — строки локаций: клик выбирает, «НАЧАТЬ ЗДЕСЬ» запускает игру.
## Справа — схема единого мира: 3×3 зоны, углы и кольцо периметра, цвета
## берутся из BiomeMap.ZONE_COLORS, поэтому карта совпадает с радаром в игре.
## Для legacy-сцены деревни карта не рисуется: там другой мир.
## ============================================================================

signal location_chosen(index: int)

## Карта зон: у BiomeMap нет class_name, поэтому подключаем скрипт напрямую.
const BiomeMapScript := preload("res://scripts/world/biome_definition_map.gd")

## Подписи зон для карты: порядок совпадает с BiomeMap.Zone.
const ZONE_LABELS: Array[String] = [
	"ДЕРЕВНЯ", "ЛЕС", "РУИНЫ", "БОЛОТО", "ПОЛЯ", "УЩЕЛЬЕ",
	"УГОЛ СВ", "УГОЛ ЮВ", "УГОЛ ЮЗ", "ПЕРИМЕТР",
]
var _selected: int = 0
var _rows: Array[Button] = []
var _start_button: Button
var _details: Label
var _map: ZoneMap


func _window_title() -> String:
	return "ВЫБОР ЛОКАЦИИ"


func _window_subtitle() -> String:
	return "Сцена, в которой начнётся новая игра. Выбор сохраняется до выхода из меню."


func _build_content(box: VBoxContainer) -> void:
	_rows.clear()
	_selected = clampi(GameFlow.selected_location, 0, GameFlow.LOCATIONS.size() - 1)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 24)
	box.add_child(split)

	# --- Левая колонка: список локаций.
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	split.add_child(list)

	list.add_child(make_section("СЦЕНЫ"))
	for i in GameFlow.LOCATIONS.size():
		var loc: Dictionary = GameFlow.LOCATIONS[i]
		var button := make_button(str(loc.get("title", "")))
		button.name = "Btn_Location%d" % i
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_on_row_pressed.bind(i))
		list.add_child(button)
		_rows.append(button)

	_details = make_paragraph("", 15)
	list.add_child(_details)

	_start_button = make_button("НАЧАТЬ ЗДЕСЬ")
	_start_button.name = "Btn_StartHere"
	_start_button.pressed.connect(_on_start_pressed)
	list.add_child(_start_button)

	# --- Правая колонка: карта зон.
	var map_column := VBoxContainer.new()
	map_column.custom_minimum_size = Vector2(300.0, 0.0)
	map_column.add_theme_constant_override("separation", 8)
	split.add_child(map_column)
	map_column.add_child(make_section("КАРТА МИРА"))
	_map = ZoneMap.new()
	_map.custom_minimum_size = Vector2(300.0, 300.0)
	map_column.add_child(_map)
	map_column.add_child(make_paragraph(
		"Схема единого мира 180 × 180 м: 6 зон, 3 переходных угла и кольцо периметра.",
		13))

	_refresh()


func _initial_focus() -> Control:
	if _selected >= 0 and _selected < _rows.size():
		return _rows[_selected]
	return _start_button


func _on_row_pressed(index: int) -> void:
	_selected = clampi(index, 0, GameFlow.LOCATIONS.size() - 1)
	_refresh()


func _on_start_pressed() -> void:
	GameFlow.selected_location = _selected
	location_chosen.emit(_selected)
	close()
	GameFlow.start_new_game()


## Подсветка выбранной строки, описание и карта под выбранную сцену.
func _refresh() -> void:
	for i in _rows.size():
		style_button(_rows[i], false, i == _selected)
	if _selected < 0 or _selected >= GameFlow.LOCATIONS.size():
		return
	var loc: Dictionary = GameFlow.LOCATIONS[_selected]
	var scene_path: String = str(loc.get("scene", ""))
	var is_world: bool = scene_path == GameFlow.WORLD_SCENE
	_details.text = "%s\n%s" % [
		str(loc.get("subtitle", "")),
		"Единый процедурный мир: карта справа." if is_world
			else "Старая сцена деревни: карта зон к ней не относится.",
	]
	if _map != null:
		_map.show_world = is_world
		_map.queue_redraw()


## Схема мира: кольцо периметра, сетка 3×3 и подписи зон.
class ZoneMap extends Control:
	## false — выбранная сцена не единый мир, карта гаснет.
	var show_world: bool = true

	func _draw() -> void:
		var side: float = minf(size.x, size.y)
		var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
		var cell: float = side / 3.0
		var alpha: float = 1.0 if show_world else 0.25

		# Периметр: внешнее кольцо вокруг сетки.
		draw_rect(Rect2(origin, Vector2(side, side)),
			Color(BiomeMapScript.ZONE_COLORS[BiomeMapScript.Zone.PERIMETER], alpha))
		var inner := origin + Vector2(cell * 0.18, cell * 0.18)
		var inner_side: float = side - cell * 0.36

		# Сетка 3×3: углы — переходные зоны, центр и стороны — основные.
		for row in 3:
			for col in 3:
				var zone: int = _zone_at(row, col)
				var rect := Rect2(inner + Vector2(float(col) * inner_side / 3.0,
					float(row) * inner_side / 3.0),
					Vector2(inner_side / 3.0, inner_side / 3.0))
				draw_rect(rect, Color(BiomeMapScript.ZONE_COLORS[zone], alpha))
				draw_rect(rect, Color(0.02, 0.03, 0.05, 0.55 * alpha), false, 1.0)

		# Подписи зон: только для основных, чтобы не рябило.
		var font := ThemeDB.fallback_font
		for row in 3:
			for col in 3:
				var zone: int = _zone_at(row, col)
				if zone >= BiomeMapScript.Zone.CORNER_NE:
					continue
				var center := inner + Vector2(
					(float(col) + 0.5) * inner_side / 3.0,
					(float(row) + 0.5) * inner_side / 3.0)
				var text: String = ZONE_LABELS[zone]
				var text_size: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
					-1, 12).x
				draw_string(font, center - Vector2(text_size * 0.5, -4.0), text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
					Color(0.95, 0.97, 1.0, 0.9 * alpha))

		# Рамка карты.
		draw_rect(Rect2(origin, Vector2(side, side)),
			Color(ThemeWinter.ICE_LIGHT, 0.6 * alpha), false, 1.5)

	func _zone_at(row: int, col: int) -> int:
		# Углы сетки — переходные зоны, остальные клетки — основные.
		if row == 0 and col == 0:
			return BiomeMapScript.Zone.CORNER_SW
		if row == 0 and col == 2:
			return BiomeMapScript.Zone.CORNER_NE
		if row == 2 and col == 2:
			return BiomeMapScript.Zone.CORNER_SE
		if row == 0:
			return BiomeMapScript.Zone.FOREST
		if row == 1 and col == 0:
			return BiomeMapScript.Zone.FIELDS
		if row == 1 and col == 1:
			return BiomeMapScript.Zone.VILLAGE
		if row == 1 and col == 2:
			return BiomeMapScript.Zone.RUINS
		if row == 2 and col == 1:
			return BiomeMapScript.Zone.SWAMP
		return BiomeMapScript.Zone.GORGE
