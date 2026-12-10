# Arquitectura general

## 1. Visión de conjunto

El proyecto es una simulación de vida artificial en 2D. No hay un guion fijo: el
comportamiento emerge de la interacción entre necesidades fisiológicas, un selector
de prioridades, aprendizaje asociativo simple y relaciones sociales acumuladas.

La arquitectura sigue tres ideas:

1. **Composición sobre herencia.** `BaseAgent` es un `CharacterBody2D` relativamente
   delgado que delega en nodos hijos (`WanderController`, `ChemicalMonitor`,
   `ActionSelector`, `SocialMemory`, `RomanceController`, `CompanionController`,
   `SocialSensor`, `SelectionComponent`, `AgentParticles`).
2. **Datos en Resources.** Perfil químico, identidad, pesos del cerebro, definiciones de
   interacción, retratos y partículas son `Resource`, editables en el Inspector y
   serializables.
3. **Desacoplamiento por señales y autoloads.** Los sistemas no se buscan entre sí
   mediante rutas rígidas; usan señales, grupos de Godot y cinco singletons.

## 2. Capas del sistema

```
┌──────────────────────────────────────────────────────────────────────────┐
│                              UI (CanvasLayer)                            │
│  CreatureInspector · DebugPanel(F1) · EventLogPanel · CreatureList(F2)    │
│  SpawnPanel · PauseMenu(Esc) · ZoomIndicator · PortraitEditor            │
└───────────────────────────────┬──────────────────────────────────────────┘
                                │ señales EventBus / EventLog, llamadas directas
┌───────────────────────────────▼──────────────────────────────────────────┐
│                          AUTOLOADS (singletons)                          │
│  EventBus · EventLog · ObjectRegistry · SaveManager · AgentDragger       │
└───────────────────────────────┬──────────────────────────────────────────┘
                                │
┌───────────────────────────────▼──────────────────────────────────────────┐
│                        AGENTES (CharacterBody2D)                         │
│  BaseAgent                                                               │
│   ├─ WanderController        movimiento aleatorio                         │
│   ├─ ChemicalMonitor         señales de umbral                           │
│   ├─ ActionSelector          decisión por 5 niveles                      │
│   ├─ ReinforcementSystem     aprendizaje antes/después                    │
│   ├─ NavigationAgent2D       pathfinding                                 │
│   ├─ SocialMemory            afinidad y relaciones                       │
│   ├─ RomanceController       cortejo / apareamiento                      │
│   ├─ SocialSensor (Area2D)   detección de otros agentes                  │
│   ├─ CompanionController     acompañamiento de pareja                    │
│   ├─ SelectionComponent      clic y aro de selección                     │
│   ├─ AgentParticles          emojis de efecto                            │
│   ├─ AgentPortrait           retrato compuesto → Sprite2D                │
│   └─ Sprite2D, CollisionShape2D                                          │
└───────────────────────────────┬──────────────────────────────────────────┘
                                │
┌───────────────────────────────▼──────────────────────────────────────────┐
│                               MUNDO (Node2D)                             │
│  Boundary (paredes + suelo) · NavigationRegion2D · FreeCamera            │
│  SmartObject (Area2D) → FoodBowl, Bed · ObjectRegistry                   │
└──────────────────────────────────────────────────────────────────────────┘
```

## 3. Escena principal (`main_world.tscn`)

```
World (Node2D, main_world.gd)                     ← grupo "world"
├── Boundary (Node2D, boundary.gd)                posición (-600,-350)
│   ├── FloorSprite (Sprite2D)                    textura grass_flat.png
│   └── StaticBody2D                              colisiones de paredes (creadas por código)
├── Camera2D (FreeCamera)                         grupo "main_camera"
├── NavigationRegion2D                            polígono de navegación (≈1120×610)
├── BaseAgentM (instancia de base_agent_template) posición (0,-72), identidad "Kri"
├── BaseAgentF (instancia de base_agent_template) posición (0,55),  identidad "Noe"
├── FoodBowl (Area2D + smart_object.gd)           posición (-322,67), interaction_food.tres
├── Bed (Area2D + smart_object.gd)                posición (-322,-77), interaction_sleep.tres
└── UI (CanvasLayer)
    ├── CreatureInspector (PanelContainer, creature_inspector.gd)
    ├── EventLogAnchor (MarginContainer, event_log_anchor.gd)
    │   └── EventLogPanel (PanelContainer, event_log_panel.gd)
    ├── HUD (CanvasLayer, layer 5)
    │   └── ZoomIndicator (Label)
    ├── SpawnPanel (PanelContainer, instancia única oculta)
    └── PauseMenu (CanvasLayer, pause_menu.gd, layer 100)
```

Observaciones:

- El mundo no tiene `TileMap` ni fondo 3D: `Boundary` pinta un suelo y crea cuatro
  colisionadores de pared en tiempo de ejecución.
- `NavigationRegion2D` define un único polígono convexo que cubre el área jugable.
- `main_world.gd` conecta señales de ambos agentes, registra la cámara en
  `AgentDragger` tras un frame y expone `on_mating_ready()` al grupo `"world"`.
- El `SpawnPanel` presente en la escena queda oculto en `_ready()` y no tiene botón que
  lo muestre; el botón "＋ Criatura" del historial crea **otra** instancia. Ver
  [UI y controles](06-ui-y-controles.md#4-creación-dinámica-y-rarezas).

## 4. Plantilla de criatura (`base_agent_template.tscn`)

```
BaseAgent (CharacterBody2D, base_agent.gd)
├── CollisionShape2D            CircleShape2D (scale 0.7)
├── Sprite2D                    z_index 10, scale 0.5, textura provisional icon.svg
├── AgentPortrait (Node, agent_portrait.gd)
│   └── PortraitViewport (SubViewport 512×512)
│       └── PortraitRenderer (Node2D)
├── NavigationAgent2D           avoidance activado, radio 12
├── WanderController
├── ChemicalMonitor
├── ActionSelector
├── ReinforcementSystem
├── RomanceController           courtship_duration=2, bonding_radius=70
├── SocialMemory
├── CompanionController
├── SocialSensor (Area2D)       detection_radius=300, collision_mask=2
├── SelectionComponent (Area2D)
└── AgentParticles (Node2D)     z_index 20, 5 ParticleConfig (🍖 💤 💞 💖 💬)
```

La plantilla incluye `start_age = 60.0` y `age_to_adult = 60.0` por defecto en
`IdentityData`, por lo que los agentes instanciados desde ella **empiezan siendo adultos**
(en la escena principal también se asigna `start_age=60` en las identidades Kri y Noe).

## 5. Autoloads

| Autoload | Archivo | Responsabilidad |
|---|---|---|
| `ObjectRegistry` | `autoloads/object_registry.gd` | Registro de `SmartObject` por químico que alivian; `find_nearest()`. |
| `EventBus` | `autoloads/event_bus.gd` | Señales globales de selección: `creature_selected`, `creature_deselected`. |
| `EventLog` | `autoloads/event_log.gd` | Historial de eventos (máx. 200), señal `entry_added`, `push()` y `clear()`. |
| `SaveManager` | `autoloads/save_manager.gd` | Guardado/carga JSON multi-slot, serialización de agentes y retratos. |
| `AgentDragger` | `agents/agent_dragger.gd` | Arrastrar agentes con clic izquierdo sostenido (delegado por la cámara). |

Orden de carga definido en `project.godot`: `ObjectRegistry`, `EventBus`, `EventLog`,
`SaveManager`, `AgentDragger`. `EventLog` es usado por casi todos los sistemas;
`EventBus` solo por la UI y la selección.

## 6. Flujo principal

### 6.1 Por frame de física (`BaseAgent._physics_process`, base_agent.gd:98)

```
1. _tick_age(delta)                 → posible transición a ADULT y activación de líbido
2. chemical_profile.tick(delta)     → suben/bajan los 5 químicos
3. _monitor.evaluate()              → señales de umbral (80 crítico / 60 normalizado)
4. _check_survival_interruption()   → hambre/cansancio críticos cancelan estados sociales
5. Máquina de estados:
   WANDERING            → WanderController + movimiento
   NAVIGATING_TO_OBJECT → NavigationAgent2D hacia el objeto
   INTERACTING          → quieto (timer del SmartObject)
   COURTING             → perseguidor navega / receptor espera
   COURTING_ACTIVE      → timer de cortejo
   MATING               → navegar a la pareja + timer de bonding
   SOCIALIZING          → navegar al agente y reducir soledad al acercarse
```

En paralelo, `ActionSelector` evalúa cada `evaluation_interval` segundos (2,5 s por
defecto) y emite una de estas señales: `action_chosen`, `social_target_chosen`,
`courtship_target_chosen`, `mating_triggered` o `no_action_available`.

### 6.2 Decisión (resumen)

```
                 ┌───────────────────────────────┐
                 │ ActionSelector._evaluate()    │
                 └───────────────┬───────────────┘
     1. fatiga ≥ 65 ─────────────┤→ buscar objeto "fatigue" → sleep
     2. hambre ≥ 65 ─────────────┤→ buscar objeto "hunger"  → eat
     3. líbido ≥ 80 y pareja cerca → mating_triggered
     4. líbido ≥ 50 y amigo elegible → courtship_target_chosen
     5. soledad ≥ 60 ────────────┤→ agente más cercano → social_target_chosen
     6. cerebro asociativo ──────┴→ mejor acción (eat/sleep/wander)
```

Detalle completo en [Decisión y aprendizaje](03-decision-y-aprendizaje.md).

### 6.3 Relaciones (resumen)

```
SocialSensor detecta Area2D de otro agente
  → SocialMemory.meet()                (STRANGER, afinidad 0)
  → socializar en rango 50 px          (afinidad +2/s, soledad −8/s)
  → afinidad ≥ 10  → ACQUAINTANCE
  → afinidad ≥ 40  → FRIEND
  → cortejo entre amigos opuestos      (±15/−10 afinidad, 50 % éxito)
  → afinidad ≥ 75 y ≥ 25 s de conocido → PARTNER (monógamo)
  → apareamiento con la pareja         (8 s, +10 afinidad, líbido a 0, fatiga +25)
  → concepción si ambos sanos (< 30) y rand < 0,35
```

Detalle completo en [Sistema social](04-sistema-social.md).

## 7. Ciclo de vida de una criatura

1. **Instanciación.** Desde la escena principal, `SpawnPanel` o `SaveManager`.
   Se asignan `IdentityData`, `ChemicalProfile` y `BrainWeights`.
2. **Nacimiento (`_ready`).** Se añade al grupo `"agents"`, se genera identidad si falta,
   se inicializan componentes, se conectan señales y arranca el deambular.
3. **Juventud.** Si `start_age < age_to_adult`, el agente es `JUVENILE`; la líbido no sube.
4. **Madurez.** Al alcanzar `age_to_adult` (60 s por defecto) pasa a `ADULT`, se activa
   la líbido, se emite `became_adult` y se fuerza una evaluación del selector.
5. **Vida adulta.** Prioridades de supervivencia, socialización, cortejo y apareamiento.
6. **Muerte.** No existe muerte natural ni vejez; solo eliminación manual desde la lista
   de criaturas (F2) o `queue_free()`.

## 8. Persistencia y datos

- **Guardado:** `SaveManager` escribe `user://saves/<slot_id>.json` con metadatos, tiempo
  de mundo, y datos de cada agente (posición, químicos, edad, identidad, memoria social y
  retrato). Ver [Guardado y carga](08-guardado-y-carga.md).
- **Contenido no versionado:** `_resources/` (perfiles, cerebros, identidades y retratos
  de ejemplo) y `_sprites/` están en `.gitignore` a propósito. Las imágenes de
  `assets/portrait/**/*.png` también se ignoran (solo se versionan las carpetas con
  `.gitkeep`).
- **Recursos versionados:** `resources/interaction_food.tres` y
  `resources/interaction_sleep.tres`, `noxara.tres` (sin referencias), y la escena
  principal.

## 9. Configuración del proyecto (`project.godot`)

| Clave | Valor |
|---|---|
| `config/name` | `sims-creatures` |
| `run/main_scene` | `uid://dvcwaanl2t03p` → `main_world.tscn` |
| `config/features` | Godot 4.7, Forward+ |
| Ventana | 1920×1080 |
| Capas físicas | `1 = world`, `2 = agents ` (con espacio final) |
| Motor de físicas 3D | **Jolt Physics** (no afecta al juego 2D) |
| Driver de render Windows | `d3d12` |
| Autoloads | 5 (ver tabla) |
| Input Map | **vacío**: los atajos se leen por `keycode` en `_unhandled_input` |

## 10. Principios y compromisos

**A favor**

- Componentes pequeños y con una responsabilidad clara; fácil aislar y probar.
- Resources editables en el Inspector sin tocar código.
- Señales y grupos mantienen bajo el acoplamiento.
- La UI por código evita escenas frágiles y permite generarla desde cero; `UiStyle`
  centraliza los tokens visuales sin introducir un `Theme`.

**Compromisos / riesgos**

- Acceso directo a miembros privados entre componentes (`_agent._state`,
  `_agent._wander`, `_agent._nav_agent`), lo que acopla `CompanionController`,
  `AgentDragger` y `BaseAgent` a detalles internos.
- Varias responsabilidades concentradas en `BaseAgent` (estados, movimiento,
  interacción, cortejo, socialización).
- Lógica y constantes duplicadas entre componentes (químicos, umbrales, mapeos).
- Sistema de guardado funcional pero con **persistencia incompleta**: no guarda
  `BrainWeights`, tasas químicas ni `move_speed` (ver
  [limitaciones de carga](08-guardado-y-carga.md#6-limitaciones-conocidas)).
- Sin pruebas automatizadas ni escenas de test.
