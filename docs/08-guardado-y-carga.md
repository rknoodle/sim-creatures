# Guardado y carga

Implementado en el autoload `SaveManager` (`autoloads/save_manager.gd`, 355 líneas).

## 1. Generalidades

- **Formato:** JSON legible (tabulado) en `user://saves/<slot_id>.json`.
- **Multi-slot:** cualquier cadena puede ser `slot_id`; el menú de pausa ofrece crear,
  cargar, sobrescribir y borrar.
- **Señales:**

| Señal | Cuándo |
|---|---|
| `game_saved(slot_id)` | Guardado correcto. |
| `game_loaded(slot_id)` | Carga correcta. |
| `save_deleted(slot_id)` | Slot eliminado. |
| `slots_refreshed` | Cambió la lista de slots. |

- **Tiempo de mundo:** `_world_time_elapsed` se incrementa con el delta de `_process` y se
  guarda en `world.time_elapsed`. (Se procesa en modo pausable; al pausar se detiene.)
- **Directorio:** `_ensure_save_dir()` crea `user://saves/` si no existe.

## 2. API pública

| Método | Descripción |
|---|---|
| `list_slots() -> Array[Dictionary]` | Lee metadatos de todos los `.json`, ordenados por `saved_at_unix` descendente. |
| `save_game(slot_id, display_name = "") -> bool` | Serializa la partida actual y escribe el slot. |
| `load_game(slot_id) -> bool` | Carga el slot (contiene `await`; el retorno real es una corrutina). |
| `delete_save(slot_id) -> bool` | Borra el `.json`. |
| `has_save(slot_id) -> bool` | Comprueba existencia. |
| `generate_new_slot_id() -> String` | `save_<unix timestamp>`. |

Metadatos que devuelve `list_slots()` por slot:
`slot_id`, `display_name`, `saved_at_readable`, `saved_at_unix`, `agent_count`.

## 3. Formato del archivo

```json
{
  "meta": {
    "display_name": "Partida 2026-12-10 16:30:00",
    "saved_at_unix": 1765405800.0,
    "saved_at_readable": "2026-12-10T16:30:00",
    "agent_count": 2
  },
  "world": {
    "time_elapsed": 42.5
  },
  "agents": [
    {
      "name": "Kri",
      "gender": 0,
      "species": "Human",
      "body_scale": 0.8,
      "age_to_adult": 60.0,
      "position_x": 0.0,
      "position_y": -72.0,
      "chemicals": {
        "hunger": 12.3, "fatigue": 4.1, "loneliness": 30.0,
        "pain": 0.0, "libido": 55.2
      },
      "age_stage": 1,
      "age_timer": 72.4,
      "social_memory": [
        {
          "name": "Noe",
          "affinity": 42.0,
          "relationship": 2,
          "met_at_unix": 1765404000.0
        }
      ],
      "portrait": {
        "head": { "variant_index": 1, "color_r": 1.0, "color_g": 0.87,
                  "color_b": 0.64, "color_a": 1.0,
                  "offset_x": 0.0, "offset_y": 0.0, "visible": true }
      },
      "is_spawned": true
    }
  ]
}
```

`relationship` es el entero del enum: `0 = STRANGER`, `1 = ACQUAINTANCE`,
`2 = FRIEND`, `3 = PARTNER`. `age_stage`: `0 = JUVENILE`, `1 = ADULT`.

## 4. Qué se guarda y qué no

**Se guarda por agente:**

- nombre, género, especie, `body_scale`, `age_to_adult`;
- posición global;
- los cinco químicos;
- etapa de edad y `age_timer`;
- memoria social (nombre, afinidad, relación y `met_at_unix`);
- retrato (variante, color, offset y visibilidad por capa);
- marca `is_spawned`.

**No se guarda:**

- los pesos de `BrainWeights` (el aprendizaje se pierde);
- las tasas químicas (`hunger_rate`, `fatigue_rate`, etc.);
- `move_speed`, `start_age`, `courtship_pursue_speed_multiplier`, `sprite_texture`;
- el estado de los objetos (reservas), el estado de la máquina de estados del agente,
  pareja/cortejo activos (solo se reconstruye `PARTNER` vía memoria);
- los flags `_libido_active` / `_is_isolated` (la líbido se recalcula desde la etapa);
- criaturas eliminadas ni objetos modificados;
- la hora real del guardado más allá de metadatos.

## 5. Algoritmo de carga (estado actual)

```
load_game(slot_id)
  ├─ lee y parsea el JSON; si falta o está corrupto → false
  ├─ _world_time_elapsed = world.time_elapsed
  ├─ separa agents por is_spawned:
  │     preset_data  ← is_spawned == false
  │     spawned_data ← is_spawned == true
  ├─ restaura preset_data sobre los agentes existentes, por orden
  │     count = min(existentes, preset_data)
  ├─ para cada spawned_data:
  │     agent_scene = load("res://agents/base_agent.tscn")   ← PROBLEMA
  │     instancia, crea resources nuevos, añade a current_scene,
  │     espera un frame y deserializa
  ├─ _reconcile_relationships(todos los agentes)
  ├─ emite game_loaded y registra en EventLog
  └─ true
```

### 5.1 Reconciliación de relaciones

`_deserialize_agent()` guarda la memoria social del archivo en
`agent.memory.pending_restore` (no la aplica directamente porque los `instance_id` cambian).

Después, `_reconcile_relationships(agents)`:

1. Para cada entrada de `pending_restore`, busca al agente **por nombre**.
2. Si no existe o es el mismo agente, la ignora.
3. Asegura `memory.meet(match_agent)`.
4. Aplica afinidad, `met_at_unix` y `relationship` con el nuevo `instance_id`.
5. Si la relación es `PARTNER`, asigna `romance.bonded_partner = match_agent`.
6. Limpia `pending_restore`.

Esto reconstruye parejas sin depender de que `SocialSensor` vuelva a detectar a los
agentes.

> `SocialMemory.try_restore_pending()` implementa una reconciliación alternativa por
> nombre, pero **no se llama** desde ningún sitio; la que se usa es la del `SaveManager`.

## 6. Problemas conocidos (importante)

El flujo de carga está **roto en el estado actual del repositorio**:

1. **Ruta de escena inexistente.**
   `save_manager.gd:124` hace `load("res://agents/base_agent.tscn")`, pero ese archivo no
   existe: la plantilla real es `res://base_agent_template.tscn` (raíz). `load()` devuelve
   `null` y `null.instantiate()` produce un error de ejecución al cargar cualquier slot que
   tenga agentes en `spawned_data`.

2. **Todo se serializa como `is_spawned: true`.**
   `_serialize_agent()` termina con `"is_spawned": true` de forma fija
   (`save_manager.gd:233`), incluso para los agentes preestablecidos de la escena. Por
   tanto `preset_data` siempre queda vacío y los agentes existentes **nunca** se
   deserializan; en su lugar se intenta instanciar escena nueva.

3. **No se eliminan los agentes actuales antes de cargar.**
   Si la carga llegara a instanciar, se duplicarían las criaturas respecto a las que ya
   están en la escena.

4. **`load_game` mezcla `await` con retorno `bool`.**
   La función solo se comporta como corrutina cuando recorre el camino de `spawned_data`;
   el llamador (`PauseMenu._on_load_pressed`) hace `await`, lo cual es correcto, pero
   cualquier otro llamador debe recordarlo.

5. **Serialización incompleta.**
   Cerebro, tasas químicas, velocidad y flags de estado no se conservan, así que una
   partida “cargada” no reproduce exactamente la simulación guardada.

### Correcciones sugeridas (sin implementar)

- Cambiar la ruta a `res://base_agent_template.tscn` (o crear `agents/base_agent.tscn`).
- Marcar `is_spawned` con un flag real: los agentes de la escena principal deberían ser
  `false`, y `SpawnPanel`/`SaveManager` deberían marcar `true` a los creados en runtime
  (por ejemplo con un `@export var is_runtime_spawned` en `BaseAgent`).
- En `load_game`, eliminar o reciclar los agentes actuales antes de reconstruir.
- Guardar `brain.weights`, tasas químicas y `move_speed` si se quiere persistencia fiel.
- Añadir versión al formato (`"format_version": 1`) para futuras migraciones.

## 7. Retratos en el guardado

`_serialize_portrait()` recorre `PortraitData.LAYER_NAMES` y, por capa:

- busca el índice de la textura dentro de `PortraitData.get_paths_for(layer)`
  (`variant_index`, −1 si no hay textura o no está en las carpetas escaneadas);
- guarda RGBA de `color`, `offset` y `visible`.

`_deserialize_portrait()` reconstruye el `PortraitData` cargando la textura por índice y
aplicándolo al `AgentPortrait`. Ver limitaciones en
[Retratos §4](07-retratos.md#4-guardado-y-carga-de-retratos).

## 8. Integración con la UI

- `PauseMenu` escucha `slots_refreshed` y reconstruye la lista de slots.
- “Guardar como nueva partida” usa `generate_new_slot_id()` y un nombre legible con
  `Time.get_datetime_string_from_system()` (reemplaza `T` por espacio).
- La carga exitosa cierra el menú (y, por tanto, despausa).
- El guardado y la carga registran un evento en el historial (`EventLog.push`).
