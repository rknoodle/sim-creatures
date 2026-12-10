# confirm_dialog.gd
# Modal de confirmación propio, construido por código y con el estilo de UiStyle.
# Sustituye a ConfirmationDialog para que no tenga borde de ventana ni se pueda redimensionar.
class_name ConfirmDialog
extends CanvasLayer

signal confirmed
signal canceled

var title_text: String = "Confirmar"
var message_text: String = ""
var confirm_text: String = "Aceptar"
var cancel_text: String = "Cancelar"
var danger: bool = false


## Crea el modal y lo añade a `host`. Devuelve la instancia para conectar señales.
static func ask(
	host: Node,
	title: String,
	message: String,
	confirm_label: String = "Aceptar",
	is_danger: bool = false
) -> ConfirmDialog:
	var dialog := ConfirmDialog.new()
	dialog.title_text = title
	dialog.message_text = message
	dialog.confirm_text = confirm_label
	dialog.danger = is_danger
	host.add_child(dialog)
	return dialog


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


## Esc cierra el modal antes de que lo reciba el menú de pausa.
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_cancel()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	UiStyle.apply_panel(panel, UiStyle.BG_PANEL_PAUSE, UiStyle.BORDER_STRONG)
	center.add_child(panel)

	var margin := MarginContainer.new()
	UiStyle.apply_margins(margin)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	root.add_child(UiStyle.title_label(title_text))

	var message := UiStyle.body_label(message_text)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(message)

	root.add_child(UiStyle.separator())

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	root.add_child(buttons)

	var cancel_btn := UiStyle.button(cancel_text)
	cancel_btn.pressed.connect(_on_cancel)
	buttons.add_child(cancel_btn)

	var confirm_btn := UiStyle.primary_button(confirm_text)
	if danger:
		confirm_btn.add_theme_color_override("font_color", UiStyle.ERROR)
		confirm_btn.add_theme_color_override("font_hover_color", UiStyle.ERROR)
	confirm_btn.pressed.connect(_on_confirm)
	buttons.add_child(confirm_btn)


func _on_confirm() -> void:
	confirmed.emit()
	queue_free()


func _on_cancel() -> void:
	canceled.emit()
	queue_free()
