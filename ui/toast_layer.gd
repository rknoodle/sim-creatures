# toast_layer.gd
# Avisos transitorios para eventos críticos. Se construye por código.
class_name ToastLayer
extends CanvasLayer

const DURATION: float = 4.0
const FADE_TIME: float = 0.5
const MAX_TOASTS: int = 4
const WIDTH: float = 360.0
const TOP_MARGIN: float = 24.0

var _container: VBoxContainer


func _ready() -> void:
	layer = 105
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	EventLog.critical_event.connect(_on_critical_event)


func _build_ui() -> void:
	_container = VBoxContainer.new()
	_container.anchor_left = 0.5
	_container.anchor_right = 0.5
	_container.anchor_top = 0.0
	_container.anchor_bottom = 0.0
	_container.offset_left = -WIDTH * 0.5
	_container.offset_right = WIDTH * 0.5
	_container.offset_top = TOP_MARGIN
	_container.offset_bottom = TOP_MARGIN
	_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	_container.add_theme_constant_override("separation", 6)
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)


func _on_critical_event(text: String, category: StringName) -> void:
	var color: Color = UiStyle.CATEGORY_COLORS.get(category, UiStyle.TEXT_TITLE)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.apply_panel(panel, UiStyle.BG_PANEL_PAUSE, color)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var label := UiStyle.body_label(text, UiStyle.FONT_BODY_SMALL, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(label)

	panel.modulate.a = 0.0
	_container.add_child(panel)

	while _container.get_child_count() > MAX_TOASTS:
		var oldest := _container.get_child(0)
		_container.remove_child(oldest)
		oldest.queue_free()

	var tween := panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.15)
	tween.tween_interval(DURATION)
	tween.tween_property(panel, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(panel.queue_free)
