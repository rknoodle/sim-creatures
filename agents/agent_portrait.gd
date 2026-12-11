# agent_portrait.gd
class_name AgentPortrait
extends Node

## Tamaño en píxeles al que queremos que se vea el retrato en el mundo.
## Equivale al tamaño de tus sprites originales (114x114 * 0.5 scale = 57px efectivos).
@export var target_display_size: float = 57.0

@onready var _viewport: PortraitViewport = $PortraitViewport

var _sprite: Sprite2D = null
var _portrait_data: PortraitData = null

# Rectángulo opaco de cada textura de capa, cacheado (get_used_rect es costoso).
static var _used_rect_cache: Dictionary = {}


func _ready() -> void:
	_sprite = get_parent().get_node_or_null("Sprite2D") as Sprite2D
	await get_tree().process_frame
	var agent := get_parent() as BaseAgent
	if agent != null and agent.identity != null and agent.identity.portrait != null:
		apply(agent.identity.portrait)


func apply(data: PortraitData) -> void:
	if data == null:
		return
	_portrait_data = data
	_viewport.apply_portrait(data)
	# Esperar dos frames para que el SubViewport renderice
	await get_tree().process_frame
	await get_tree().process_frame
	_apply_to_sprite()


func _apply_to_sprite() -> void:
	if _sprite == null:
		return
	_sprite.texture = _viewport.get_texture()

	# Calcular escala para que el retrato ocupe target_display_size píxeles,
	# independientemente del body_scale del agente (que ya aplica scale al nodo raíz).
	var agent := get_parent() as BaseAgent
	var body_scale: float = 1.0
	if agent != null and agent.identity != null:
		body_scale = agent.identity.body_scale

	# El viewport es 512px. Queremos target_display_size px en pantalla.
	# Como el nodo raíz ya tiene scale = body_scale, compensamos dividiéndolo.
	var final_scale: float = target_display_size / (512.0 * body_scale)
	_sprite.scale = Vector2(final_scale, final_scale)
	_sprite.centered = true

	# El anillo también hereda el scale del agente: dividimos por body_scale para
	# que su tamaño visual coincida siempre con el retrato. Además lo centramos en
	# el contenido opaco del lienzo (algunos retratos no están centrados).
	var selection: SelectionComponent = \
		get_parent().get_node_or_null("SelectionComponent") as SelectionComponent
	if selection != null:
		selection.update_radius(target_display_size * 0.5 / body_scale)
		selection.set_indicator_line_width(2.0 / body_scale)
		var content_center: Vector2 = _portrait_content_center(_portrait_data)
		selection.set_indicator_offset(
			(content_center - Vector2(256.0, 256.0)) * final_scale
		)


## Centro del contenido visible del retrato dentro del lienzo 512×512.
func _portrait_content_center(data: PortraitData) -> Vector2:
	if data == null:
		return Vector2(256.0, 256.0)

	var merged := Rect2i()
	var has_rect: bool = false
	for layer_name: StringName in PortraitData.LAYER_NAMES:
		var layer: PortraitLayerData = data.get_layer(layer_name)
		if layer == null or layer.texture == null or not layer.visible:
			continue
		var used: Rect2i = _texture_used_rect(layer.texture)
		if used.size == Vector2i.ZERO:
			continue
		var offset := Vector2i(roundi(layer.offset.x), roundi(layer.offset.y))
		var layer_rect := Rect2i(used.position + offset, used.size)
		merged = layer_rect if not has_rect else merged.merge(layer_rect)
		has_rect = true

	if not has_rect:
		return Vector2(256.0, 256.0)
	return Vector2(merged.position) + Vector2(merged.size) * 0.5


func _texture_used_rect(texture: Texture2D) -> Rect2i:
	if _used_rect_cache.has(texture):
		var cached: Rect2i = _used_rect_cache[texture]
		return cached
	var img: Image = texture.get_image()
	var used := img.get_used_rect() if img != null else Rect2i()
	_used_rect_cache[texture] = used
	return used


func refresh_layer(layer_name: StringName) -> void:
	_viewport.refresh_layer(layer_name)
	await get_tree().process_frame
	_apply_to_sprite()
