# event_log_panel.gd
# Panel visual del historial de eventos. Construye su UI por código.
class_name EventLogPanel
extends PanelContainer

const MAX_VISIBLE_LABELS: int = 200
const DEBUG_PANEL_POS := Vector2(16.0, 16.0)
const LIST_PANEL_POS  := Vector2(640.0, 16.0)
const SPAWN_PANEL_POS := Vector2(350.0, 16.0)

const FILTERS: Array[StringName] = [&"", &"social", &"romance", &"system", &"debug"]

var _scroll: ScrollContainer
var _list: VBoxContainer
var _body: VBoxContainer
var _collapse_btn: Button
var _filter_buttons: Dictionary = {}
var _active_category: StringName = &""
var _collapsed: bool = false

var _debug_panel: DebugPanel = null
var _spawn_panel: SpawnPanel = null
var _creature_list_panel: CreatureListPanel = null


func _ready() -> void:
	_build_ui()
	_create_managed_panels()
	EventLog.entry_added.connect(_on_entry_added)
	_rebuild_entries()


func _build_ui() -> void:
	custom_minimum_size = Vector2(320.0, 220.0)
	UiStyle.apply_panel(self)

	var margin := MarginContainer.new()
	UiStyle.apply_margins(margin)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	margin.add_child(root)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)

	var title := UiStyle.section_label("HISTORIAL")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_collapse_btn = UiStyle.toggle_button("Ocultar", UiStyle.TEXT_MUTED)
	_collapse_btn.tooltip_text = "Plegar o desplegar el historial"
	_collapse_btn.pressed.connect(_on_collapse_pressed)
	header_row.add_child(_collapse_btn)

	root.add_child(header_row)

	var tools_row := HFlowContainer.new()
	tools_row.add_theme_constant_override("h_separation", 6)
	tools_row.add_theme_constant_override("v_separation", 2)

	var debug_btn := UiStyle.toggle_button("Debug", UiStyle.DEBUG_ACCENT)
	debug_btn.tooltip_text = "Panel de depuración (F1)"
	debug_btn.pressed.connect(_on_debug_button_pressed)
	tools_row.add_child(debug_btn)

	var spawn_btn := UiStyle.toggle_button("Crear criatura", UiStyle.SPAWN_ACCENT)
	spawn_btn.tooltip_text = "Crear una nueva criatura"
	spawn_btn.pressed.connect(_on_spawn_button_pressed)
	tools_row.add_child(spawn_btn)

	var list_btn := UiStyle.toggle_button("Lista", UiStyle.LIST_ACCENT)
	list_btn.tooltip_text = "Lista de criaturas (F2)"
	list_btn.pressed.connect(_on_list_button_pressed)
	tools_row.add_child(list_btn)

	root.add_child(tools_row)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 4)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body)

	var filter_row := HFlowContainer.new()
	filter_row.add_theme_constant_override("h_separation", 6)
	filter_row.add_theme_constant_override("v_separation", 0)
	_build_filters(filter_row)
	_body.add_child(filter_row)

	_body.add_child(UiStyle.separator())

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)


func _build_filters(parent: HFlowContainer) -> void:
	for category: StringName in FILTERS:
		var label: String = "Todo" if category == &"" \
			else UiStyle.CATEGORY_LABELS.get(category, str(category))
		var color: Color = UiStyle.CATEGORY_COLORS.get(category, UiStyle.TEXT_MUTED)
		var btn := UiStyle.toggle_button(label, color)
		btn.tooltip_text = "Filtrar: %s" % label
		btn.pressed.connect(_on_filter_pressed.bind(category))
		_filter_buttons[category] = btn
		parent.add_child(btn)
	_update_filter_styles()


func _update_filter_styles() -> void:
	for category: StringName in _filter_buttons:
		var btn := _filter_buttons[category] as Button
		if btn == null:
			continue
		var color: Color
		if category == _active_category:
			color = UiStyle.TEXT_TITLE
		elif category == &"":
			color = UiStyle.TEXT_MUTED
		else:
			color = UiStyle.CATEGORY_COLORS.get(category, UiStyle.TEXT_MUTED)
		btn.add_theme_color_override("font_color", color)


# ─── Entradas ────────────────────────────────────────────────────────────────

func _on_entry_added(text: String, timestamp: String, category: StringName) -> void:
	if not _matches_filter(category):
		return
	_add_label(text, timestamp, category)
	_scroll_to_bottom()


func _matches_filter(category: StringName) -> bool:
	return _active_category == &"" or category == _active_category


func _rebuild_entries() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	for entry: Dictionary in EventLog.entries:
		var category: StringName = entry.get("category", EventLog.DEFAULT_CATEGORY)
		if _matches_filter(category):
			_add_label(entry["text"], entry["timestamp"], category)

	_scroll_to_bottom()


func _add_label(text: String, timestamp: String, category: StringName) -> void:
	var lbl := Label.new()
	lbl.text = "[%s] %s" % [timestamp, text]
	lbl.add_theme_font_size_override("font_size", UiStyle.FONT_BODY_SMALL)
	lbl.add_theme_color_override(
		"font_color", UiStyle.CATEGORY_COLORS.get(category, UiStyle.TEXT_PRIMARY)
	)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(lbl)

	if _list.get_child_count() > MAX_VISIBLE_LABELS:
		var oldest := _list.get_child(0)
		_list.remove_child(oldest)
		oldest.queue_free()


func _scroll_to_bottom() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _on_filter_pressed(category: StringName) -> void:
	if _active_category == category:
		return
	_active_category = category
	_update_filter_styles()
	_rebuild_entries()


func _on_collapse_pressed() -> void:
	_collapsed = not _collapsed
	_body.visible = not _collapsed
	_collapse_btn.text = "Mostrar" if _collapsed else "Ocultar"


# ─── Paneles gestionados ──────────────────────────────────────────────────────

func _create_managed_panels() -> void:
	var ui_root := _get_ui_root()
	_debug_panel = DebugPanel.new()
	_place_panel(ui_root, _debug_panel, DEBUG_PANEL_POS)
	_creature_list_panel = CreatureListPanel.new()
	_place_panel(ui_root, _creature_list_panel, LIST_PANEL_POS)

	var toast_layer := ToastLayer.new()
	var host := get_tree().current_scene
	if host == null:
		host = ui_root
	host.call_deferred("add_child", toast_layer)


## Añade un panel flotante a la raíz de UI (fuera de cualquier contenedor).
func _place_panel(root: Node, panel: Control, pos: Vector2) -> void:
	panel.position = pos
	panel.visible = false
	# La escena aún está montando hijos durante _ready; se añade en diferido.
	root.call_deferred("add_child", panel)


## Primer CanvasLayer ancestro (UI); así los paneles no quedan dentro del
## MarginContainer del historial, que sobrescribe su posición.
func _get_ui_root() -> Node:
	var node := get_parent()
	while node != null and not (node is CanvasLayer):
		node = node.get_parent()
	if node != null:
		return node
	return get_tree().current_scene


func _toggle_panel(panel: Control) -> void:
	panel.visible = not panel.visible
	if panel.visible and panel.get_parent() != null:
		panel.get_parent().move_child(panel, -1)


func _get_spawn_panel() -> SpawnPanel:
	if _spawn_panel != null and is_instance_valid(_spawn_panel):
		return _spawn_panel
	_spawn_panel = get_tree().get_first_node_in_group("spawn_panel") as SpawnPanel
	if _spawn_panel == null:
		_spawn_panel = SpawnPanel.new()
		_spawn_panel.agent_scene = load("res://base_agent_template.tscn")
		_place_panel(_get_ui_root(), _spawn_panel, SPAWN_PANEL_POS)
	return _spawn_panel


func _on_debug_button_pressed() -> void:
	if _debug_panel != null:
		_toggle_panel(_debug_panel)


func _on_spawn_button_pressed() -> void:
	var panel := _get_spawn_panel()
	if panel != null:
		_toggle_panel(panel)


func _on_list_button_pressed() -> void:
	if _creature_list_panel == null:
		return
	_toggle_panel(_creature_list_panel)
	if _creature_list_panel.visible:
		_creature_list_panel.refresh()
