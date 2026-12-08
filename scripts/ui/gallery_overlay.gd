class_name GalleryOverlay
extends MenuOverlay
## ============================================================================
## ОКНО ГАЛЕРЕИ — карточки зон единого мира.
##
## Каждая карточка: цветной маркер зоны (цвет берётся из BiomeMap.ZONE_COLORS,
## поэтому совпадает с радаром), название, ориентир, плотность врагов и
## описание. Данные — из плана мира и zone_spawner, ничего не выдумано.
## ============================================================================

## Карта зон: у BiomeMap нет class_name, поэтому подключаем скрипт напрямую.
const BiomeMapScript := preload("res://scripts/world/biome_definition_map.gd")

## Карточки зон. zone — индекс в BiomeMap.Zone, density — модификатор
## плотности врагов из zone_spawner.gd.
const CARDS: Array[Dictionary] = [
	{
		"zone": BiomeMapScript.Zone.VILLAGE,
		"title": "Центральная деревня",
		"landmark": "дома, кузница, колодец",
		"density": "0.2",
		"text": "Стартовая безопасная зона. Здесь игрок появляется впервые "
			+ "и возвращается между вылазками.",
	},
	{
		"zone": BiomeMapScript.Zone.FOREST,
		"title": "Северный лес",
		"landmark": "старый дуб",
		"density": "1.0",
		"text": "Плотные деревья, кусты и поваленные стволы. Дуб — единственный "
			+ "объект зоны с коллизией.",
	},
	{
		"zone": BiomeMapScript.Zone.RUINS,
		"title": "Восточные руины",
		"landmark": "разрушенная башня",
		"density": "1.4",
		"text": "Колонны, арки и обломки. Самая плотная зона по врагам.",
	},
	{
		"zone": BiomeMapScript.Zone.SWAMP,
		"title": "Южное болото",
		"landmark": "болотный алтарь",
		"density": "0.9",
		"text": "Лужи, камыш, сухие деревья и мостки. Туман скрывает силуэты.",
	},
	{
		"zone": BiomeMapScript.Zone.FIELDS,
		"title": "Западные поля",
		"landmark": "маяк-мачта",
		"density": "0.6",
		"text": "Открытая трава, холмы и заборы. Врагов меньше всего среди боевых зон.",
	},
	{
		"zone": BiomeMapScript.Zone.GORGE,
		"title": "Каменистое ущелье",
		"landmark": "арка ущелья",
		"density": "1.2",
		"text": "Скалы и траншея глубиной 4 метра с бортами. Узкие проходы.",
	},
	{
		"zone": BiomeMapScript.Zone.CORNER_NE,
		"title": "Переходные углы",
		"landmark": "без ориентиров",
		"density": "0.5",
		"text": "Три угла между зонами: лес-руины, руины-болото, болото-поля. "
			+ "Без света, наполнение смешано из соседних зон.",
	},
	{
		"zone": BiomeMapScript.Zone.PERIMETER,
		"title": "Периметр",
		"landmark": "обелиск",
		"density": "0",
		"text": "Кольцо 75–90 метров: дальний фон и редкие силуэты. "
			+ "Ноль света и геймплейных коллизий.",
	},
]


func _window_title() -> String:
	return "ГАЛЕРЕЯ МИРА"


func _window_subtitle() -> String:
	return "Зоны единого мира «Дрожь»: 6 основных, 3 переходных угла и периметр."


func _build_content(box: VBoxContainer) -> void:
	box.add_child(make_section("СЦЕНЫ ИГРЫ"))
	for loc in GameFlow.LOCATIONS:
		box.add_child(make_row(str(loc.get("title", "")), str(loc.get("subtitle", "")), true))

	box.add_child(make_divider())
	box.add_child(make_section("ЗОНЫ МИРА"))

	for card in CARDS:
		box.add_child(_make_card(card))


## Карточка зоны: цветная полоса слева, название, ориентир и плотность.
func _make_card(card: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, 0.04), Color(ThemeWinter.ICE_LIGHT, 0.22), 8.0, 1.0)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	# Маркер цвета зоны — тот же цвет, что на радаре в игре.
	var marker := ColorRect.new()
	marker.custom_minimum_size = Vector2(6.0, 0.0)
	marker.color = BiomeMapScript.ZONE_COLORS[int(card.get("zone", 0))]
	row.add_child(marker)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	row.add_child(column)

	var title := Label.new()
	title.text = str(card.get("title", ""))
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", ThemeWinter.ICE_PALE)
	column.add_child(title)

	column.add_child(make_row("Ориентир", str(card.get("landmark", ""))))
	column.add_child(make_row("Плотность врагов", str(card.get("density", ""))))
	column.add_child(make_paragraph(str(card.get("text", "")), 14))
	return panel
