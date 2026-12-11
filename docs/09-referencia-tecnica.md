# Referencia técnica

Catálogo de clases, señales, propiedades y convenciones globales. Los nombres de archivo
son relativos a la raíz del repositorio.

## 1. Convenciones globales

### 1.1 Grupos de nodos

| Grupo | Nodos | Uso |
|---|---|---|
| `"agents"` | Todos los `BaseAgent` | Búsqueda de criaturas (selector, cámara, guardado, UI). |
| `"world"` | `main_world.gd` | Recepción de `on_mating_ready()` vía `call_group`. |
| `"main_camera"` | `FreeCamera` | `ZoomIndicator`, registro en `AgentDragger`. |

### 1.2 Capas de física 2D

| Capa | Nombre en `project.godot` | Uso real |
|---|---|---|
| 1 | `world` | Cuerpos físicos de agentes y paredes (`CharacterBody2D`/`StaticBody2D` usan defaults). |
| 2 | `agents ` | `SocialSensor` y `SelectionComponent` (ambos `Area2D`). |

### 1.3 Entradas

No hay `InputMap`; se usan `keycode` directos: `F1` (debug), `F2` (lista), `Esc` (pausa).
Ratón: ver [UI y controles §1](06-ui-y-controles.md#1-controles).

### 1.4 Autoloads

`ObjectRegistry`, `EventBus`, `EventLog`, `SaveManager`, `AgentDragger` (en ese orden).

---

## 2. Agentes (`agents/`)

### 2.1 `BaseAgent` — `agents/base_agent.gd`

`class_name BaseAgent extends CharacterBody2D`

**Señales:** `hunger_critical(level)`, `fatigue_critical(level)`,
`loneliness_critical(level)`, `pain_critical(level)`, `libido_critical(level)` *(sin uso)*,
`chemical_normalized(chem_name)`, `arrived_at_object(object)`,
`action_learned(action, chemical, reward)`, `became_adult`.

**Enums:** `AgentState { WANDERING, NAVIGATING_TO_OBJECT, INTERACTING, COURTING,
COURTING_ACTIVE, MATING, SOCIALIZING }`; `AgeStage { JUVENILE, ADULT }`.

**Exports:** `move_speed: float = 80.0`, `chemical_profile: ChemicalProfile`,
`brain: BrainWeights`, `identity: IdentityData`, `start_age: float = 0.0`,
`is_runtime_spawned: bool = false` (true para criaturas creadas desde `SpawnPanel`).

**Accesores:** `memory`, `romance`, `companion` (solo lectura).

**Estado relevante:** `_state`, `_age_stage`, `_age_timer`, `_social_target`,
`_courtship_target`, `_current_target`, `_current_action`.

**Métodos funcionales:**

| Método | Descripción |
|---|---|
| `_physics_process(delta)` | Ciclo principal: edad, químicos, monitor, supervivencia y estado. |
| `_tick_age(delta)` | Transición a adulto y activación de líbido. |
| `_setup_identity()` | Genera identidad y aplica sprite/escala/edad inicial. |
| `_apply_body_scale()` | Escala el nodo y los radios de sensor/selección. |
| `_apply_wander_movement()` / `_apply_navigation_movement()` | Movimiento por estado. |
| `_on_nav_velocity_computed(safe_velocity)` | Aplica la velocidad evasiva y `move_and_slide()`. |
| `_on_navigation_finished()` | Llegada a objeto, acompañamiento o vuelta a deambular. |
| `_begin_interaction(target)` | Snapshot + `request_interaction`. |
| `_on_action_chosen(action, target)` | Inicia navegación/interacción. |
| `_on_social_target_chosen(target)` | Inicia socialización. |
| `_apply_socializing_movement()` | Acercamiento, alivio y afinidad mutua. |
| `_on_courtship_target_chosen(target)` | Inicia cortejo y negocia rol. |
| `_apply_courting_movement()` / `_apply_courting_active()` | Persecución/espera y timer. |
| `_on_courtship_resolved(target)` | Fin de cortejo. |
| `_on_mating_triggered()` / `_apply_mating_movement()` / `_on_mating_finished(a,b)` | Apareamiento. |
| `_check_survival_interruption()` / `_cancel_social_state()` | Interrupción por hambre/cansancio. |
| `_return_to_wander()` | Vuelve a `WANDERING` y arranca el deambular. |
| `reset_runtime_state()` | Limpia objetivos, memoria social, romance y acompañamiento tras cargar; reinicia el wander. |
| `apply_identity_visuals()` | Reaplica sprite y escala corporal en agentes recién instanciados. |
| `_validate_setup()` | Asserts de configuración. |

### 2.2 `SocialMemory` — `agents/social_memory.gd`

`class_name SocialMemory extends Node`

**Enum:** `Relationship { STRANGER, ACQUAINTANCE, FRIEND, PARTNER }`.

**Constantes:** `AFFINITY_MIN = -100`, `AFFINITY_MAX = 100`, `AFFINITY_BASE = 0`,
`FRIEND_THRESHOLD = 40`, `ACQUAINTANCE_THRESHOLD = 10`.

**Exports:** `affinity_gain_cooldown = 30.0`, `affinity_gain_per_contact = 2.0`.

**Señales:** `affinity_changed(agent_id, new_affinity)`, `new_agent_met(agent_id, name)`,
`relationship_changed(agent_id, new_relationship)`.

**Métodos:** `initialize_for(agent)`, `meet(agent) -> bool`, `adjust_affinity(id, delta)`,
`adjust_affinity_direct(id, delta)`, `get_affinity(id)`, `get_relationship(id)`,
`set_relationship(id, rel)`, `get_partner_id()`, `get_most_affine_id()`, `get_entry(id)`,
`has_agent(id)`, `start_affinity_cooldown(id)`, `get_acquaintance_time(id)`,
`clear()` (vacía memoria y cooldowns, conserva `pending_restore`),
`try_restore_pending(agent)` *(sin uso)*.

**Datos:** `social_memory: Dictionary`, `pending_restore: Array`.

### 2.3 `SocialSensor` — `agents/social_sensor.gd`

`class_name SocialSensor extends Area2D`

**Exports:** `detection_radius = 120.0` (escena: 300), `isolation_grace_period = 4.0`.

**Métodos:** `initialize(memory, romance)`.

Comportamiento: detecta `Area2D` de otros agentes (capa 2), registra conocidos y marca
aislamiento; solo `PARTNER` cuenta como compañía.

### 2.4 `RomanceController` — `agents/romance_controller.gd`

`class_name RomanceController extends Node`

**Señales:** `courtship_attempt_started(target)` *(sin emitir)*, `courtship_succeeded(target)`,
`courtship_failed(target)`, `mating_pleasure(a, b)`, `mating_ready(a, b)`,
`partner_found(partner)` *(sin emitir)*, `partner_lost` *(sin emitir)*,
`bonding_completed(partner)`.

**Exports:** `libido_courtship_threshold = 50`, `libido_mating_threshold = 80`,
`courtship_duration = 5` (escena: 2), `courtship_success_chance = 0.5`,
`affinity_on_success = 15`, `affinity_on_failure = -10`, `bonding_radius = 40`
(escena: 70), `bonding_time_required = 8`, `bonding_affinity_rate = 5` *(sin uso)*,
`bonding_relief_rate = 3` *(sin uso)*, `minimum_acquaintance_time = 25`,
`reproduction_health_threshold = 30`, `base_reproduction_chance = 0.35`.

**Variables:** `bonded_partner`, `is_courting`, `current_partner`, `is_bonding`,
`is_pursuer`, `_courtship_timer`, `_bonding_timer`.

**Métodos:** `initialize(memory)`, `try_begin_courtship() -> bool`,
`try_begin_mating() -> bool`, `end_courtship()`, `end_bonding()`,
`has_eligible_courtship_candidate() -> bool`, `has_eligible_mating_partner() -> bool`,
`start_courtship_timer()`, `reset_state()`, `_find_best_courtship_candidate() -> BaseAgent`.

### 2.5 `CompanionController` — `agents/companion_controller.gd`

`class_name CompanionController extends Node`

**Señales:** `companion_assist_requested(initiator, target_object)`,
`companion_assist_started(partner)`, `companion_assist_ended`.

**Exports:** `max_partner_distance = 250.0`, `own_urgency_override = 80.0`,
`partner_action_threshold = 70.0`.

**Variables:** `is_assisting`, `_assist_target_object`.

**Métodos:** `notify_action_started(target_object, chemical)`,
`on_arrived_at_assist_target()`, `reset_state()`.

### 2.6 `SelectionComponent` — `agents/selection_component.gd`

`class_name SelectionComponent extends Area2D`

**Exports:** `indicator_radius = 18.0`, `indicator_color = Color(1,1,1,0.60)`.
El indicador se dibuja con `z_index = 15` (por encima del sprite) y se activa/desactiva
con `EventBus.creature_selected` / `creature_deselected`.

**Métodos:** `set_selected(selected)`, `update_radius(new_radius)`.

Emite `EventBus.creature_selected` con el padre al hacer clic izquierdo.

### 2.7 `AgentParticles` — `agents/agent_particles.gd`

`class_name AgentParticles extends Node2D`

**Exports:** `config_eat`, `config_sleep`, `config_mating`, `config_courtship`,
`config_socialize` (todos `ParticleConfig`).

**Métodos:** `emit(config)`, `emit_eat()`, `emit_sleep()`, `emit_mating()`,
`emit_courtship()`, `emit_socialize()`.

### 2.8 `ParticleEmitter` — `agents/particle_emitter.gd`

`class_name ParticleEmitter extends Node2D`

**Método:** `setup(config: ParticleConfig, direction: Vector2, speed: float)`.
Se autodestruye al cumplir `lifetime`; soporta modos emoji, textura y punto de color.

### 2.9 `AgentPortrait` — `agents/agent_portrait.gd`

`class_name AgentPortrait extends Node`

**Export:** `target_display_size = 57.0`.

**Métodos:** `apply(data: PortraitData)`, `refresh_layer(layer_name)`.

### 2.10 `AgentDragger` — `agents/agent_dragger.gd` (autoload)

`extends Node` (sin `class_name`).

**Métodos:** `register_camera(camera)`, `try_grab_at(screen_pos)`,
`drag_to(world_pos)`, `release()`.


## 3. Componentes (`components/`)

### 3.1 `WanderController` — `components/wander_controller.gd`

`class_name WanderController extends Node`

**Señales:** `destination_reached`, `new_destination_set(target)`.
**Exports:** `wander_radius = 200.0`, `min_wait_time = 1.5`, `max_wait_time = 4.0`,
`arrival_distance = 8.0`.
**Estado:** `current_destination`, `_origin`, `_is_active`.
**Métodos:** `start(origin)`, `stop()`, `update(agent_position)`.

### 3.2 `ChemicalMonitor` — `components/chemical_monitor.gd`

`class_name ChemicalMonitor extends Node`

**Señales:** `hunger_critical(level)`, `fatigue_critical(level)`,
`loneliness_critical(level)`, `pain_critical(level)`,
`chemical_normalized(chemical_name)`.
**Exports:** `profile: ChemicalProfile`, `critical_threshold = 80.0`,
`normal_threshold = 60.0`.
**Método:** `evaluate()`.

---

## 4. Recursos y lógica (`resources/`)

### 4.1 `ChemicalProfile` — `resources/chemical_profile.gd`

`class_name ChemicalProfile extends Resource`

**Exports:** `hunger`, `fatigue`, `loneliness`, `pain`, `libido` (todos 0–100) y tasas
`hunger_rate = 1.0`, `fatigue_rate = 0.8`, `pain_rate = -0.3`, `libido_rate = 0.4`,
`loneliness_isolated_rate = 0.9`, `loneliness_accompanied_rate = -1.2`.

**Constantes:** `MIN_VALUE = 0`, `MAX_VALUE = 100`.

**Métodos:** `tick(delta)`, `set_libido_active(active)`, `set_isolated(isolated)`,
`get_level(name)`, `set_level(name, value)`, `to_dict()`, `from_dict(data)`,
`rates_to_dict()`, `rates_from_dict(data)`.

### 4.2 `BrainWeights` — `resources/brain_weights.gd`

`class_name BrainWeights extends Resource`

**Export:** `weights: Dictionary` (acciones × químicos; ver valores iniciales en
[Decisión y aprendizaje](03-decision-y-aprendizaje.md#4-brainweights)).
**Constantes:** `WEIGHT_MIN = -1`, `WEIGHT_MAX = 1`, `LEARNING_RATE = 0.08`.
**Métodos:** `get_weight(action, chemical)`, `adjust(action, chemical, delta_reward)`,
`score_action(action, profile)`, `get_best_action(profile)`, `to_dict()`,
`from_dict(data)` (superpone los pesos guardados sobre los defaults).

### 4.3 `ActionSelector` — `resources/action_selector.gd`

`class_name ActionSelector extends Node`

**Señales:** `action_chosen(action, target)`, `no_action_available(action)`,
`social_target_chosen(target)`, `courtship_target_chosen(target)`, `mating_triggered`.

**Exports:** `evaluation_interval = 2.5`, `activation_threshold = 0.2`,
`loneliness_social_threshold = 60.0`, `survival_fatigue_threshold = 65.0`,
`survival_hunger_threshold = 65.0`.

**Constante:** `ACTION_TO_CHEMICAL` (`eat→hunger`, `sleep→fatigue`, `wander→loneliness`).

**Métodos:** `initialize(brain, profile)`, `evaluate_now()`.

### 4.4 `ReinforcementSystem` — `resources/reinforcement_system.gd`

`class_name ReinforcementSystem extends Node`

**Señales:** `reward_applied(action, chemical, delta)`,
`penalty_applied(action, chemical, delta)`.
**Export:** `relief_threshold = 5.0`.
**Métodos:** `initialize(brain)`, `record_before(action, profile)`,
`evaluate_after(profile)`.

### 4.5 `ActionSnapshot` — `resources/action_snapshot.gd`

`class_name ActionSnapshot extends RefCounted`

**Variables:** `action_name`, `chemical_before`, `timestamp`.
**Métodos:** `capture(action, profile)`, `compute_deltas(profile)`.

### 4.6 `IdentityData` — `resources/identity_data.gd`

`class_name IdentityData extends Resource`

**Enum:** `Gender { MALE, FEMALE }`.
**Exports:** `sprite_texture`, `body_scale`, `body_scale_range`, `portrait`,
`creature_name`, `gender`, `species = "Human"`, `start_age`, `age_to_adult = 60.0`,
`courtship_pursue_speed_multiplier = 1.6`.
**Constantes:** `NAME_PREFIXES` (16), `NAME_SUFFIXES` (16).
**Métodos:** `generate_random()`, `gender_label()`, `display()`.

### 4.7 `InteractionDefinition` — `resources/interaction_definition.gd`

`class_name InteractionDefinition extends Resource`

**Exports:** `interaction_name = &"interact"`, `duration_seconds = 2.0`,
`hunger_change`, `fatigue_change`, `loneliness_change`, `pain_change`.
**Métodos:** `apply_to(profile)`, `get_relief_for(chemical)`.

### 4.8 `ParticleConfig` — `resources/particle_config.gd`

`class_name ParticleConfig extends Resource`

**Enum:** `ParticleMode { EMOJI, TEXTURE, COLOR_DOT }`.
**Exports:** `mode`, `emoji_text`, `emoji_font_size`, `texture`, `dot_color`, `dot_radius`,
`amount`, `particle_scale`, `lifetime`, `speed_min`, `speed_max`, `spread_angle`,
`gravity`, `fade_out`, `spawn_offset`.

### 4.9 `PortraitData` — `resources/portrait_data.gd`

`class_name PortraitData extends Resource`

**Constantes:** `LAYER_NAMES` (10), `LAYER_LABELS`, `BASE_PATH = "res://assets/portrait/"`.
**Estático:** `layer_paths: Dictionary`.
**Export:** `layers: Dictionary`.
**Métodos:** `get_layer(name)`, `duplicate_portrait()`, estáticos
`get_paths_for(layer)` y `_initialize_layer_paths()`.

### 4.10 `PortraitLayerData` — `resources/portrait_layer_data.gd`

`class_name PortraitLayerData extends Resource`

**Exports:** `texture`, `color`, `offset`, `visible`.
**Método:** `duplicate_layer()`.

---

## 5. Mundo y objetos (`world/`, `objects/`)

### 5.1 `Boundary` — `world/boundary.gd`

`class_name Boundary extends Node2D`

**Exports:** `width = 1280`, `height = 720`, `wall_thickness = 20`, `floor_texture`.

### 5.2 `FreeCamera` — `world/free_camera.gd`

`class_name FreeCamera extends Camera2D`

**Señal:** `zoom_changed(percent)`.
**Exports:** `zoom_step = 0.1`, `min_zoom = 0.3`, `max_zoom = 3.0`,
`drag_threshold = 6.0` *(sin uso)*, `hold_threshold = 0.18`.
**Métodos:** `screen_to_world(screen_pos)`.

### 5.3 `SmartObject` — `objects/smart_object.gd`

`class_name SmartObject extends Area2D`

**Señales:** `interaction_started(agent)`, `interaction_completed(agent)`,
`interaction_cancelled(agent)`.
**Exports:** `object_label = "Objeto"`, `interaction: InteractionDefinition`,
`is_enabled = true`.
**Métodos:** `get_target_chemicals()`, `is_available()`, `request_interaction(agent) -> bool`,
`cancel_interaction(agent)`.

### 5.4 `FoodBowl` — `objects/food_bowl.gd`

`class_name FoodBowl extends SmartObject`; feedback visual de uso.

---

## 6. Autoloads (`autoloads/`)

### 6.1 `EventBus` — `autoloads/event_bus.gd`

Señales: `creature_selected(creature)`, `creature_deselected`.

### 6.2 `EventLog` — `autoloads/event_log.gd`

`MAX_ENTRIES = 200`; `DEFAULT_CATEGORY = &"system"`; `entries: Array[Dictionary]` con
`text`, `timestamp` y `category`. Señales: `entry_added(text, timestamp, category)` y
`critical_event(text, category)`. Método
`push(message, category = DEFAULT_CATEGORY, critical = false)`; `critical` emite además el
aviso transitorio. También imprime en consola. Categorías: `social`, `romance`, `system`,
`debug`.

### 6.3 `ObjectRegistry` — `autoloads/object_registry.gd`

Métodos: `register(object)`, `unregister(object)`,
`find_nearest(chemical, from_position) -> SmartObject`.

### 6.4 `SaveManager` — `autoloads/save_manager.gd`

Ver [Guardado y carga](08-guardado-y-carga.md). Señales: `game_saved`, `game_loaded`,
`save_deleted`, `slots_refreshed`. Constantes: `SAVE_DIR = "user://saves/"`,
`AGENT_TEMPLATE_PATH = "res://base_agent_template.tscn"`, `SAVE_FORMAT_VERSION = 1`.

---

## 7. UI (`ui/`)

### 7.1 `CreatureInspector` — `ui/creature_inspector.gd`

`class_name CreatureInspector extends PanelContainer`; se suscribe a `EventBus`; refresca
cada frame. Sin señales propias.

### 7.2 `DebugPanel` — `ui/debug_panel.gd`

`class_name DebugPanel extends PanelContainer`; F1; secciones desplegables (identidad,
movimiento, niveles, tasas, cerebro, retrato, relaciones), acciones rápidas y refresco de
solo lectura cada ~0,25 s (cabecera y edad).

### 7.3 `EventLogPanel` — `ui/event_log_panel.gd`

`class_name EventLogPanel extends PanelContainer`; historial con filtros por categoría
(Todo/Social/Romance/Sistema/Debug), colores por categoría y plegado; botones que crean
`DebugPanel`, `SpawnPanel`, `CreatureListPanel` y `ToastLayer`.

### 7.4 `CreatureListPanel` — `ui/creature_list_panel.gd`

`class_name CreatureListPanel extends PanelContainer`; F2; seleccionar/eliminar criaturas.

### 7.5 `SpawnPanel` — `ui/spawn_panel.gd`

`class_name SpawnPanel extends PanelContainer`

**Exports:** `agent_scene: PackedScene`, `spawn_area_min = (-560,-310)`,
`spawn_area_max = (640,330)`. Se registra en el grupo `spawn_panel` y es instancia única
de la escena.

### 7.6 `PauseMenu` — `ui/pause_menu.gd`

`class_name PauseMenu extends CanvasLayer`; Esc; slots de guardado; sección plegable de
controles; reanudar/salir.

### 7.7 `EventLogAnchor` — `ui/event_log_anchor.gd`

`class_name EventLogAnchor extends MarginContainer` (ancla abajo-izquierda).

### 7.8 `ZoomIndicator` — `ui/zoom_indicator.gd`

`class_name ZoomIndicator extends Label`; muestra el zoom de la cámara principal.

### 7.9 Retratos (`ui/portrait/`)

| Clase | Extiende | Rol |
|---|---|---|
| `PortraitEditor` | `PanelContainer` | Editor de capas; señal `portrait_changed(data)`; `load_portrait(data)`, `get_portrait_data()`. |
| `PortraitRenderer` | `Node2D` | Pila de `Sprite2D`; `apply_portrait(data)`, `refresh()`, `refresh_layer(name)`. |
| `PortraitViewport` | `SubViewport` | 512×512 transparente, render bajo demanda (`UPDATE_ONCE`); `apply_portrait(data)`, `refresh_layer(name)`. |

### 7.10 `UiStyle` — `ui/ui_style.gd`

`class_name UiStyle extends RefCounted` (solo constantes y métodos estáticos).

**Tokens:** colores (`BG_PANEL`, `BG_PANEL_DEBUG`, `BG_PANEL_PAUSE`, `BG_ROW`,
`BG_ROW_ACTIVE`, `BG_TRACK`, `BORDER`, `SEPARATOR`, `TEXT_TITLE`, `TEXT_PRIMARY`,
`TEXT_MUTED`, `TEXT_DIM`, `SUCCESS`, `ERROR`, `WARNING`, `CRITICAL`, `ACCENT`,
`DEBUG_ACCENT`, `SPAWN_ACCENT`, `LIST_ACCENT`, `PORTRAIT_ACCENT`, `PAIN`,
`GENDER_MALE`, `GENDER_FEMALE`, `PARTNER`, `CATEGORY_SOCIAL`, `CATEGORY_ROMANCE`,
`CATEGORY_SYSTEM`, `CATEGORY_DEBUG`, `CATEGORY_COLORS`, `CATEGORY_LABELS`); tipografía
(`FONT_TITLE`, `FONT_BODY`,
`FONT_BODY_SMALL`, `FONT_SMALL`, `FONT_TINY`); medidas de panel, fila y botón.

**Métodos:** `panel_style()`, `apply_panel()`, `row_style()`, `apply_margins()`,
`separator()`, `title_label()`, `section_label()`, `body_label()`, `header()`,
`style_button()`, `button()`, `primary_button()`, `icon_button()`, `close_button()`,
`toggle_button()`, `show_status()`.

### 7.11 `ConfirmDialog` — `ui/confirm_dialog.gd`

`class_name ConfirmDialog extends CanvasLayer` (capa 110, `PROCESS_MODE_ALWAYS`).

**Señales:** `confirmed`, `canceled`.

**Propiedades:** `title_text`, `message_text`, `confirm_text`, `cancel_text`, `danger`.

**Estático:** `ask(host, title, message, confirm_label = "Aceptar", is_danger = false)`
crea y añade el modal. Esc lo cancela mediante `_input` y marca el evento como manejado.

### 7.12 `ToastLayer` — `ui/toast_layer.gd`

`class_name ToastLayer extends CanvasLayer` (capa 105, `PROCESS_MODE_ALWAYS`); muestra
avisos transitorios de eventos críticos arriba al centro (~4 s, máximo 4 a la vez).
Escucha `EventLog.critical_event`.

---

## 8. Escenas y recursos versionados

| Archivo | Tipo | Rol |
|---|---|---|
| `main_world.tscn` | escena | Mundo principal (UID `dvcwaanl2t03p`). |
| `base_agent_template.tscn` | escena | Plantilla de criatura (UID `bbiml8m864f21`). |
| `portrait_viewport.tscn` | escena | SubViewport + renderer (UID `4b2s3jio05em`). |
| `resources/interaction_food.tres` | `InteractionDefinition` | Comer: 3 s, hambre −60, fatiga +5. |
| `resources/interaction_sleep.tres` | `InteractionDefinition` | Dormir: 5 s, fatiga −70, soledad +5. |
| `icon.svg` | textura | Icono del proyecto. |

Recursos **no versionados** (en `.gitignore`): `_resources/*.tres`, `_sprites/*` y las
imágenes de `assets/portrait/`.

---

## 9. Inventario de archivos

| Archivo | Líneas | `class_name` |
|---|---:|---|
| `ui/debug_panel.gd` | 715 | `DebugPanel` |
| `ui/creature_inspector.gd` | 558 | `CreatureInspector` |
| `agents/base_agent.gd` | 636 | `BaseAgent` |
| `ui/portrait/portrait_editor.gd` | 427 | `PortraitEditor` |
| `ui/spawn_panel.gd` | 383 | `SpawnPanel` |
| `ui/ui_style.gd` | 254 | `UiStyle` |
| `autoloads/save_manager.gd` | 471 | — |
| `agents/romance_controller.gd` | 326 | `RomanceController` |
| `ui/pause_menu.gd` | 224 | `PauseMenu` |
| `ui/creature_list_panel.gd` | 183 | `CreatureListPanel` |
| `ui/confirm_dialog.gd` | 105 | `ConfirmDialog` |
| `ui/toast_layer.gd` | 71 | `ToastLayer` |
| `agents/social_memory.gd` | 182 | `SocialMemory` |
| `main_world.tscn` | 152 | — |
| `ui/event_log_panel.gd` | 159 | `EventLogPanel` |
| `agents/companion_controller.gd` | 152 | `CompanionController` |
| `resources/action_selector.gd` | 139 | `ActionSelector` |
| `agents/agent_particles.gd` | 136 | `AgentParticles` |
| `base_agent_template.tscn` | 128 | — |
| `world/free_camera.gd` | 124 | `FreeCamera` |
| `resources/portrait_data.gd` | 107 | `PortraitData` |
| `agents/social_sensor.gd` | 94 | `SocialSensor` |
| `objects/smart_object.gd` | 89 | `SmartObject` |
| `resources/chemical_profile.gd` | 112 | `ChemicalProfile` |
| `resources/brain_weights.gd` | 107 | `BrainWeights` |
| `agents/selection_component.gd` | 73 | `SelectionComponent` |
| `agents/particle_emitter.gd` | 71 | `ParticleEmitter` |
| `world/boundary.gd` | 66 | `Boundary` |
| `ui/portrait/portrait_renderer.gd` | 61 | `PortraitRenderer` |
| `agents/agent_portrait.gd` | 62 | `AgentPortrait` |
| `resources/identity_data.gd` | 57 | `IdentityData` |
| `components/wander_controller.gd` | 63 | `WanderController` |
| `components/chemical_monitor.gd` | 54 | `ChemicalMonitor` |
| `autoloads/object_registry.gd` | 53 | — |
| `agents/agent_dragger.gd` | 51 | — |
| `resources/reinforcement_system.gd` | 48 | `ReinforcementSystem` |
| `resources/interaction_definition.gd` | 36 | `InteractionDefinition` |
| `main_world.gd` | 36 | — |
| `resources/action_snapshot.gd` | 31 | `ActionSnapshot` |
| `resources/particle_config.gd` | 30 | `ParticleConfig` |
| `ui/portrait/portrait_viewport.gd` | 27 | `PortraitViewport` |
| `ui/event_log_anchor.gd` | 17 | `EventLogAnchor` |
| `resources/portrait_layer_data.gd` | 18 | `PortraitLayerData` |
| `objects/food_bowl.gd` | 19 | `FoodBowl` |
| `ui/zoom_indicator.gd` | 20 | `ZoomIndicator` |
| `autoloads/event_log.gd` | 24 | — |
| `autoloads/event_bus.gd` | 8 | — |
