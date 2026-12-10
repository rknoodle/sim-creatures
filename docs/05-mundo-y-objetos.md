# Mundo y objetos

Cubre el escenario, la cámara, la navegación y los objetos interactivos:

- `world/boundary.gd`, `world/free_camera.gd`
- `objects/smart_object.gd`, `objects/food_bowl.gd`
- `resources/interaction_definition.gd`, `resources/interaction_food.tres`,
  `resources/interaction_sleep.tres`
- `autoloads/object_registry.gd`
- `main_world.tscn`, `main_world.gd`

## 1. `Boundary` — área de juego

`Boundary` es un `Node2D` que construye el suelo y las paredes por código.

| Export | Default | Uso |
|---|---|---|
| `width` | 1280 | Ancho del área. |
| `height` | 720 | Alto del área. |
| `wall_thickness` | 20 | Grosor de paredes. |
| `floor_texture` | — | Textura del suelo. |

- En la escena está en `position = (-600, -350)` con `floor_texture = grass_flat.png`.
- `_setup_floor()` centra el `Sprite2D` en `(width/2, height/2)` y escala la textura para
  cubrir el área. Si no hay textura, genera un `ImageTexture` verde sólido de 4×4.
- `_setup_walls()` borra los hijos de `StaticBody2D` y crea cuatro `CollisionShape2D`
  rectangulares: arriba, abajo, izquierda y derecha.
- El área jugable efectiva va de `(-600, -350)` a `(680, 370)` en coordenadas de mundo.

No hay muerte por salir del área: las paredes físicas lo impiden.

## 2. Navegación

`main_world.tscn` incluye un `NavigationRegion2D` con un único `NavigationPolygon` convexo
(≈ 1120×610) definido a mano:

```
(-557.9, 293.0) ──────────────── (549.1, 298.9)
      │                                    │
(-551.1, -303.0) ─────────────── (553.9, -306.0)
```

Los agentes usan `NavigationAgent2D.set_velocity()` con evitación activada (radio 12,
`path_desired_distance = 8`, `target_desired_distance = 16`). La velocidad segura llega
por la señal `velocity_computed` y se aplica con `move_and_slide()`.

> El `NavigationRegion2D` no se regenera si cambia el `Boundary`; ambos están definidos de
> forma independiente. Si se cambia el tamaño del mundo hay que actualizar el polígono.

## 3. `FreeCamera`

`Camera2D` con `class_name FreeCamera`; se hace actual y entra al grupo `"main_camera"`.

| Control | Acción |
|---|---|
| Clic derecho + arrastrar | Mover la cámara. |
| Rueda arriba / abajo | Zoom (paso 0.1, rango 0.3–3.0). |
| Clic izquierdo corto (< 0.18 s) | Seleccionar el agente más cercano (≤ 32 px) o deseleccionar. |
| Clic izquierdo sostenido (≥ 0.18 s) | Agarrar y mover un agente (`AgentDragger`). |

- Emite `zoom_changed(percent)`; lo consume `ZoomIndicator`.
- `screen_to_world()` convierte posición de pantalla a mundo usando el centro del viewport
  y el zoom actual.
- `drag_threshold = 6.0` está exportado pero **no se usa**; el umbral real es de tiempo
  (`hold_threshold`).
- La selección por cámara convive con `SelectionComponent` (que también emite selección
  con clic izquierdo). Ambos acaban en `EventBus.creature_selected`.

## 4. `SmartObject` — objetos interactivos

`Area2D` base para cualquier objeto con el que las criaturas puedan interactuar.

| Export | Tipo | Uso |
|---|---|---|
| `object_label` | `String` | Etiqueta descriptiva (“Objeto”). |
| `interaction` | `InteractionDefinition` | Qué efecto aplica (obligatorio: assert). |
| `is_enabled` | `bool` | Si es `false`, no se puede reservar. |

Estado interno: `_current_user: BaseAgent`, `_is_reserved: bool`, `_interaction_timer`.

### 4.1 Ciclo de vida

```
_ready()
  ├─ valida que interaction != null
  ├─ crea Timer one-shot
  └─ ObjectRegistry.register(self)      ← auto-registro global

request_interaction(agent) → bool
  ├─ si !is_available() → false
  ├─ _is_reserved = true ; _current_user = agent
  ├─ timer.wait_time = interaction.duration_seconds ; start()
  ├─ interaction_started.emit(agent)
  └─ true

_on_interaction_complete()
  ├─ si el usuario ya no es válido → _release()
  ├─ interaction.apply_to(usuario.chemical_profile)
  ├─ interaction_completed.emit(usuario)
  └─ _release()

cancel_interaction(agent)
  ├─ solo el usuario actual puede cancelar
  ├─ detiene el timer
  ├─ interaction_cancelled.emit(agent)
  └─ _release()
```

Señales: `interaction_started(agent)`, `interaction_completed(agent)`,
`interaction_cancelled(agent)`.

`get_target_chemicals()` devuelve los químicos cuyo cambio es **negativo** (alivio) en la
`InteractionDefinition`: `hunger`, `fatigue`, `loneliness`, `pain`.

`is_available()` = `is_enabled and not _is_reserved`; solo un agente puede usar un objeto
a la vez.

### 4.2 `InteractionDefinition`

| Export | Default | Uso |
|---|---|---|
| `interaction_name` | `&"interact"` | Nombre lógico. |
| `duration_seconds` | 2.0 | Duración del timer. |
| `hunger_change` | 0.0 | Cambio aplicado al completar (negativo = alivio). |
| `fatigue_change` | 0.0 | Ídem. |
| `loneliness_change` | 0.0 | Ídem. |
| `pain_change` | 0.0 | Ídem. |

- `apply_to(profile)` suma los cambios y recorta al rango válido.
- `get_relief_for(chemical)` devuelve el alivio como valor positivo.
- **No contempla líbido.**

Recursos incluidos:

| Recurso | Nombre | Duración | Efectos |
|---|---|---|---|
| `resources/interaction_food.tres` | `eat` | 3 s | hambre −60, cansancio +5 |
| `resources/interaction_sleep.tres` | `sleep` | 5 s | cansancio −70, soledad +5 |

### 4.3 `FoodBowl`

`extends SmartObject`; no añade lógica, solo feedback visual:

- al empezar → `modulate = Color(1.0, 0.8, 0.2)` (tinte amarillo);
- al completar → `modulate = Color.WHITE`.

En la escena principal el “comedero” es en realidad un `Area2D` con `smart_object.gd` (no
`food_bowl.gd`) y un `Sprite2D` de pan; el script `FoodBowl` existe como ejemplo de
subclase.

## 5. `ObjectRegistry`

Autoload que mantiene un índice `químico → Array[SmartObject]`.

- `register(object)`: añade el objeto a cada químico que alivia (sin duplicados) y conecta
  `tree_exiting` para desregistrarlo.
- `unregister(object)`: lo elimina de todos los índices.
- `find_nearest(chemical, from_position)`: devuelve el objeto **disponible**
  (`is_available()`) más cercano, o `null`.
- Químicos indexados: `hunger`, `fatigue`, `loneliness`, `pain` (no líbido).

El registro es automático en `SmartObject._ready()`, por lo que basta con añadir un nodo
con ese script a la escena.

## 6. Capas de colisión y física

Configuración en `project.godot`:

```
2d_physics/layer_1 = "world"
2d_physics/layer_2 = "agents "   # (con espacio final)
```

En la práctica:

- Los `CharacterBody2D` de los agentes **no** cambian su capa: usan los defaults
  (layer 1, mask 1) y colisionan con las paredes del `Boundary` (también layer 1).
- `SocialSensor` y `SelectionComponent` sí fijan `collision_layer = 2` / `mask = 2`;
  detectan las áreas de otros agentes, no sus cuerpos.
- El `CollisionShape2D` del agente tiene `visibility_layer = 2`, que afecta a la
  visibilidad (no a la física) y no cambia la capa de colisión.

> El nombre “agents” de la capa 2 se aplica de facto solo a las áreas de detección.

## 7. La escena principal en detalle

| Nodo | Posición | Notas |
|---|---|---|
| `Boundary` | (−600, −350) | 1280×720, suelo `_sprites/grass_flat.png`. |
| `NavigationRegion2D` | (0, 0) | Polígono convexo ≈ (−557, −305)–(553, 299). |
| `Camera2D` | (0, 0) | `FreeCamera`, `visible = false` (la cámara no tiene sprite). |
| `BaseAgentM` (“Kri”) | (0, −72) | `body_scale 0.8`, macho, `Human`; perfil con `libido_rate 0.3` y `loneliness_isolated_rate 1.5`. |
| `BaseAgentF` (“Noe”) | (0, 55) | `body_scale 2.0`, hembra, `Deer`; perfil con `hunger_rate 0.8`, `fatigue_rate 0.6`, `libido_rate 1.2`, `loneliness_isolated_rate 1.2`. |
| `FoodBowl` (pan) | (−322, 67) | Escala 2; interacción `eat`. |
| `Bed` | (−322, −77) | Interacción `sleep`. |
| `UI` / `HUD` / `PauseMenu` | — | Ver [UI y controles](06-ui-y-controles.md). |

Los retratos de Kri y Noe y sus perfiles/cerebros viven en `_resources/` (fuera de Git).
Las identidades están embebidas como sub-recursos en `main_world.tscn`; los perfiles y
retratos se referencian desde `_resources/`.

`main_world.gd`:

- añade el mundo al grupo `"world"`;
- conecta `hunger_critical` y `chemical_normalized` de ambos agentes (solo imprimen);
- registra la cámara en `AgentDragger` tras un frame;
- `on_mating_ready()` imprime que hay concepción y está “listo para genética”.

## 8. Cómo añadir un objeto interactivo

1. Crea un `Area2D` en `main_world.tscn`.
2. Asígnale `objects/smart_object.gd`.
3. Crea un `InteractionDefinition` (`.tres`) con duración y cambios químicos (negativos
   para aliviar).
4. Asigna ese recurso a `interaction`.
5. Añade un `CollisionShape2D` (el objeto no lo crea solo, a diferencia del sensor social)
   y un `Sprite2D` si quieres representación visual.
6. Colócalo dentro del área del `NavigationRegion2D`.

No hace falta registrarlo a mano: `SmartObject._ready()` lo registra en
`ObjectRegistry`. Los agentes lo encontrarán en el siguiente ciclo del `ActionSelector`.

## 9. Notas

- No hay reaparición/consumo de objetos: el comedero y la cama son infinitos.
- Los objetos no bloquean el paso (son `Area2D`, sin colisión física con el agente).
- La reserva es por objeto completo, no por plaza: dos agentes no pueden comer a la vez
  del mismo cuenco.
- `object_label` no se muestra en ninguna UI actualmente.
