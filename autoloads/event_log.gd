# event_log.gd
# Singleton que centraliza el registro de eventos del mundo.
# Añadir en Project > Autoload como "EventLog".
#class_name EventLog
extends Node

signal entry_added(text: String, timestamp: String, category: StringName)
signal critical_event(text: String, category: StringName)

const MAX_ENTRIES: int = 200
const DEFAULT_CATEGORY: StringName = &"system"

var entries: Array[Dictionary] = []


## Registra un evento. `category` agrupa el historial (social, romance, system,
## debug) y `critical` emite además un aviso transitorio en la UI.
func push(
	message: String,
	category: StringName = DEFAULT_CATEGORY,
	critical: bool = false
) -> void:
	var timestamp: String = Time.get_time_string_from_system()
	entries.append({"text": message, "timestamp": timestamp, "category": category})
	if entries.size() > MAX_ENTRIES:
		entries.pop_front()
	entry_added.emit(message, timestamp, category)
	if critical:
		critical_event.emit(message, category)
	print("[%s] %s" % [timestamp, message])


func clear() -> void:
	entries.clear()
