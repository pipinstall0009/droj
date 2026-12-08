class_name HUDManager
extends CanvasLayer
## ============================================================================
## HUD MANAGER — единственная точка управления HUD «тихий лёд».
## Панели создаются один раз и переиспользуются (не пересоздаются).
## Замедление времени при открытой панели: Engine.time_scale = 0.2 — карта и
## рюкзак не «чит-комната»: мир продолжает жить, решение стоит времени.
## ============================================================================

const TIME_SCALE_OPEN: float = 0.2
const TAB_ACTIONS: Dictionary[StringName, int] = {
	&"hud_map": 0, &"hud_quests": 1, &"hud_inventory": 2,
}
const REQUIRED_ACTIONS: Array[StringName] = [
	&"hud_map", &"hud_quests", &"hud_inventory", &"hud_next_panel", &"hud_prev_panel", &"hud_close",
]

enum Tab { MAP, QUESTS, INVENTORY }

var _tokens: UIDesignTokens = null
var _panels: Dictionary[int, HUDPanel] = {}
var _nav_stack: Array[int] = []
var _current: int = -1
var _status: StatusPanel = null
var _compass: CompassStrip = null
var _prompt: InteractionPrompt = null
var _overlay: FrostOverlay = null
var _tooltip: HUDTooltip = null
var _panel_host: Control = null
var _status_host: Control = null
var _frost_value: float = 0.0

func _ready() -> void:
	layer = 10
	_tokens = UIDesignTokens.new()
	_apply_theme()
	_validate_actions()
	_build_hosts()
	_build_panels()
	_build_persistent()
	HUDDataBridge.temperature_changed.connect(_on_temperature)
	UIScaleManager.scale_changed.connect(_apply_scale)
	_apply_scale(UIScaleManager.scale_value)
	_on_temperature(HUDDataBridge.temperature01)

func _apply_theme() -> void:
	var theme: Theme = _tokens.build_theme()
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)

func _validate_actions() -> void:
	for action: StringName in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			push_error("[HUD] Нет действия Input Map: %s — добавьте по инструкции" % action)

func _build_hosts() -> void:
	var root: Control = get_node("HUDRoot")
	_overlay = FrostOverlay.new()
	_overlay.name = "FrostOverlay"
	root.add_child(_overlay)
	_status_host = Control.new()
	_status_host.name = "StatusHost"
	_status_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_status_host)
	_panel_host = Control.new()
	_panel_host.name = "PanelHost"
	_panel_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_panel_host)
	_tooltip = HUDTooltip.new()
	_tooltip.name = "Tooltip"
	root.add_child(_tooltip)

func _build_panels() -> void:
	var builders: Dictionary[int, Callable] = {
		Tab.MAP: func() -> HUDPanel: return MapPanel.new(),
		Tab.QUESTS: func() -> HUDPanel: return QuestPanel.new(),
		Tab.INVENTORY: func() -> HUDPanel: return InventoryPanel.new(),
	}
	for tab: int in builders.keys():
		var panel: HUDPanel = builders[tab].call()
		panel.name = "Panel_%d" % tab
		panel.setup(_tokens, tab)
		panel.custom_minimum_size = Vector2(UIDesignTokens.PANEL_WIDTH, UIDesignTokens.PANEL_HEIGHT)
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		panel.offset_left = -float(UIDesignTokens.PANEL_WIDTH) * 0.5
		panel.offset_right = float(UIDesignTokens.PANEL_WIDTH) * 0.5
		panel.offset_top = -float(UIDesignTokens.PANEL_HEIGHT) * 0.5
		panel.offset_bottom = float(UIDesignTokens.PANEL_HEIGHT) * 0.5
		_panel_host.add_child(panel)
		_panels[tab] = panel
		if panel is InventoryPanel:
			(panel as InventoryPanel).provide_tooltip(_tooltip)

func _build_persistent() -> void:
	_status = StatusPanel.new()
	_status.name = "StatusPanel"
	_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_status.position = Vector2(UIDesignTokens.S24, -float(UIDesignTokens.S48) * 3.0)
	_status_host.add_child(_status)
	_compass = CompassStrip.new()
	_compass.name = "CompassStrip"
	_compass.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_compass.position = Vector2(-float(UIDesignTokens.COMPASS_WIDTH) * 0.5, float(UIDesignTokens.S16))
	_status_host.add_child(_compass)
	_prompt = InteractionPrompt.new()
	_prompt.name = "InteractionPrompt"
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.position = Vector2(-float(UIDesignTokens.S48) * 2.0, -float(UIDesignTokens.S48) * 2.0)
	_status_host.add_child(_prompt)

## Единый источник инея: температура → все панели + overlay синхронно.
func _on_temperature(value01: float) -> void:
	_frost_value = pow(1.0 - value01, 1.4)
	_overlay.set_intensity(_frost_value)
	_status.set_frost(_frost_value)
	_prompt.set_frost(_frost_value)
	for panel: HUDPanel in _panels.values():
		panel.set_frost(_frost_value)

## Реальное время для шейдеров: пульсации живут в паузе и slow-mo.
func _process(_delta: float) -> void:
	var t: float = float(Time.get_ticks_msec()) * 0.001
	_overlay.set_ui_time(t)
	_status.set_ui_time(t)
	_prompt.set_ui_time(t)
	for panel: HUDPanel in _panels.values():
		panel.set_ui_time(t)

func _apply_scale(value: float) -> void:
	for panel: HUDPanel in _panels.values():
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2.ONE * value
	_status.pivot_offset = _status.size * 0.5
	_status.scale = Vector2.ONE * value

func _unhandled_input(event: InputEvent) -> void:
	if HUDDataBridge.menu_open:
		return
	for action: StringName in TAB_ACTIONS.keys():
		if event.is_action_pressed(action):
			toggle_panel(TAB_ACTIONS[action])
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"hud_next_panel"):
		_cycle(1)
	elif event.is_action_pressed(&"hud_prev_panel"):
		_cycle(-1)
	elif event.is_action_pressed(&"hud_close") and _current >= 0:
		close_current()
		get_viewport().set_input_as_handled()

func _cycle(direction: int) -> void:
	if _current < 0:
		toggle_panel(Tab.MAP if direction > 0 else Tab.INVENTORY)
	else:
		toggle_panel(wrapi(_current + direction, 0, _panels.size()))

func toggle_panel(tab: int) -> void:
	if _current == tab:
		close_current()
		return
	var direction: int = 1 if _current < 0 or tab > _current else -1
	if _current >= 0:
		_panels[_current].close(-direction)
		_nav_stack.append(_current)
	_current = tab
	_panels[tab].open(direction)
	Engine.time_scale = TIME_SCALE_OPEN
	HUDDataBridge.set_input_blocked(true)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func close_current() -> void:
	if _current < 0:
		return
	var direction: int = 1
	_panels[_current].close(direction)
	_current = _nav_stack.pop_back() if not _nav_stack.is_empty() else -1
	if _current >= 0:
		_panels[_current].open(-direction)
	else:
		Engine.time_scale = 1.0
		HUDDataBridge.set_input_blocked(false)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

## Вызывается миром после генерации: HUDManager.bind_world(biome).
func bind_world(world: Node3D) -> void:
	HUDDataBridge.bind_world(world)
