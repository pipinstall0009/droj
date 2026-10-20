extends RefCounted
## ============================================================================
## GRAPHICS AUDIT — проверки графического конвейера на экране GAME_OVER.
##
## Перенесено из `bug_tracker.gd`: трекер остаётся фасадом (лог, анти-спам,
## критические дампы), а сами проверки живут здесь и не зависят от его полей.
##
## Тест 1 — Z-Index / Draw Order: текст не должен рисоваться раньше
##          полноэкранного шейдерного оверлея (иначе Font Atlas уезжает
##          под пост-процессинг и растягивается в «белые линии»);
## Тест 2 — UV-clamp у screen-шейдеров (hint_screen_texture / hint_depth_texture);
## Тест 3 — alpha-оверлеи экрана смерти и тайминги наслоений.
## ============================================================================


## Полный обход сцены. Возвращает:
##   report          — строки отчёта (в том же порядке, что писались в лог);
##   violations      — нарушения порядка отрисовки;
##   shader_warnings — screen-шейдеры без clamp();
##   ui_nodes        — сколько Control-узлов попало в дамп.
static func audit(scene: Node) -> Dictionary:
	var report: Array[String] = []
	var violations: Array[String] = []
	var shader_warnings: Array[String] = []
	report.append("=== GRAPHICS PIPELINE HIERARCHY AUDIT (GAME_OVER) ===")

	# CanvasLayer-слои сцены (обнаружение слоёв с follow_viewport / слоёв выше 10).
	var canvas_layers: Array[String] = []
	for child in scene.get_children():
		if child is CanvasLayer:
			var cl := child as CanvasLayer
			canvas_layers.append("%s (layer=%d, follow_viewport=%s)" % [str(cl.name), cl.layer, str(cl.follow_viewport_enabled)])
	report.append("--- CanvasLayers ---")
	if canvas_layers.is_empty():
		report.append("  (none)")
	else:
		for line in canvas_layers:
			report.append("  %s" % line)

	# --- Тест 1: порядок отрисовки (Z-Index & Draw Order Control).
	var order: Array[Dictionary] = []
	var shader_overlays: Array[String] = []
	var text_nodes: Array[String] = []
	var ui_layer := scene.get_node_or_null("UI")
	if ui_layer != null:
		_collect_ui_draw_order(ui_layer, order, shader_overlays, text_nodes)
	report.append("--- Test 1: UI Draw Order (top->bottom, full hierarchy dump) ---")
	report.append("CanvasLayer 'UI' children count: %d" % (ui_layer.get_child_count() if ui_layer != null else -1))
	for entry in order:
		report.append("  [%s] %s visible=%s pos=%s size=%s shader_mat=%s tex=%s" % [
			str(entry["name"]), str(entry["type"]), str(entry["visible"]),
			str(entry["pos"]), str(entry["size"]), str(entry["shader_mat"]), str(entry["tex"]),
		])
	violations = _detect_draw_order_violations(order, shader_overlays, text_nodes)
	if violations.is_empty():
		report.append("  ORDER OK: no text rendered before/inside a screen shader overlay.")
	for violation in violations:
		report.append("  VIOLATION: %s" % violation)

	# --- Тест 2: UV clamp в screen-шейдерах (по всей сцене, разово).
	_inspect_scene_materials(scene, shader_warnings)
	report.append("--- Test 2: Shader Material UV Clamp Check ---")
	if shader_warnings.is_empty():
		report.append("  OK: no screen-texture shaders without clamp() found.")
	else:
		for warning in shader_warnings:
			report.append("  WARNING: %s" % warning)

	# --- Тест 3: альфа-оверлеи экрана смерти и тайминги наслоений.
	report.append("--- Test 3: Alpha Overlay State & Timing ---")
	var overlay_lines: Array[String] = _snapshot_alpha_overlays(scene)
	if overlay_lines.is_empty():
		report.append("  (no death-screen overlays found)")
	else:
		for line in overlay_lines:
			report.append("  %s" % line)

	return {
		"report": report,
		"violations": violations,
		"shader_warnings": shader_warnings,
		"ui_nodes": order.size(),
	}


## Рекурсивный сбор UI-иерархии с порядком отрисовки (порядок детей = порядок
## рендера: ранние дети рисуются ПЕРВЫМИ, т.е. ПОД более поздними).
static func _collect_ui_draw_order(node: Node, order: Array[Dictionary],
		shader_overlays: Array[String], text_nodes: Array[String]) -> void:
	if node is Control:
		var c := node as Control
		var has_shader := c.material is ShaderMaterial
		var entry := {
			"name": str(c.name),
			"type": c.get_class(),
			"visible": c.is_visible_in_tree(),
			"pos": c.position.round(),
			"size": c.size.round(),
			"shader_mat": has_shader,
			"tex": "",
		}
		if c is TextureRect:
			var tr := c as TextureRect
			if tr.texture != null:
				entry["tex"] = "%dx%d" % [tr.texture.get_width(), tr.texture.get_height()]
		order.append(entry)
		if c is Label or c is RichTextLabel:
			text_nodes.append(str(c.name))
		var mat := c.material
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			if _shader_samples_screen(sm):
				shader_overlays.append(str(c.name))
	for child in node.get_children():
		_collect_ui_draw_order(child, order, shader_overlays, text_nodes)


## Тест 1: текст не должен рендериться РАНЬШЕ (индекс ниже в draw order)
## полноэкранного шейдерного оверлея — иначе Font Atlas попадает под
## пост-процессинг и растягивается в «белые линии».
static func _detect_draw_order_violations(order: Array[Dictionary],
		shader_overlays: Array[String], text_nodes: Array[String]) -> Array[String]:
	var violations: Array[String] = []
	if shader_overlays.is_empty() or text_nodes.is_empty():
		return violations
	var shader_indices: Dictionary = {}
	for i in range(order.size()):
		var name_key: String = str(order[i]["name"])
		if shader_overlays.has(name_key):
			shader_indices[name_key] = i
	for text_name in text_nodes:
		for i in range(order.size()):
			if str(order[i]["name"]) != text_name:
				continue
			for overlay_name in shader_indices.keys():
				var overlay_index: int = int(shader_indices[overlay_name])
				if i < overlay_index:
					violations.append(
						"Text node '%s' is rendered before or inside the screen shader '%s'." % [text_name, overlay_name]
					)
			break
	return violations


## Использует ли шейдер чтение экранной текстуры/глубины.
static func _shader_samples_screen(sm: ShaderMaterial) -> bool:
	if sm.shader == null:
		return false
	var code: String = sm.shader.code
	return code.contains("hint_screen_texture") or code.contains("hint_depth_texture")


## Тест 2: разовый обход всей сцены (MeshInstance3D + Control материалы).
static func _inspect_scene_materials(node: Node, warnings: Array[String]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				_inspect_material_for_screen_sampling(mi.mesh.surface_get_material(i), str(mi.name), warnings)
		_inspect_material_for_screen_sampling(mi.material_override, str(mi.name), warnings)
	elif node is Control:
		_inspect_material_for_screen_sampling((node as Control).material, str(node.name), warnings)
	for child in node.get_children():
		_inspect_scene_materials(child, warnings)


static func _inspect_material_for_screen_sampling(mat: Material, node_name: String,
		warnings: Array[String]) -> void:
	if mat == null:
		return
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		if _shader_samples_screen(sm) and not sm.shader.code.contains("clamp("):
			warnings.append("'%s' (screen texture without clamp())" % node_name)
	elif mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if bm.next_pass != null:
			_inspect_material_for_screen_sampling(bm.next_pass, node_name, warnings)


## Тест 3: снимок состояния альфа-оверлеев экрана смерти + тайминги
## наслоений (visible_ratio текста одновременно с полупрозрачным оверлеем).
static func _snapshot_alpha_overlays(scene: Node) -> Array[String]:
	var lines: Array[String] = []
	var ui_layer := scene.get_node_or_null("UI")
	if ui_layer == null:
		return lines
	for child in ui_layer.get_children():
		if child is Control:
			var c := child as Control
			var interesting: bool = c.name == "blood_vignette" or c.name == "pause_dim" \
				or c.name == "context_toast" or c.name == "rhythm_label" or c.name == "hint_label"
			if interesting:
				var vr: float = float(c.get("visible_ratio"))
				lines.append(
					"%s: visible=%s modulate=%s self_modulate=%s visible_ratio=%.2f size=%s" % [
						str(c.name), str(c.is_visible_in_tree()), str(c.modulate),
						str(c.self_modulate), vr, str(c.size.round()),
					]
				)
	return lines
