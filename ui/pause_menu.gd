# pause_menu.gd
# Menú de pausa con lista de slots de guardado múltiples.
class_name PauseMenu
extends CanvasLayer

var _panel: PanelContainer
var _slot_list: VBoxContainer
var _btn_new_save: Button
var _btn_resume: Button
var _btn_quit: Button
var _status_label: Label

var _is_open: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	SaveManager.slots_refreshed.connect(_refresh_slot_list)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			_toggle_menu()
			get_viewport().set_input_as_handled()


func _toggle_menu() -> void:
	_is_open = not _is_open
	visible = _is_open
	get_tree().paused = _is_open
	if _is_open:
		_refresh_slot_list()


# ─── Construcción de UI ───────────────────────────────────────────────────────

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(360.0, 0.0)
	UiStyle.apply_panel(_panel, UiStyle.BG_PANEL_PAUSE)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	UiStyle.apply_margins(margin)
	_panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var title := UiStyle.title_label("PAUSA", UiStyle.TEXT_TITLE, 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	_btn_resume = UiStyle.primary_button("Reanudar")
	_btn_resume.pressed.connect(_on_resume_pressed)
	root.add_child(_btn_resume)

	root.add_child(UiStyle.separator())

	root.add_child(UiStyle.section_label("PARTIDAS GUARDADAS"))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 180.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", 6)
	_slot_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_slot_list)

	_btn_new_save = UiStyle.button("Guardar como nueva partida")
	_btn_new_save.pressed.connect(_on_new_save_pressed)
	root.add_child(_btn_new_save)

	root.add_child(UiStyle.separator())
	_build_controls_section(root)

	root.add_child(UiStyle.separator())

	_btn_quit = UiStyle.button("Salir del juego")
	_btn_quit.pressed.connect(_on_quit_pressed)
	root.add_child(_btn_quit)

	_status_label = UiStyle.body_label(
		"", UiStyle.FONT_BODY_SMALL, UiStyle.TEXT_MUTED
	)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status_label)


func _build_controls_section(parent: VBoxContainer) -> void:
	var toggle_btn := UiStyle.toggle_button("Mostrar controles", UiStyle.TEXT_MUTED)
	parent.add_child(toggle_btn)

	var content := VBoxContainer.new()
	content.visible = false
	parent.add_child(content)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 3)
	content.add_child(grid)

	var controls: Array[Array] = [
		["F1", "Panel de depuración"],
		["F2", "Lista de criaturas"],
		["Esc", "Menú de pausa"],
		["Clic izquierdo", "Seleccionar criatura"],
		["Clic sostenido", "Arrastrar criatura"],
		["Clic derecho + arrastrar", "Mover cámara"],
		["Rueda del ratón", "Zoom"],
		["Arrastrar paneles", "Mover paneles flotantes"],
	]
	for row: Array in controls:
		var key_lbl := UiStyle.body_label(row[0], UiStyle.FONT_SMALL, UiStyle.TEXT_TITLE)
		key_lbl.custom_minimum_size = Vector2(130.0, 0.0)
		grid.add_child(key_lbl)
		grid.add_child(UiStyle.body_label(row[1], UiStyle.FONT_SMALL, UiStyle.TEXT_MUTED))

	toggle_btn.pressed.connect(func() -> void:
		content.visible = not content.visible
		toggle_btn.text = "Ocultar controles" if content.visible else "Mostrar controles"
	)


# ─── Lista dinámica de slots ───────────────────────────────────────────────────

func _refresh_slot_list() -> void:
	for child: Node in _slot_list.get_children():
		child.queue_free()

	var slots: Array[Dictionary] = SaveManager.list_slots()

	if slots.is_empty():
		_slot_list.add_child(UiStyle.body_label(
			"No hay partidas guardadas.", UiStyle.FONT_BODY_SMALL, UiStyle.TEXT_MUTED
		))
		return

	for slot: Dictionary in slots:
		_slot_list.add_child(_build_slot_row(slot))


func _build_slot_row(slot: Dictionary) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.add_theme_stylebox_override("panel", UiStyle.row_style())

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	row_panel.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.add_theme_constant_override("separation", 1)
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var name_lbl := UiStyle.body_label(slot["display_name"])
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.tooltip_text = slot["display_name"]
	info_vbox.add_child(name_lbl)

	var count: int = int(slot["agent_count"])
	var count_text: String = "1 criatura" if count == 1 else "%d criaturas" % count
	var meta_lbl := UiStyle.body_label(
		"%s - %s" % [slot["saved_at_readable"], count_text],
		UiStyle.FONT_SMALL,
		UiStyle.TEXT_MUTED
	)
	info_vbox.add_child(meta_lbl)

	hbox.add_child(info_vbox)

	var btn_load := UiStyle.button("Cargar")
	btn_load.custom_minimum_size = Vector2(64.0, 24.0)
	btn_load.add_theme_font_size_override("font_size", UiStyle.FONT_SMALL)
	btn_load.pressed.connect(_on_load_pressed.bind(slot["slot_id"], slot["display_name"]))
	hbox.add_child(btn_load)

	var btn_overwrite := UiStyle.button("Sobrescribir")
	btn_overwrite.tooltip_text = "Sobrescribir con la partida actual"
	btn_overwrite.custom_minimum_size = Vector2(88.0, 24.0)
	btn_overwrite.add_theme_font_size_override("font_size", UiStyle.FONT_SMALL)
	btn_overwrite.pressed.connect(
		_on_overwrite_pressed.bind(slot["slot_id"], slot["display_name"])
	)
	hbox.add_child(btn_overwrite)

	var btn_delete := UiStyle.button("Eliminar")
	btn_delete.tooltip_text = "Eliminar esta partida"
	btn_delete.custom_minimum_size = Vector2(68.0, 24.0)
	btn_delete.add_theme_font_size_override("font_size", UiStyle.FONT_SMALL)
	btn_delete.add_theme_color_override("font_color", UiStyle.ERROR)
	btn_delete.pressed.connect(
		_on_delete_pressed.bind(slot["slot_id"], slot["display_name"])
	)
	hbox.add_child(btn_delete)

	return row_panel


# ─── Acciones ─────────────────────────────────────────────────────────────────

func _on_resume_pressed() -> void:
	_toggle_menu()


func _on_new_save_pressed() -> void:
	var slot_id: String = SaveManager.generate_new_slot_id()
	var display_name: String = "Partida %s" % Time.get_datetime_string_from_system().replace("T", " ")
	var ok: bool = SaveManager.save_game(slot_id, display_name)
	_show_status("Partida guardada." if ok else "Error al guardar.", ok)


func _on_overwrite_pressed(slot_id: String, display_name: String) -> void:
	var ok: bool = SaveManager.save_game(slot_id, display_name)
	_show_status("'%s' sobrescrita." % display_name if ok else "Error al guardar.", ok)


func _on_load_pressed(slot_id: String, display_name: String) -> void:
	var ok: bool = await SaveManager.load_game(slot_id)
	_show_status("'%s' cargada." % display_name if ok else "Error al cargar.", ok)
	if ok:
		_toggle_menu()


func _on_delete_pressed(slot_id: String, display_name: String) -> void:
	var dialog: ConfirmDialog = ConfirmDialog.ask(
		get_tree().current_scene,
		"Eliminar partida",
		"¿Eliminar la partida '%s'?" % display_name,
		"Eliminar",
		true
	)
	dialog.confirmed.connect(func() -> void:
		var ok: bool = SaveManager.delete_save(slot_id)
		_show_status("Partida eliminada." if ok else "Error al eliminar.", ok)
	)


func _on_quit_pressed() -> void:
	var dialog: ConfirmDialog = ConfirmDialog.ask(
		get_tree().current_scene,
		"Salir del juego",
		"¿Salir del juego? Se perderán los cambios no guardados.",
		"Salir",
		true
	)
	dialog.confirmed.connect(func() -> void: get_tree().quit())


func _show_status(text: String, success: bool) -> void:
	UiStyle.show_status(_status_label, text, success)
