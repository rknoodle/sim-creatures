# Agentes: `BaseAgent` y sus componentes

Archivo principal: `agents/base_agent.gd` (598 líneas).
Escena plantilla: `base_agent_template.tscn`.

## 1. Responsabilidad

`BaseAgent` es un `CharacterBody2D` que representa a una criatura. Concentra el estado de
alto nivel (edad, máquina de estados, objetivos actuales) y delega el resto en nodos hijos:

| Nodo hijo | Script | Responsabilidad |
|---|---|---|
| `WanderController` | `components/wander_controller.gd` | Destinos aleatorios y pausas. |
| `ChemicalMonitor` | `components/chemical_monitor.gd` | Emite señales al cruzar umbrales. |
| `ActionSelector` | `resources/action_selector.gd` | Decide la acción por prioridades. |
| `ReinforcementSystem` | `resources/reinforcement_system.gd` | Aprende de cada interacción. |
| `NavigationAgent2D` | (nodo nativo) | Pathfinding con evitación. |
| `SocialMemory` | `agents/social_memory.gd` | Afinidad, relaciones y cooldowns. |
| `RomanceController` | `agents/romance_controller.gd` | Cortejo, pareja y apareamiento. |
| `SocialSensor` | `agents/social_sensor.gd` | Detecta agentes cercanos (Area2D). |
| `CompanionController` | `agents/companion_controller.gd` | Acompañamiento entre parejas. |
| `SelectionComponent` | `agents/selection_component.gd` | Clic y aro de selección. |
| `AgentParticles` | `agents/agent_particles.gd` | Emojis de comer/dormir/cortejo/etc. |
| `AgentPortrait` | `agents/agent_portrait.gd` | Retrato compuesto → textura del `Sprite2D`. |

Accesores públicos: `memory`, `romance`, `companion` (propiedades de solo lectura que
devuelven los nodos hijos).

## 2. Señales

| Señal | Parámetros | Cuándo se emite |
|---|---|---|
| `hunger_critical` | `level: float` | `ChemicalMonitor` detecta hambre ≥ 80. |
| `fatigue_critical` | `level` | Cansancio ≥ 80. |
| `loneliness_critical` | `level` | Soledad ≥ 80. |
| `pain_critical` | `level` | Dolor ≥ 80. |
| `libido_critical` | `level` | **Declarada pero nunca emitida** (no hay monitor de líbido). |
| `chemical_normalized` | `chem_name: StringName` | El químico baja de 60 tras estar crítico. |
| `arrived_at_object` | `object: SmartObject` | El agente llega a un objeto objetivo. |
| `action_learned` | `action, chemical, reward` | `ReinforcementSystem` aplica una recompensa. |
| `became_adult` | — | Se alcanza `age_to_adult`; también reevalúa el selector. |

Las señales de umbral se reemiten desde `ChemicalMonitor`; `libido_critical` no tiene
origen y puede considerarse residuo.

## 3. Enums

```gdscript
enum AgentState {
    WANDERING,            # deambulando
    NAVIGATING_TO_OBJECT, # yendo a un SmartObject
    INTERACTING,          # usando un objeto (timer)
    COURTING,             # navegando hacia un amigo para cortejar
    COURTING_ACTIVE,      # en radio, ejecutando el timer de cortejo
    MATING,               # apareándose con la pareja vinculada
    SOCIALIZING,          # yendo a socializar con otro agente
}

enum AgeStage { JUVENILE, ADULT }
```

## 4. Propiedades exportadas

| Propiedad | Tipo | Default | Uso |
|---|---|---|---|
| `move_speed` | `float` | 80 | Velocidad base (px/s); la plantilla usa 50. |
| `chemical_profile` | `ChemicalProfile` | — | Estado fisiológico (obligatorio). |
| `brain` | `BrainWeights` | — | Pesos del cerebro (obligatorio). |
| `identity` | `IdentityData` | — | Nombre, género, especie, edad, sprite/retrato. |
| `start_age` | `float` | 0 | Edad inicial en segundos (además de `identity.start_age`). |
| `is_runtime_spawned` | `bool` | false | `true` si se creó desde `SpawnPanel`; `false` para los preset de la escena. Lo usa `SaveManager`. |

Los asserts de `_validate_setup()` (base_agent.gd:346) exigen todos los nodos hijos,
`chemical_profile`, `brain`, `Sprite2D` y `AgentParticles`; `identity` se genera si falta.

## 5. Inicialización (`_ready`, base_agent.gd:73)

1. `_age_timer = start_age`; añade el nodo al grupo `"agents"`.
2. `_setup_identity()`: crea `IdentityData` si falta, genera nombre aleatorio si está
   vacío, aplica `sprite_texture` al `Sprite2D` y `body_scale` al nodo raíz, y ajusta la
   edad inicial desde `identity.start_age` (si supera `age_to_adult`, nace adulto y con
   líbido activa).
3. Valida la configuración con asserts.
4. Inyecta dependencias: `_monitor.profile`, `_selector.initialize(brain, profile)`,
   `_reinforcer.initialize(brain)`, `_memory_node.initialize_for(self)`,
   `_romance_node.initialize(memory)`, `_sensor.initialize(memory, romance)`.
5. Conecta señales (`_connect_signals`) y arranca `WanderController`.
6. Espera un frame de física y conecta `velocity_computed` del `NavigationAgent2D`.

## 6. Máquina de estados

`_physics_process` (base_agent.gd:98) ejecuta siempre: edad, tick químico, evaluación de
umbrales e interrupción por supervivencia. Después, según `_state`:

| Estado | Movimiento / lógica |
|---|---|
| `WANDERING` | `WanderController.update()` + avanzar hacia `current_destination`; frena al llegar. |
| `NAVIGATING_TO_OBJECT` | `NavigationAgent2D` → al terminar, `arrived_at_object`, `_begin_interaction`. |
| `INTERACTING` | `velocity = 0`; espera al timer del `SmartObject`. |
| `COURTING` | Perseguidor navega al objetivo con ×1,6 de velocidad; receptor espera quieto. |
| `COURTING_ACTIVE` | Ambos en radio: corre `_romance_node._tick_courtship(delta)`; si se separan, vuelve a `COURTING`. |
| `MATING` | Navega a la pareja; al estar en radio, quieto; el timer de bonding corre en `RomanceController._physics_process`. |
| `SOCIALIZING` | Navega al agente objetivo; a ≤ 50 px reduce soledad y sube afinidad mutua. |

### Transiciones principales

```
WANDERING ──action_chosen(eat/sleep + target)──→ NAVIGATING_TO_OBJECT
WANDERING ──social_target_chosen──────────────→ SOCIALIZING
WANDERING ──courtship_target_chosen───────────→ COURTING
WANDERING ──mating_triggered──────────────────→ MATING

NAVIGATING_TO_OBJECT ──llegada + request_interaction OK──→ INTERACTING
NAVIGATING_TO_OBJECT ──llegada + request_interaction falla→ WANDERING

INTERACTING ──interaction_completed/cancelled─→ WANDERING
COURTING ──distancia ≤ bonding_radius────────→ COURTING_ACTIVE
COURTING_ACTIVE ──distancia > bonding_radius─→ COURTING
COURTING/COURTING_ACTIVE ──courtship_succeeded/failed──→ WANDERING
SOCIALIZING ──distancia ≤ 50 (alivio)────────→ WANDERING
SOCIALIZING ──target inválido────────────────→ WANDERING
MATING ──mating_pleasure/mating_ready───────→ WANDERING
MATING ──pareja inválida────────────────────→ WANDERING

(cualquier estado social) ──hambre o fatiga ≥ umbral supervivencia──→ WANDERING
```

`_check_survival_interruption()` (base_agent.gd:434) nunca interrumpe `INTERACTING`,
`WANDERING` ni `NAVIGATING_TO_OBJECT`; en esos casos el `ActionSelector` ya gestiona las
prioridades. Sí cancela `COURTING`, `COURTING_ACTIVE`, `MATING` y `SOCIALIZING` llamando
a `end_courtship()` / `end_bonding()` y volviendo a deambular.

## 7. Movimiento

- **Deambular:** `WanderController` elige un punto aleatorio dentro de `wander_radius`
  (200 px) desde un origen, con pausas aleatorias de 1,5–4 s tras llegar.
- **Navegación:** el agente calcula la siguiente posición del path y llama a
  `NavigationAgent2D.set_velocity()`; la velocidad segura llega por `_on_nav_velocity_computed`,
  donde se aplica `move_and_slide()`. Tiene evitación activada (radio 12).
- **Cortejo:** solo el perseguidor navega, con `move_speed ×
  identity.courtship_pursue_speed_multiplier` (1,6 por defecto). El receptor no se mueve.
- **Socializar:** si se aleja del objetivo, **reasigna** `target_position` cada frame
  (comentario `[FIX]`) para evitar que `is_navigation_finished()` quede en `true` tras una
  colisión.
- **Arrastre:** `AgentDragger` detiene el deambular y el path, y teletransporta el nodo.

## 8. Edad e identidad

`_tick_age()` suma `delta` a `_age_timer` hasta `identity.age_to_adult` (60 s). Al cruzar:

- `_age_stage = ADULT`
- `chemical_profile.set_libido_active(true)` (la líbido empieza a subir)
- emite `became_adult`
- reevalúa el selector (`became_adult` → `_selector.evaluate_now()`)

`IdentityData` define: `sprite_texture`, `body_scale`, `portrait`, `creature_name`,
`gender` (`MALE`/`FEMALE`), `species` (default `"Human"`), `start_age`, `age_to_adult` y
`courtship_pursue_speed_multiplier`. Los nombres se generan combinando prefijos
(`Bora`, `Glim`, `Nox`, …) y sufijos (`la`, `bo`, `rus`, …).

`_apply_body_scale()` escala el nodo raíz y multiplica el radio de `SocialSensor` y de
`SelectionComponent` por `body_scale`.

## 9. Interacción con `SmartObject`

1. `ActionSelector` elige `eat`/`sleep` y un objetivo; `_on_action_chosen()` guarda
   `_current_action`, notifica a `CompanionController` (si procede) y fija la ruta.
2. Al llegar, `_on_navigation_finished()`:
   - si `CompanionController.is_assisting`, delega en `on_arrived_at_assist_target()`;
   - si no hay objetivo válido, vuelve a deambular;
   - si lo hay, emite `arrived_at_object` y llama a `_begin_interaction()`.
3. `_begin_interaction()` captura el snapshot químico (`ReinforcementSystem.record_before`)
   y llama a `target.request_interaction(self)`. Si el objeto está ocupado o deshabilitado
   (`false`), vuelve a deambular y reevalúa.
4. El objeto corre su timer (`InteractionDefinition.duration_seconds`); al completar emite
   `interaction_completed`, que dispara `_on_interaction_completed()`: evalúa el
   aprendizaje (`evaluate_after`), limpia objetivo/acción y vuelve a deambular.
   Si se cancela, `_on_interaction_cancelled()` limpia sin aprender.

> `ReinforcementSystem.record_before` se toma **después** de navegar y justo antes de la
> interacción; por tanto el aprendizaje mide solo el efecto de la interacción, no el del
> desplazamiento.

## 10. Socialización

`_on_social_target_chosen()` solo actúa si el agente está `WANDERING`; fija
`_social_target`, detiene el deambular y navega. En `_apply_socializing_movement()`:

- a ≤ 50 px:
  - `loneliness -= 8.0 * delta`
  - afinidad mutua `+= affinity_gain_per_contact * delta` (2/s por defecto) en ambos
    `SocialMemory` (respetando el cooldown de afinidad)
  - al llegar a soledad ≤ 20: inicia cooldown de afinidad para el objetivo, emite
    partículas 💬 en ambos, registra el evento y vuelve a deambular;
- si está más lejos, reasigna el objetivo y sigue el path.

## 11. Cortejo y apareamiento (lado agente)

- `_on_courtship_target_chosen(target)`: ignora si ya cortejaba a ese mismo objetivo;
  solo desde `WANDERING`. Fija `_courtship_target`, activa `romance.is_courting`, negocia
  rol (`is_pursuer`) solo si el otro también lo estaba cortejando, y pasa a `COURTING`.
- `_apply_courting_movement()`: a ≤ `bonding_radius` pasa a `COURTING_ACTIVE` y arranca el
  timer; si no, el perseguidor navega y el receptor se queda quieto.
- `_apply_courting_active()`: si se separan vuelve a `COURTING`; si no, avanza el timer de
  cortejo. El resultado lo resuelve `RomanceController._resolve_courtship()`.
- `_on_courtship_resolved()` vuelve a deambular y limpia `is_courting`.
- `_on_mating_triggered()` solo desde `WANDERING`; pide `romance.try_begin_mating()`, pasa
  a `MATING`, detiene el deambular y cancela un acompañamiento activo.
- `_apply_mating_movement()` navega a la pareja; a ≤ `bonding_radius` se queda quieto.
- `_on_mating_finished()` vuelve a deambular; el mundo recibe `on_mating_ready()` vía el
  grupo `"world"` cuando hay concepción.

## 12. Partículas (`AgentParticles`)

`AgentParticles` crea `ParticleEmitter` (nodos efímeros) según `ParticleConfig`.
Escucha:

- `agent.arrived_at_object` → emite 🍖 si el objeto alivia hambre o 💤 si alivia fatiga;
- `romance.mating_pleasure` y `romance.mating_ready` → configuración de apareamiento;
- `romance.courtship_succeeded` y `courtship_failed` → configuración de cortejo;
- `BaseAgent` llama `emit_socialize()` al terminar una socialización.

Configuraciones por defecto (si no se asignan en el Inspector): 🍖 comer (10 partículas),
💤 dormir (6), ✨ apareamiento (16), 💕 cortejo (8), 💬 socializar (6).

## 13. Selección y arrastre

- `SelectionComponent` es un `Area2D` con su propio `CollisionShape2D` circular y un aro
  dibujado con un script anónimo. En `input_event` con clic izquierdo emite
  `EventBus.creature_selected.emit(get_parent())`.
- La `FreeCamera` también selecciona por cercanía al soltar un clic corto, y deselecciona
  si no hay agente cerca. Hay por tanto **dos vías de selección** que convergen en
  `EventBus`.
- `AgentDragger.try_grab_at()` busca el agente más cercano (≤ 32 px) y lo agarra;
  `drag_to()` lo mueve; `release()` lo devuelve a `WANDERING`.
- Al aplicar un retrato, `AgentPortrait` ajusta el radio del colisionador de selección a
  `target_display_size * 0.5`.

## 14. Detalles y rarezas

- `libido_critical` nunca se emite.
- `_on_creature_selected()` existe en `BaseAgent` pero **no está conectado**; la
  selección visual la maneja `CreatureInspector`/`EventBus`, no el agente.
- `_setup_identity` llama a `_apply_body_scale()` antes de que `_sensor`/`_selection`
  estén listos como `@onready`; el método comprueba `!= null`, así que simplemente no
  ajusta radios en ese primer momento (los `@onready` ya se resolvieron antes de `_ready`,
  así que en la práctica sí están disponibles).
- La plantilla define `RomanceController.courtship_duration = 2.0` y
  `bonding_radius = 70.0`, frente a los defaults del script (5 s y 40 px).
- `_current_action` solo se usa para el snapshot de refuerzo; los objetos no reciben el
  nombre de la acción.
