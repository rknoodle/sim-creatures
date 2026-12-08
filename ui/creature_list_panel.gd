# creature_list_panel.gd
# Panel flotante que lista todas las criaturas vivas para selección rápida.
# Se abre con F2. Arrastrable.
class_name CreatureListPanel
extends PanelContainer

var _list: VBoxContainer
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	_build_ui()
	hide()
	# Actualizar lista cuando se añaden/eliminan agentes
	get_tree().node_added.connect(_on_node_changed)
	get_tree().node_removed.connect(_on_node_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.keycode == KEY_F2:
			visible = not visible
			if visible:
				_refresh_list()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_drag_offset = global_position - get_global_mouse_position()
	elif event is InputEventMouseMotion and _dragging:
		global_position = get_global_mouse_position() + _drag_offset
		var vp: Vector2 = get_viewport_rect().size
		global_position.x = clampf(global_position.x, 0.0, vp.x - size.x)
		global_position.y = clampf(global_position.y, 0.0, vp.y - size.y)


func _build_ui() -> void:
	custom_minimum_size = Vector2(200.0, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var style := StyleBoxFlat.new()
	style.bg_color                   = Color(0.08, 0.08, 0.11, 0.95)
	style.corner_radius_top_left     = 8
	style.corner_radius_top_right    = 8
	style.corner_radius_bottom_left  = 8
	style.corner_radius_bottom_right = 8
	style.border_width_left   = 1
	style.border_width_right  = 1
	style.border_width_top    = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.30, 0.30, 0.38, 0.80)
	add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   10)
	margin.add_theme_constant_override("margin_right",  10)
	margin.add_theme_constant_override("margin_top",    8)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	# Header
	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "CRIATURAS"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.85, 0.85, 0.92))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var count_lbl := Label.new()
	count_lbl.name = "CountLabel"
	count_lbl.text = "(0)"
	count_lbl.add_theme_font_size_override("font_size", 10)
	count_lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.62))
	header.add_child(count_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.60, 0.60, 0.65))
	close_btn.pressed.connect(func() -> void: hide())
	header.add_child(close_btn)
	root.add_child(header)

	root.add_child(_build_separator())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 300.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


func _refresh_list() -> void:
	for child: Node in _list.get_children():
		child.queue_free()

	var agents: Array[Node] = get_tree().get_nodes_in_group("agents")

	var count_lbl := get_node_or_null(
		"MarginContainer/VBoxContainer/HBoxContainer/CountLabel"
	) as Label
	if count_lbl != null:
		count_lbl.text = "(%d)" % agents.size()

	if agents.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Sin criaturas"
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color(0.50, 0.50, 0.55))
		_list.add_child(empty_lbl)
		return

	for node: Node in agents:
		var agent := node as BaseAgent
		if agent == null:
			continue
		_list.add_child(_build_agent_row(agent))


func _build_agent_row(agent: BaseAgent) -> PanelContainer:
	var row := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.12, 0.16, 0.85)
	style.corner_radius_top_left     = 5
	style.corner_radius_top_right    = 5
	style.corner_radius_bottom_left  = 5
	style.corner_radius_bottom_right = 5
	style.content_margin_left   = 8
	style.content_margin_right  = 6
	style.content_margin_top    = 5
	style.content_margin_bottom = 5
	row.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	row.add_child(hbox)

	# Icono de género
	var gender_lbl := Label.new()
	gender_lbl.text = "♂" if agent.identity.gender == IdentityData.Gender.MALE else "♀"
	gender_lbl.add_theme_font_size_override("font_size", 13)
	gender_lbl.add_theme_color_override("font_color",
		Color(0.45, 0.65, 1.0) if agent.identity.gender == IdentityData.Gender.MALE
		else Color(1.0, 0.55, 0.75)
	)
	hbox.add_child(gender_lbl)

	# Info
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var name_lbl := Label.new()
	name_lbl.text = agent.identity.creature_name
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.90, 0.90, 0.88))
	info.add_child(name_lbl)

	var species_lbl := Label.new()
	species_lbl.text = "%s · %s" % [
		agent.identity.species,
		"Adulto" if agent._age_stage == BaseAgent.AgeStage.ADULT else "Juvenil"
	]
	species_lbl.add_theme_font_size_override("font_size", 9)
	species_lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.62))
	info.add_child(species_lbl)

	hbox.add_child(info)

	# Botón seleccionar
	var select_btn := Button.new()
	select_btn.text = "→"
	select_btn.custom_minimum_size = Vector2(26.0, 26.0)
	select_btn.tooltip_text = "Seleccionar"
	select_btn.pressed.connect(func() -> void:
		EventBus.creature_selected.emit(agent)
	)
	hbox.add_child(select_btn)

	# Botón eliminar
	var delete_btn := Button.new()
	delete_btn.text = "🗑"
	delete_btn.custom_minimum_size = Vector2(26.0, 26.0)
	delete_btn.tooltip_text = "Eliminar criatura"
	delete_btn.add_theme_color_override("font_color", Color(0.85, 0.35, 0.35))
	delete_btn.pressed.connect(func() -> void:
		_on_delete_agent(agent)
	)
	hbox.add_child(delete_btn)

	return row


func _on_delete_agent(agent: BaseAgent) -> void:
	EventLog.push("Criatura eliminada: %s" % agent.identity.creature_name)
	EventBus.creature_deselected.emit()
	agent.queue_free()
	await get_tree().process_frame
	_refresh_list()


func _on_node_changed(node: Node) -> void:
	if node is BaseAgent and visible:
		await get_tree().process_frame
		_refresh_list()


func _build_separator() -> HSeparator:
	var sep := HSeparator.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.26, 0.26, 0.30, 0.55)
	sep.add_theme_stylebox_override("separator", style)
	return sep
