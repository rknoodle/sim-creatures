# creature_list_panel.gd
# Panel flotante que lista todas las criaturas vivas para selección rápida.
# Se abre con F2. Arrastrable.
class_name CreatureListPanel
extends PanelContainer

var _list: VBoxContainer
var _count_label: Label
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
		if key.pressed and not key.echo and key.keycode == KEY_F2:
			visible = not visible
			if visible:
				refresh()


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
	UiStyle.apply_panel(self)

	var margin := MarginContainer.new()
	UiStyle.apply_margins(margin)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiStyle.SEPARATION)
	margin.add_child(root)

	# Header
	var header := UiStyle.header("CRIATURAS")
	_count_label = UiStyle.body_label("(0)", UiStyle.FONT_SMALL, UiStyle.TEXT_MUTED)
	header.add_child(_count_label)

	var close_btn := UiStyle.close_button()
	close_btn.pressed.connect(func() -> void: hide())
	header.add_child(close_btn)
	root.add_child(header)

	root.add_child(UiStyle.separator())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 300.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


func refresh() -> void:
	for child: Node in _list.get_children():
		child.queue_free()

	var agents: Array[Node] = get_tree().get_nodes_in_group("agents")
	_count_label.text = "(%d)" % agents.size()

	if agents.is_empty():
		_list.add_child(UiStyle.body_label(
			"Sin criaturas", UiStyle.FONT_BODY_SMALL, UiStyle.TEXT_MUTED
		))
		return

	for node: Node in agents:
		var agent := node as BaseAgent
		if agent == null:
			continue
		_list.add_child(_build_agent_row(agent))


func _build_agent_row(agent: BaseAgent) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiStyle.row_style())

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	row.add_child(hbox)

	# Género
	var is_male: bool = agent.identity.gender == IdentityData.Gender.MALE
	var gender_lbl := UiStyle.title_label(
		"Macho" if is_male else "Hembra",
		UiStyle.GENDER_MALE if is_male else UiStyle.GENDER_FEMALE,
		UiStyle.FONT_TINY
	)
	gender_lbl.tooltip_text = "Macho" if is_male else "Hembra"
	hbox.add_child(gender_lbl)

	# Info
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var name_lbl := UiStyle.body_label(agent.identity.creature_name)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.tooltip_text = agent.identity.creature_name
	info.add_child(name_lbl)

	var species_lbl := UiStyle.body_label(
		"%s - %s" % [
			agent.identity.species,
			"Adulto" if agent._age_stage == BaseAgent.AgeStage.ADULT else "Juvenil"
		],
		UiStyle.FONT_TINY,
		UiStyle.TEXT_MUTED
	)
	species_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(species_lbl)

	hbox.add_child(info)

	# Botón seleccionar
	var select_btn := UiStyle.button("Seleccionar")
	select_btn.custom_minimum_size = Vector2(84.0, 24.0)
	select_btn.add_theme_font_size_override("font_size", UiStyle.FONT_SMALL)
	select_btn.pressed.connect(func() -> void:
		EventBus.creature_selected.emit(agent)
	)
	hbox.add_child(select_btn)

	# Botón eliminar
	var delete_btn := UiStyle.button("Eliminar")
	delete_btn.custom_minimum_size = Vector2(68.0, 24.0)
	delete_btn.add_theme_font_size_override("font_size", UiStyle.FONT_SMALL)
	delete_btn.add_theme_color_override("font_color", UiStyle.ERROR)
	delete_btn.pressed.connect(func() -> void:
		_on_delete_agent(agent)
	)
	hbox.add_child(delete_btn)

	return row


func _on_delete_agent(agent: BaseAgent) -> void:
	var dialog: ConfirmDialog = ConfirmDialog.ask(
		get_tree().current_scene,
		"Eliminar criatura",
		"¿Eliminar a %s?" % agent.identity.creature_name,
		"Eliminar",
		true
	)
	dialog.confirmed.connect(func() -> void: _delete_agent_now(agent))


func _delete_agent_now(agent: BaseAgent) -> void:
	if not is_instance_valid(agent):
		return
	EventLog.push("Criatura eliminada: %s" % agent.identity.creature_name, &"system")
	EventBus.creature_deselected.emit()
	agent.queue_free()
	await get_tree().process_frame
	refresh()


func _on_node_changed(node: Node) -> void:
	if node is BaseAgent and visible:
		await get_tree().process_frame
		refresh()
