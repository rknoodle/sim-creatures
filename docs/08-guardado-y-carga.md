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
  "format_version": 1,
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
      "body_scale_range": 1.0,
      "age_to_adult": 60.0,
      "identity_start_age": 60.0,
      "courtship_pursue_speed_multiplier": 1.6,
      "sprite_path": "res://_sprites/kri.png",
      "position_x": 0.0,
      "position_y": -72.0,
      "move_speed": 50.0,
      "start_age": 60.0,
      "chemicals": {
        "hunger": 12.3, "fatigue": 4.1, "loneliness": 30.0,
        "pain": 0.0, "libido": 55.2
      },
      "chemical_rates": {
        "hunger_rate": 1.0, "fatigue_rate": 0.8, "pain_rate": -0.3,
        "libido_rate": 0.4, "loneliness_isolated_rate": 0.9,
        "loneliness_accompanied_rate": -1.2
      },
      "brain_weights": {
        "eat":   { "hunger": 0.72, "fatigue": 0.0, "loneliness": 0.0, "pain": 0.0 },
        "sleep": { "hunger": 0.0, "fatigue": 0.6, "loneliness": 0.0, "pain": 0.1 },
        "wander":{ "hunger": 0.0, "fatigue": -0.1, "loneliness": 0.3, "pain": 0.0 }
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
      "is_spawned": false
    }
  ]
}
```

`relationship` es el entero del enum: `0 = STRANGER`, `1 = ACQUAINTANCE`,
`2 = FRIEND`, `3 = PARTNER`. `age_stage`: `0 = JUVENILE`, `1 = ADULT`.
`is_spawned` refleja `BaseAgent.is_runtime_spawned`: `false` para los agentes preset
de la escena (Kri/Noe) y `true` para los creados desde `SpawnPanel`.

## 4. Qué se guarda y qué no

**Se guarda por agente:**

- nombre, género, especie, `body_scale`, `body_scale_range`, `age_to_adult`;
- `identity.start_age`, `courtship_pursue_speed_multiplier` y `sprite_path`
  (`resource_path` de la textura);
- `move_speed` y `start_age` del `BaseAgent`;
- posición global;
- los cinco químicos y sus tasas (`chemical_rates`);
- los pesos de `BrainWeights` (`brain_weights`);
- etapa de edad y `age_timer`;
- memoria social (nombre, afinidad, relación y `met_at_unix`);
- retrato (variante, color, offset y visibilidad por capa);
- `is_spawned` (el valor real de `BaseAgent.is_runtime_spawned`).

**No se guarda:**

- texturas sin `resource_path` (generadas o embebidas): el sprite no se puede recargar;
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
  ├─ format_version = save.format_version (0 si falta)
  ├─ si format_version < 1 → _load_legacy_save()
  │     elimina todos los agentes actuales y recrea cada entrada desde la plantilla
  ├─ si no → _load_current_save()
  │     ├─ separa agents por is_spawned:
  │     │     preset_data  ← is_spawned == false
  │     │     spawned_data ← is_spawned == true
  │     ├─ elimina los agentes actuales que sean de runtime o
  │     │     preset cuyo nombre no esté en el save
  │     ├─ restaura cada preset sobre el agente de escena con el mismo nombre;
  │     │     si no existe, lo instancia desde base_agent_template.tscn
  │     │     (is_runtime_spawned = false)
  │     ├─ instancia cada entrada spawned desde base_agent_template.tscn
  │     │     (is_runtime_spawned = true)
  │     └─ por cada agente: _deserialize_agent() + reset_runtime_state()
  ├─ _reconcile_relationships(todos los agentes)
  ├─ emite game_loaded y registra en EventLog
  └─ true
```

- `_instantiate_agent()` (`save_manager.gd`) crea un `BaseAgent` desde
  `res://base_agent_template.tscn` con `IdentityData`, `ChemicalProfile` y
  `BrainWeights` nuevos.
- `BaseAgent.reset_runtime_state()` limpia objetivos, memoria social, romance y
  acompañamiento, y reinicia el wander en la posición cargada. Evita que un agente
  quede atascado en un estado (p. ej. `COURTING`) de la sesión anterior.
- `SocialMemory.clear()` no toca `pending_restore`; la reconciliación posterior sigue
  funcionando.
- Los `float` del JSON se convierten explícitamente a `int`/enum al deserializar
  (`gender`, `age_stage`, `relationship`, `variant_index`, `agent_count`).
- Cerebro y tasas se deserializan **mutando los recursos en sitio**
  (`agent.brain`, `agent.chemical_profile`): `ActionSelector` y `ChemicalMonitor`
  guardan sus referencias desde `_ready`.
- `BrainWeights.from_dict()` **superpone** los pesos guardados sobre los defaults: las
  celdas ausentes conservan su valor inicial (compatible con acciones o químicos nuevos).
- `BaseAgent.apply_identity_visuals()` reaplica sprite y escala corporal **solo en
  agentes instanciados por `_instantiate_agent()`**. Los preset de escena ya tienen la
  escala aplicada y repetirla duplicaría los radios de sensor/selección.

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

## 6. Limitaciones conocidas

Los fallos críticos de carga (ruta `agents/base_agent.tscn` inexistente, `is_spawned`
siempre `true`, duplicados) se corrigieron el **2026-12-10**, y la persistencia de
cerebro/tasas/velocidad/sprite se completó el mismo día. Quedan estas limitaciones:

1. **Estados y mundo no persistidos.** La máquina de estados, objetos (reservas),
   cortejo/pareja activos y criaturas eliminadas no se guardan. Al cargar, el estado
   transitorio se reinicia (`WANDERING`) y las relaciones se reconstruyen desde la
   memoria social.
2. **Saves legacy (sin `format_version`).** Se eliminan todas las criaturas actuales y
   se recrean desde la plantilla; como esos saves no contienen `brain_weights`,
   `chemical_rates` ni `sprite_path`, los agentes usan los defaults (Kri/Noe pierden
   sprite y cerebro en esa carga). Los saves nuevos sí los conservan.
3. **Emparejamiento por nombre.** Si dos criaturas comparten nombre, la reconciliación
   de relaciones y la restauración de presets es ambigua (limitación preexistente).
4. **Texturas sin `resource_path`.** Un sprite generado o embebido no tiene ruta de
   recurso y no se puede recargar; se guarda `sprite_path = ""` y queda el de la
   plantilla.
5. **`load_game` mezcla `await` con retorno `bool`.** El llamador
   (`PauseMenu._on_load_pressed`) debe usar `await`; cualquier otro llamador también.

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
