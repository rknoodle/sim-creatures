# save_manager.gd
# Singleton de guardado/carga en JSON con soporte de múltiples slots.
#class_name SaveManager
extends Node

signal game_saved(slot_id: String)
signal game_loaded(slot_id: String)
signal save_deleted(slot_id: String)
signal slots_refreshed

const SAVE_DIR: String = "user://saves/"
const AGENT_TEMPLATE_PATH: String = "res://base_agent_template.tscn"
const SAVE_FORMAT_VERSION: int = 1

var _world_time_elapsed: float = 0.0


func _process(delta: float) -> void:
	_world_time_elapsed += delta


## Devuelve metadatos de todos los slots existentes, ordenados por fecha descendente.
## Cada entrada: { "slot_id": String, "display_name": String, "timestamp": String, "agent_count": int }
func list_slots() -> Array[Dictionary]:
	_ensure_save_dir()
	var result: Array[Dictionary] = []

	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return result

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if file_name.ends_with(".json"):
			var slot_id: String = file_name.trim_suffix(".json")
			var meta: Dictionary = _read_slot_metadata(slot_id)
			if not meta.is_empty():
				result.append(meta)
		file_name = dir.get_next()
	dir.list_dir_end()

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["saved_at_unix"] > b["saved_at_unix"]
	)
	return result


func save_game(slot_id: String, display_name: String = "") -> bool:
	_ensure_save_dir()

	var agents: Array[BaseAgent] = _get_all_agents()
	var agents_data: Array = []
	for agent: BaseAgent in agents:
		agents_data.append(_serialize_agent(agent))

	var final_display_name: String = display_name if display_name != "" else slot_id

	var save_data: Dictionary = {
		"format_version": SAVE_FORMAT_VERSION,
		"meta": {
			"display_name": final_display_name,
			"saved_at_unix": Time.get_unix_time_from_system(),
			"saved_at_readable": Time.get_datetime_string_from_system(),
			"agent_count": agents.size(),
		},
		"world": {
			"time_elapsed": _world_time_elapsed,
		},
		"agents": agents_data,
	}

	var path: String = _slot_path(slot_id)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: no se pudo escribir '%s'." % path)
		return false

	file.store_string(JSON.stringify(save_data, "\t"))
	file.close()
	game_saved.emit(slot_id)
	slots_refreshed.emit()
	EventLog.push("Partida guardada en '%s' (%d criaturas)" % [final_display_name, agents.size()], &"system")
	return true


func load_game(slot_id: String) -> bool:
	var path: String = _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		push_warning("SaveManager: no existe el slot '%s'." % slot_id)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("SaveManager: no se pudo leer '%s'." % path)
		return false

	var content: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(content)
	if parsed == null or not (parsed is Dictionary):
		push_error("SaveManager: el slot '%s' está corrupto." % slot_id)
		return false

	var save_data: Dictionary = parsed as Dictionary
	_world_time_elapsed = save_data.get("world", {}).get("time_elapsed", 0.0)

	var agents_data: Array = save_data.get("agents", [])
	var format_version: int = int(save_data.get("format_version", 0))

	if format_version < SAVE_FORMAT_VERSION:
		await _load_legacy_save(agents_data)
	else:
		await _load_current_save(agents_data)

	_reconcile_relationships(_get_all_agents())

	var display_name: String = save_data.get("meta", {}).get("display_name", slot_id)
	game_loaded.emit(slot_id)
	EventLog.push("Partida '%s' cargada" % display_name, &"system", true)
	return true


## Carga del formato actual: conserva los agentes preset de la escena y
## reconstruye desde la plantilla solo los creados en runtime.
func _load_current_save(agents_data: Array) -> void:
	var preset_data: Array = []
	var spawned_data: Array = []
	for entry: Dictionary in agents_data:
		if entry.get("is_spawned", false):
			spawned_data.append(entry)
		else:
			preset_data.append(entry)

	# Nombres de los preset que deben sobrevivir a la carga.
	var preset_names: Dictionary = {}
	for entry: Dictionary in preset_data:
		preset_names[entry.get("name", "")] = true

	# Eliminar criaturas de runtime y preset que no estén en el save.
	var to_remove: Array[BaseAgent] = []
	for agent: BaseAgent in _get_all_agents():
		if agent.is_runtime_spawned:
			to_remove.append(agent)
		elif not preset_names.has(agent.identity.creature_name):
			to_remove.append(agent)
	for agent: BaseAgent in to_remove:
		agent.queue_free()
	if not to_remove.is_empty():
		await get_tree().process_frame

	# Restaurar presets sobre los agentes de escena (emparejando por nombre).
	for entry: Dictionary in preset_data:
		var creature_name: String = entry.get("name", "")
		var target: BaseAgent = _find_agent_by_name(_get_all_agents(), creature_name)
		var created: bool = false
		if target == null:
			target = _instantiate_agent(false)
			if target == null:
				continue
			await get_tree().process_frame
			created = true
		_deserialize_agent(target, entry)
		if created:
			target.apply_identity_visuals()
		target.reset_runtime_state()

	# Recrear las criaturas creadas en runtime.
	for entry: Dictionary in spawned_data:
		var new_agent: BaseAgent = _instantiate_agent(true)
		if new_agent == null:
			continue
		await get_tree().process_frame
		_deserialize_agent(new_agent, entry)
		new_agent.apply_identity_visuals()
		new_agent.reset_runtime_state()


## Carga de saves anteriores al formato versionado (todos los agentes se marcaban
## como "spawned"). Se eliminan los actuales y se recrean todos desde la plantilla.
func _load_legacy_save(agents_data: Array) -> void:
	var removed: bool = false
	for agent: BaseAgent in _get_all_agents():
		agent.queue_free()
		removed = true
	if removed:
		await get_tree().process_frame

	for entry: Dictionary in agents_data:
		var new_agent: BaseAgent = _instantiate_agent(true)
		if new_agent == null:
			continue
		await get_tree().process_frame
		_deserialize_agent(new_agent, entry)
		new_agent.apply_identity_visuals()
		new_agent.reset_runtime_state()


## Instancia una criatura desde la plantilla con recursos propios.
func _instantiate_agent(is_runtime: bool) -> BaseAgent:
	var agent_scene: PackedScene = load(AGENT_TEMPLATE_PATH)
	if agent_scene == null:
		push_error("SaveManager: no se pudo cargar '%s'." % AGENT_TEMPLATE_PATH)
		return null

	var new_agent: BaseAgent = agent_scene.instantiate() as BaseAgent
	if new_agent == null:
		push_error("SaveManager: '%s' no es un BaseAgent." % AGENT_TEMPLATE_PATH)
		return null

	new_agent.identity           = IdentityData.new()
	new_agent.chemical_profile   = ChemicalProfile.new()
	new_agent.brain              = BrainWeights.new()
	new_agent.is_runtime_spawned = is_runtime
	get_tree().current_scene.add_child(new_agent)
	return new_agent


func delete_save(slot_id: String) -> bool:
	var path: String = _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return false
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return false
	var err: Error = dir.remove(slot_id + ".json")
	if err != OK:
		push_error("SaveManager: error al eliminar slot '%s'." % slot_id)
		return false
	save_deleted.emit(slot_id)
	slots_refreshed.emit()
	EventLog.push("Partida '%s' eliminada" % slot_id, &"system")
	return true


func has_save(slot_id: String) -> bool:
	return FileAccess.file_exists(_slot_path(slot_id))


## Genera un slot_id único basado en timestamp, útil para "Guardar como nuevo".
func generate_new_slot_id() -> String:
	return "save_%d" % Time.get_unix_time_from_system()


func _slot_path(slot_id: String) -> String:
	return SAVE_DIR + slot_id + ".json"


func _ensure_save_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir != null and not dir.dir_exists("saves"):
		dir.make_dir("saves")


func _read_slot_metadata(slot_id: String) -> Dictionary:
	var file := FileAccess.open(_slot_path(slot_id), FileAccess.READ)
	if file == null:
		return {}
	var content: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(content)
	if parsed == null or not (parsed is Dictionary):
		return {}

	var data: Dictionary = parsed as Dictionary
	var meta: Dictionary = data.get("meta", {})
	return {
		"slot_id":          slot_id,
		"display_name":     meta.get("display_name", slot_id),
		"saved_at_readable": meta.get("saved_at_readable", "-"),
		"saved_at_unix":    meta.get("saved_at_unix", 0),
		"agent_count":      int(meta.get("agent_count", 0)),
	}


func _get_all_agents() -> Array[BaseAgent]:
	var result: Array[BaseAgent] = []
	for node: Node in get_tree().get_nodes_in_group("agents"):
		var agent := node as BaseAgent
		if agent != null and not agent.is_queued_for_deletion():
			result.append(agent)
	return result


func _serialize_agent(agent: BaseAgent) -> Dictionary:
	var memory_data: Array = []
	for agent_id: int in agent.memory.social_memory:
		var entry: Dictionary = agent.memory.social_memory[agent_id]
		memory_data.append({
			"name":         entry["name"],
			"affinity":     entry["affinity"],
			"relationship": int(entry["relationship"]),
			"met_at_unix":  entry.get("met_at_unix", Time.get_unix_time_from_system()),
		})

	return {
		"name":         agent.identity.creature_name,
		"gender":       int(agent.identity.gender),
		"species":      agent.identity.species,
		"body_scale":   agent.identity.body_scale,
		"body_scale_range": agent.identity.body_scale_range,
		"age_to_adult": agent.identity.age_to_adult,
		"identity_start_age": agent.identity.start_age,
		"courtship_pursue_speed_multiplier": \
			agent.identity.courtship_pursue_speed_multiplier,
		"sprite_path":  _texture_path(agent.identity.sprite_texture),
		"position_x":   agent.global_position.x,
		"position_y":   agent.global_position.y,
		"move_speed":   agent.move_speed,
		"start_age":    agent.start_age,
		"chemicals":    agent.chemical_profile.to_dict(),
		"chemical_rates": agent.chemical_profile.rates_to_dict(),
		"brain_weights": agent.brain.to_dict(),
		"age_stage":    int(agent._age_stage),
		"age_timer":    agent._age_timer,
		"social_memory": memory_data,
		"portrait":     _serialize_portrait(agent.identity.portrait),
		"is_spawned":   agent.is_runtime_spawned,
	}


## Devuelve la ruta de una textura apta para persistir, o "" si no la tiene.
func _texture_path(texture: Texture2D) -> String:
	if texture == null:
		return ""
	return texture.resource_path



func _deserialize_agent(agent: BaseAgent, data: Dictionary) -> void:
	agent.identity.creature_name = data.get("name", agent.identity.creature_name)
	agent.identity.gender  = int(data.get("gender", int(agent.identity.gender))) \
		as IdentityData.Gender
	agent.identity.species = data.get("species", agent.identity.species)
	agent.identity.body_scale   = float(data.get("body_scale", agent.identity.body_scale))
	agent.identity.body_scale_range = float(data.get(
		"body_scale_range", agent.identity.body_scale_range
	))
	agent.identity.age_to_adult = float(data.get("age_to_adult", agent.identity.age_to_adult))
	agent.identity.start_age = float(data.get(
		"identity_start_age", agent.identity.start_age
	))
	agent.identity.courtship_pursue_speed_multiplier = float(data.get(
		"courtship_pursue_speed_multiplier",
		agent.identity.courtship_pursue_speed_multiplier
	))

	var sprite_path: String = data.get("sprite_path", "")
	if sprite_path != "":
		var sprite_tex: Texture2D = load(sprite_path) as Texture2D
		if sprite_tex != null:
			agent.identity.sprite_texture = sprite_tex

	agent.global_position = Vector2(
		float(data.get("position_x", agent.global_position.x)),
		float(data.get("position_y", agent.global_position.y))
	)

	agent.move_speed = float(data.get("move_speed", agent.move_speed))
	agent.start_age = float(data.get("start_age", agent.start_age))
	agent.chemical_profile.from_dict(data.get("chemicals", {}))
	agent.chemical_profile.rates_from_dict(data.get("chemical_rates", {}))
	if agent.brain != null:
		agent.brain.from_dict(data.get("brain_weights", {}))
	agent._age_stage = int(data.get("age_stage", int(agent._age_stage))) as BaseAgent.AgeStage
	agent._age_timer = float(data.get("age_timer", agent._age_timer))
	agent.chemical_profile.set_libido_active(
		agent._age_stage == BaseAgent.AgeStage.ADULT
	)
	agent.memory.pending_restore = data.get("social_memory", [])

	var portrait_data: Dictionary = data.get("portrait", {})
	if not portrait_data.is_empty():
		var portrait: PortraitData = _deserialize_portrait(portrait_data)
		agent.identity.portrait = portrait
		var portrait_component: AgentPortrait = \
			agent.get_node_or_null("AgentPortrait") as AgentPortrait
		if portrait_component != null:
			portrait_component.apply(portrait)


# — Añadir este método nuevo a save_manager.gd:

## Tras cargar todos los agentes, fuerza la reconciliación de memoria social
## y bonded_partner sin depender de que el SocialSensor los vuelva a detectar.
func _reconcile_relationships(agents: Array[BaseAgent]) -> void:
	for agent: BaseAgent in agents:
		if agent.memory.pending_restore.is_empty():
			continue
		for entry: Dictionary in agent.memory.pending_restore:
			var match_agent: BaseAgent = _find_agent_by_name(agents, entry["name"])
			if match_agent == null or match_agent == agent:
				continue

			var target_id: int = match_agent.get_instance_id()
			if not agent.memory.has_agent(target_id):
				agent.memory.meet(match_agent)

			agent.memory.social_memory[target_id]["affinity"] = entry["affinity"]
			agent.memory.social_memory[target_id]["met_at_unix"] = entry.get(
				"met_at_unix", Time.get_unix_time_from_system()
			)
			var relationship: SocialMemory.Relationship = \
				int(entry["relationship"]) as SocialMemory.Relationship
			agent.memory.set_relationship(target_id, relationship)

			if relationship == SocialMemory.Relationship.PARTNER:
				agent.romance.bonded_partner = match_agent

		agent.memory.pending_restore.clear()


func _find_agent_by_name(agents: Array[BaseAgent], creature_name: String) -> BaseAgent:
	for agent: BaseAgent in agents:
		if agent.identity.creature_name == creature_name:
			return agent
	return null

func _serialize_portrait(portrait: PortraitData) -> Dictionary:
	if portrait == null:
		return {}
	var result: Dictionary = {}
	for layer_name: StringName in PortraitData.LAYER_NAMES:
		var layer: PortraitLayerData = portrait.get_layer(layer_name)
		var paths: Array = PortraitData.get_paths_for(layer_name)
		var variant_index: int = -1  # -1 = ninguna textura
		if layer.texture != null:
			# Buscar el índice del path que corresponde a esta textura
			for i: int in range(paths.size()):
				var tex: Texture2D = load(paths[i]) as Texture2D
				if tex == layer.texture:
					variant_index = i
					break
		result[str(layer_name)] = {
			"variant_index": variant_index,
			"color_r": layer.color.r,
			"color_g": layer.color.g,
			"color_b": layer.color.b,
			"color_a": layer.color.a,
			"offset_x": layer.offset.x,
			"offset_y": layer.offset.y,
			"visible": layer.visible,
		}
	return result

func _deserialize_portrait(data: Dictionary) -> PortraitData:
	if data.is_empty():
		return null
	var portrait := PortraitData.new()
	for layer_key: String in data:
		var layer_name := StringName(layer_key)
		var entry: Dictionary = data[layer_key]
		var layer: PortraitLayerData = portrait.get_layer(layer_name)

		var variant_index: int = int(entry.get("variant_index", -1))
		if variant_index >= 0:
			var paths: Array = PortraitData.get_paths_for(layer_name)
			if variant_index < paths.size():
				layer.texture = load(paths[variant_index]) as Texture2D

		layer.color = Color(
			entry.get("color_r", 1.0),
			entry.get("color_g", 1.0),
			entry.get("color_b", 1.0),
			entry.get("color_a", 1.0),
		)
		layer.offset  = Vector2(entry.get("offset_x", 0.0), entry.get("offset_y", 0.0))
		layer.visible = entry.get("visible", true)
	return portrait
