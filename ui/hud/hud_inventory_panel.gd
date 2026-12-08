class_name InventoryPanel
extends HUDPanel
## ============================================================================
## INVENTORY PANEL — сетка слотов + вес с шейдерной пульсацией.
## Геймпад-курсор: фокус + ui_accept. Содержимое приходит через set_slot_item.
## ============================================================================

const PULSE_SHADER: Shader = preload("res://ui/shaders/pulse.gdshader")
const COLUMNS: int = 6
const SLOT_COUNT: int = 24

var _grid: GridContainer = null
var _weight_label: Label = null
var _weight_bar: ColorRect = null
var _weight_fill: ColorRect = null
var _weight_mat: ShaderMaterial = null
var _cursor: ColorRect = null
var _slots: Array[InventorySlotWidget] = []
var _picked_index: int = -1
var _tooltip: HUDTooltip = null

func provide_tooltip(tooltip: HUDTooltip) -> void:
	_tooltip = tooltip

func on_open() -> void:
	_build_once()
	_refresh_all()
	_bind_inventory()
	if not _slots.is_empty():
		_slots[0].grab_focus()

func on_close() -> void:
	super()
	_picked_index = -1
	_unbind_inventory()
	if _tooltip != null:
		_tooltip.hide_tooltip()

## Подписка на InventoryManager: панель не пересчитывает данные сама.
func _bind_inventory() -> void:
	var manager: Node = get_node_or_null("/root/InventoryManager")
	if manager == null:
		return
	if manager.has_signal("inventory_changed") and not manager.is_connected("inventory_changed", _on_inventory_changed):
		manager.connect("inventory_changed", _on_inventory_changed)
	if manager.has_signal("weight_changed") and not manager.is_connected("weight_changed", _on_weight):
		manager.connect("weight_changed", _on_weight)
	_on_weight(manager.total_weight(), manager.max_weight)

func _unbind_inventory() -> void:
	var manager: Node = get_node_or_null("/root/InventoryManager")
	if manager == null:
		return
	if manager.has_signal("inventory_changed") and manager.is_connected("inventory_changed", _on_inventory_changed):
		manager.disconnect("inventory_changed", _on_inventory_changed)
	if manager.has_signal("weight_changed") and manager.is_connected("weight_changed", _on_weight):
		manager.disconnect("weight_changed", _on_weight)

func _refresh_all() -> void:
	for slot: InventorySlotWidget in _slots:
		_refresh_slot(slot.index)

func _refresh_slot(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var manager: Node = get_node_or_null("/root/InventoryManager")
	if manager == null:
		return
	var data: Dictionary = manager.get_slot(index)
	if data.is_empty():
		_slots[index].set_item("", null, 0)
	else:
		_slots[index].set_item(str(data["name"]), data["icon"] as Texture2D, int(data["count"]))

func _on_inventory_changed(slot_index: int) -> void:
	if slot_index < 0:
		_refresh_all()
	else:
		_refresh_slot(slot_index)

func _build_once() -> void:
	if _grid != null:
		return
	var header := HBoxContainer.new()
	content().add_child(header)
	var title := Label.new()
	title.text = HUDText.t(&"hud.tab.inventory")
	title.add_theme_font_override("font", tokens.font_for(&"title"))
	title.add_theme_font_size_override("font_size", tokens.font_size(&"title"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_weight_label = Label.new()
	_weight_label.add_theme_font_size_override("font_size", tokens.font_size(&"caption"))
	header.add_child(_weight_label)
	_weight_bar = ColorRect.new()
	_weight_bar.custom_minimum_size = Vector2(0, UIDesignTokens.WEIGHT_HEIGHT)
	_weight_bar.color = Color(UIDesignTokens.TEXT_DISABLED, 0.3)
	content().add_child(_weight_bar)
	_weight_fill = ColorRect.new()
	_weight_fill.color = UIDesignTokens.ACCENT_ICE
	_weight_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_weight_mat = ShaderMaterial.new()
	_weight_mat.shader = PULSE_SHADER
	_weight_mat.set_shader_parameter("amount", 0.5)
	_weight_fill.material = _weight_mat
	_weight_bar.add_child(_weight_fill)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", UIDesignTokens.S8)
	_grid.add_theme_constant_override("v_separation", UIDesignTokens.S8)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content().add_child(_grid)
	for i: int in SLOT_COUNT:
		var slot := InventorySlotWidget.new()
		slot.index = i
		_grid.add_child(slot)
		_slots.append(slot)
		slot.tooltip_requested.connect(func(text: String, at: Vector2) -> void:
			if _tooltip != null:
				_tooltip.show_delayed(text, at))
		slot.tooltip_dismissed.connect(func() -> void:
			if _tooltip != null:
				_tooltip.hide_tooltip())
		slot.focus_entered.connect(_on_slot_focused.bind(slot))
	_cursor = ColorRect.new()
	_cursor.color = Color(UIDesignTokens.ACCENT_ICE_BRIGHT, 0.25)
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.custom_minimum_size = Vector2(UIDesignTokens.SLOT_SIZE, UIDesignTokens.SLOT_SIZE)
	_grid.add_child(_cursor)
	_cursor.visible = false
	_on_weight(0.0, 1.0)

func _on_slot_focused(slot: InventorySlotWidget) -> void:
	_cursor.visible = true
	var tw := UITweenLibrary.tween(_cursor)
	tw.tween_property(_cursor, "global_position", slot.global_position, UIDesignTokens.DUR_FAST)

## Геймпад-«курсор»: ui_accept берёт/кладёт (перенос через InventoryManager).
func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not event.is_action_pressed("ui_accept"):
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused is InventorySlotWidget:
		var slot: InventorySlotWidget = focused
		if _picked_index < 0:
			_picked_index = slot.index
			slot.modulate = UIDesignTokens.ACCENT_ICE_BRIGHT
		else:
			var manager: Node = get_node_or_null("/root/InventoryManager")
			if manager != null:
				manager.move_item(_picked_index, slot.index)
			_slots[_picked_index].modulate = Color.WHITE
			_picked_index = -1
		get_viewport().set_input_as_handled()

## Содержимое слота задаётся снаружи (мост/геймплей), UI его не выдумывает.
func set_slot_item(slot_index: int, display_name: String, icon: Texture2D, count: int) -> void:
	if slot_index < 0 or slot_index >= _slots.size():
		return
	_slots[slot_index].set_item(display_name, icon, count)

func set_weight(total: float, capacity: float) -> void:
	_on_weight(total, capacity)

func _on_weight(total: float, capacity: float) -> void:
	if _weight_label == null:
		return
	var safe_capacity: float = maxf(capacity, 0.001)
	_weight_label.text = "%s %.1f / %.1f" % [HUDText.t(&"hud.weight"), total, capacity]
	_weight_fill.anchor_right = clampf(total / safe_capacity, 0.0, 1.0)
	var over: bool = total > capacity
	_weight_mat.set_shader_parameter("mode", 0.0 if over else 1.0)
	_weight_mat.set_shader_parameter("amount", 0.5 if over else 0.0)
	_weight_fill.color = UIDesignTokens.ACCENT_DANGER if over else UIDesignTokens.ACCENT_ICE

func set_frost(value: float) -> void:
	super(value)
	for slot: InventorySlotWidget in _slots:
		slot.set_frost(value)

func set_ui_time(time_value: float) -> void:
	super(time_value)
	if _weight_mat != null:
		_weight_mat.set_shader_parameter("ui_time", time_value)
	for slot: InventorySlotWidget in _slots:
		slot.set_ui_time(time_value)
