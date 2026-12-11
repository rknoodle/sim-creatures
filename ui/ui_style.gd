# ui_style.gd
# Tokens y helpers visuales compartidos por los paneles construidos por código.
# No hay Theme de proyecto: los estilos se siguen aplicando inline, pero desde aquí.
class_name UiStyle
extends RefCounted

# ─── Colores ──────────────────────────────────────────────────────────────────
const BG_PANEL        := Color(0.075, 0.075, 0.095, 0.96)
const BG_PANEL_DEBUG  := Color(0.07, 0.10, 0.07, 0.96)
const BG_PANEL_PAUSE  := Color(0.09, 0.09, 0.12, 0.97)

const BG_ROW          := Color(0.12, 0.12, 0.15, 0.85)
const BG_ROW_HOVER    := Color(0.16, 0.16, 0.20, 0.90)
const BG_ROW_ACTIVE   := Color(0.18, 0.22, 0.28, 0.95)
const BG_TRACK        := Color(0.10, 0.10, 0.12)

const BORDER          := Color(0.30, 0.30, 0.36, 0.85)
const BORDER_STRONG   := Color(0.36, 0.36, 0.44, 0.95)
const SEPARATOR       := Color(0.26, 0.26, 0.30, 0.55)

const TEXT_TITLE      := Color(0.88, 0.88, 0.94)
const TEXT_PRIMARY    := Color(0.82, 0.82, 0.86)
const TEXT_MUTED      := Color(0.55, 0.55, 0.62)
const TEXT_DIM        := Color(0.45, 0.45, 0.52)

const SUCCESS         := Color(0.55, 0.80, 0.55)
const ERROR           := Color(0.85, 0.45, 0.45)
const WARNING         := Color(0.90, 0.75, 0.10)
const CRITICAL        := Color(0.85, 0.20, 0.20)
const ACCENT          := Color(0.55, 0.70, 0.95)
const DEBUG_ACCENT    := Color(0.55, 0.85, 0.55)
const SPAWN_ACCENT    := Color(0.65, 0.85, 1.0)
const LIST_ACCENT     := Color(0.85, 0.75, 0.50)
const PORTRAIT_ACCENT := Color(0.75, 0.65, 0.90)
const PAIN            := Color(0.80, 0.25, 0.60)

const GENDER_MALE     := Color(0.45, 0.65, 1.0)
const GENDER_FEMALE   := Color(1.0, 0.55, 0.75)
const PARTNER         := Color(1.0, 0.60, 0.75)

# Categorías del historial de eventos
const CATEGORY_SOCIAL  := Color(0.60, 0.78, 1.0)
const CATEGORY_ROMANCE := PARTNER
const CATEGORY_SYSTEM  := Color(0.78, 0.78, 0.62)
const CATEGORY_DEBUG   := DEBUG_ACCENT

const CATEGORY_COLORS: Dictionary = {
	&"social": CATEGORY_SOCIAL,
	&"romance": CATEGORY_ROMANCE,
	&"system": CATEGORY_SYSTEM,
	&"debug": CATEGORY_DEBUG,
}

const CATEGORY_LABELS: Dictionary = {
	&"social": "Social",
	&"romance": "Romance",
	&"system": "Sistema",
	&"debug": "Debug",
}

# ─── Medidas ──────────────────────────────────────────────────────────────────
const FONT_TITLE      := 16
const FONT_BODY       := 12
const FONT_BODY_SMALL := 11
const FONT_SMALL      := 10
const FONT_TINY       := 9

const BUTTON_HEIGHT         := 28
const BUTTON_HEIGHT_PRIMARY := 34
const ICON_BUTTON_SIZE      := 26

const PANEL_RADIUS := 8
const ROW_RADIUS   := 5

const PANEL_MARGIN_L := 12
const PANEL_MARGIN_R := 12
const PANEL_MARGIN_T := 10
const PANEL_MARGIN_B := 14

const ROW_MARGIN_L := 8
const ROW_MARGIN_R := 8
const ROW_MARGIN_T := 5
const ROW_MARGIN_B := 5

const SEPARATION   := 6
const STATUS_SECONDS := 3.0


# ─── Estilos base ─────────────────────────────────────────────────────────────

static func panel_style(bg: Color = BG_PANEL, border: Color = BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color                   = bg
	style.corner_radius_top_left     = PANEL_RADIUS
	style.corner_radius_top_right    = PANEL_RADIUS
	style.corner_radius_bottom_left  = PANEL_RADIUS
	style.corner_radius_bottom_right = PANEL_RADIUS
	style.border_width_left   = 1
	style.border_width_right  = 1
	style.border_width_top    = 1
	style.border_width_bottom = 1
	style.border_color = border
	return style


static func apply_panel(panel: PanelContainer, bg: Color = BG_PANEL, border: Color = BORDER) -> void:
	panel.add_theme_stylebox_override("panel", panel_style(bg, border))


static func row_style(bg: Color = BG_ROW) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color                   = bg
	style.corner_radius_top_left     = ROW_RADIUS
	style.corner_radius_top_right    = ROW_RADIUS
	style.corner_radius_bottom_left  = ROW_RADIUS
	style.corner_radius_bottom_right = ROW_RADIUS
	style.content_margin_left   = ROW_MARGIN_L
	style.content_margin_right  = ROW_MARGIN_R
	style.content_margin_top    = ROW_MARGIN_T
	style.content_margin_bottom = ROW_MARGIN_B
	return style


static func apply_margins(margin: MarginContainer) -> void:
	margin.add_theme_constant_override("margin_left",   PANEL_MARGIN_L)
	margin.add_theme_constant_override("margin_right",  PANEL_MARGIN_R)
	margin.add_theme_constant_override("margin_top",    PANEL_MARGIN_T)
	margin.add_theme_constant_override("margin_bottom", PANEL_MARGIN_B)


static func separator() -> HSeparator:
	var sep := HSeparator.new()
	var style := StyleBoxFlat.new()
	style.bg_color = SEPARATOR
	sep.add_theme_stylebox_override("separator", style)
	return sep


# ─── Etiquetas ────────────────────────────────────────────────────────────────

static func title_label(
	text: String,
	color: Color = TEXT_TITLE,
	size: int = FONT_TITLE
) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


static func section_label(text: String, color: Color = TEXT_MUTED) -> Label:
	return title_label(text, color, FONT_SMALL)


static func body_label(
	text: String,
	size: int = FONT_BODY,
	color: Color = TEXT_PRIMARY
) -> Label:
	return title_label(text, color, size)


static func header(title_text: String, title_color: Color = TEXT_TITLE) -> HBoxContainer:
	var hbox := HBoxContainer.new()
	var title := title_label(title_text, title_color)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(title)
	return hbox


# ─── Botones ──────────────────────────────────────────────────────────────────

static func _button_style(bg: Color, border: Color = BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color                   = bg
	style.corner_radius_top_left     = 5
	style.corner_radius_top_right    = 5
	style.corner_radius_bottom_left  = 5
	style.corner_radius_bottom_right = 5
	style.border_width_left   = 1
	style.border_width_right  = 1
	style.border_width_top    = 1
	style.border_width_bottom = 1
	style.border_color = border
	style.content_margin_left  = 10
	style.content_margin_right = 10
	return style


static func style_button(button: Button, primary: bool = false) -> void:
	var normal_bg: Color = BG_ROW if not primary else Color(0.20, 0.24, 0.32, 0.95)
	var hover_bg: Color  = BG_ROW_HOVER if not primary else Color(0.24, 0.30, 0.40, 0.95)
	var pressed_bg: Color = Color(0.10, 0.10, 0.13) if not primary \
		else Color(0.16, 0.20, 0.28, 0.95)
	var border: Color = BORDER if not primary else ACCENT

	button.add_theme_stylebox_override("normal",  _button_style(normal_bg, border))
	button.add_theme_stylebox_override("hover",   _button_style(hover_bg, border))
	button.add_theme_stylebox_override("pressed", _button_style(pressed_bg, border))
	button.add_theme_stylebox_override("focus",   _button_style(hover_bg, ACCENT))
	button.add_theme_font_size_override("font_size", FONT_BODY)
	button.add_theme_color_override("font_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_color", TEXT_TITLE)
	button.add_theme_color_override("font_pressed_color", TEXT_TITLE)
	button.add_theme_color_override("font_disabled_color", TEXT_DIM)
	button.custom_minimum_size.y = BUTTON_HEIGHT_PRIMARY if primary else BUTTON_HEIGHT


static func button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	style_button(btn)
	return btn


static func primary_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	style_button(btn, true)
	return btn


static func icon_button(text: String, tooltip: String = "", size: int = ICON_BUTTON_SIZE) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	btn.custom_minimum_size = Vector2(size, size)
	style_button(btn)
	btn.add_theme_font_size_override("font_size", FONT_SMALL)
	return btn


static func close_button(tooltip: String = "Cerrar panel") -> Button:
	var btn := button("Cerrar")
	btn.tooltip_text = tooltip
	btn.custom_minimum_size.y = ICON_BUTTON_SIZE
	btn.add_theme_font_size_override("font_size", FONT_SMALL)
	btn.add_theme_color_override("font_color", TEXT_MUTED)
	btn.add_theme_color_override("font_hover_color", TEXT_TITLE)
	return btn


static func toggle_button(text: String, color: Color = TEXT_MUTED) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", FONT_SMALL)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", TEXT_TITLE)
	return btn


# ─── Feedback ─────────────────────────────────────────────────────────────────

## Muestra un estado con color (verde/rojo) y lo limpia automáticamente tras unos segundos.
static func show_status(
	label: Label,
	text: String,
	ok: bool,
	duration: float = STATUS_SECONDS
) -> void:
	label.text = text
	label.add_theme_color_override("font_color", SUCCESS if ok else ERROR)

	var tree := label.get_tree()
	if tree == null:
		return
	var expected: String = label.text
	tree.create_timer(duration).timeout.connect(func() -> void:
		if not is_instance_valid(label):
			return
		if label.text == expected:
			label.text = ""
	)
