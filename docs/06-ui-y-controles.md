# UI y controles

Toda la interfaz se construye **por código** dentro de métodos `_build_ui()`. Las escenas
solo aportan `CanvasLayer`/contenedores vacíos con el script asignado.

## 1. Controles

No hay `InputMap`: los atajos se leen por `keycode` en `_unhandled_input`.

| Entrada | Acción | Implementado en |
|---|---|---|
| **F1** | Mostrar/ocultar panel de debug del agente seleccionado. | `ui/debug_panel.gd:55` |
| **F2** | Mostrar/ocultar lista de criaturas. | `ui/creature_list_panel.gd:20` |

> `DebugPanel` y `CreatureListPanel` **no existen hasta que se crean desde los botones del
> historial** (🛠 Debug / 📋 Lista). Sus atajos F1/F2 solo funcionan después de esa primera
> creación. Ver [§4](#4-creación-dinámica-y-rarezas).
| **Esc** | Abrir/cerrar menú de pausa (pausa el árbol). | `ui/pause_menu.gd:24` |
| Clic izquierdo corto | Seleccionar criatura cercana / deseleccionar. | `FreeCamera._try_select_agent` y `SelectionComponent` |
| Clic izquierdo sostenido (≥ 0,18 s) | Arrastrar una criatura. | `FreeCamera` → `AgentDragger` |
| Clic derecho + arrastrar | Mover la cámara. | `FreeCamera` |
| Rueda del ratón | Zoom (30 %–300 %). | `FreeCamera` |

Los paneles flotantes (inspector, debug, lista, spawn, editor de retrato) se pueden mover
arrastrando su fondo.

## 2. Jerarquía de UI en la escena

```
UI (CanvasLayer)
├── CreatureInspector (PanelContainer)
├── EventLogAnchor (MarginContainer)          esquina inferior izquierda
│   └── EventLogPanel (PanelContainer)
├── HUD (CanvasLayer, layer = 5)
│   ├── ZoomIndicator (Label)                 esquina inferior derecha
│   └── SpawnAnchor (MarginContainer)
│       └── SpawnPanel (PanelContainer)       instancia oculta, sin botón que la abra
└── PauseMenu (CanvasLayer, layer = 100)
```

`EventLogAnchor` fija anclas a la esquina inferior izquierda (16 px de margen; caja de
324×224). `InspectorAnchor` existe como script (`ui/inspector_anchor.gd`) para anclar un
panel arriba a la derecha, pero **ningún nodo de la escena lo usa**: `CreatureInspector` se
posiciona solo tras el primer frame.

## 3. Paneles

### 3.1 `CreatureInspector` (`ui/creature_inspector.gd`)

Panel de solo lectura que se muestra al seleccionar una criatura. Ancho mínimo 280 px,
esquina superior derecha (posición calculada), arrastrable.

Secciones:

- **Cabecera:** nombre, símbolo de género (♂ azul / ♀ rosa) y botón ✕.
- **Identidad:** especie, edad (`Adulto`/`Juvenil` y segundos acumulados), pareja actual.
- **Estado:** estado de la máquina (`Vagando`, `Desplazándose`, `Interactuando`,
  `Yendo a cortejar`, `Cortejando...`, `Apareándose`, `Socializando`) y texto de cortejo.
- **Necesidades:** barras de hambre, energía (se muestra `100 − fatigue`), soledad, dolor y
  líbido. Colores: verde (OK), amarillo (≥ 40), rojo (≥ 70). El dolor usa rosa.
- **Relaciones (desplegable):** número de contactos; lista ordenada por afinidad con
  nombre, etiqueta de relación (Desconocido/Conocido/Amigo/Pareja), barra de afinidad
  (−100…100) y valor numérico.

Se refresca cada `_process`; si el agente seleccionado se libera, se oculta. El botón ✕
emite `EventBus.creature_deselected`.

> La lista de relaciones solo reconstruye filas cuando cambia el número de contactos; si
> cambia el orden por afinidad con el mismo número de filas, actualiza los valores en el
> orden nuevo sobre las filas existentes (puede desincronizar nombre/fila en casos raros).

### 3.2 `DebugPanel` (`ui/debug_panel.gd`)

Panel de edición en vivo. Se crea de forma perezosa con el botón 🛠 del historial y se
añade al padre del panel de historial; una vez creado, **F1** alterna su visibilidad.
Ancho mínimo 300 px, scroll de 520 px, arrastrable.

> Rareza: el botón 🛠 crea el panel pero no lo muestra en el primer clic (el panel nace
> oculto en su `_ready()` y el handler no lo alterna al crearlo). Hay que pulsar 🛠 dos
> veces o usar F1 después de crearlo.

Secciones desplegables:

| Sección | Controles |
|---|---|
| 👤 **Identidad** | Nombre y especie (`LineEdit`), género, escala corporal (0,5–2,0), edad adulta (10–300 s), multiplicador de velocidad de cortejo (1,0–3,0), edad actual (solo lectura). |
| 🏃 **Movimiento** | Velocidad 10–300 px/s. |
| 🧪 **Niveles químicos** | Sliders 0–100 de hambre, cansancio, soledad, dolor y líbido. |
| ⏱ **Tasas químicas** | Sliders −3…5 para `hunger_rate`, `fatigue_rate`, `pain_rate`, `libido_rate`, `loneliness_isolated_rate`, `loneliness_accompanied_rate`. |
| 🧠 **Cerebro (pesos)** | Sliders −1…1 para `eat/sleep/wander × hunger/fatigue/loneliness/pain` y botón de reset a valores por defecto. |
| 🎨 **Retrato** | `PortraitEditor` embebido + guardar/cargar `.tres`. |
| 🤝 **Relaciones** | Por contacto: slider de afinidad, selector de relación, botón ↺ de reset. Al elegir `Pareja`, vincula `bonded_partner` (solo en el agente seleccionado). |
| Acciones rápidas | “Llenar todo”, “Vaciar todo”, “→ Adulto” (fuerza madurez y activa líbido). |

Detalles:

- Al seleccionar un agente, crea `PortraitData` si no tiene y carga los sliders con sus
  valores.
- El slider de escala corporal hace `scale = v` directamente; **no** reajusta los radios
  del sensor social ni del indicador de selección (a diferencia de
  `BaseAgent._apply_body_scale()`).
- El reset de cerebro reemplaza `weights` por una copia de un `BrainWeights` nuevo.
- El selector de relación `PARTNER` no actualiza la memoria ni el `bonded_partner` del
  otro agente; es una edición unilateral para depuración.

### 3.3 `EventLogPanel` (`ui/event_log_panel.gd`)

Historial de eventos en la esquina inferior izquierda. Muestra entradas
`[hh:mm:ss] texto`, con auto-scroll y un máximo de 200 etiquetas visibles.

Cabecera con tres botones que abren paneles bajo demanda (una sola instancia, luego
alternan visibilidad):

| Botón | Crea | Posición |
|---|---|---|
| 🛠 Debug | `DebugPanel.new()` | `(0, −320)` respecto al padre. |
| ＋ Criatura | `SpawnPanel.new()` con `agent_scene = base_agent_template.tscn` | `(350, 50)`. |
| 📋 Lista | `CreatureListPanel.new()` | `(20, 50)`. |

Se suscribe a `EventLog.entry_added` y rellena las entradas existentes al crearse.

### 3.4 `CreatureListPanel` (`ui/creature_list_panel.gd`)

Lista flotante de criaturas. Se crea con el botón 📋 (que la muestra) y, una vez creada,
**F2** alterna su visibilidad. Ancho mínimo 200 px, scroll de 300 px.

- Contador `(n)` en la cabecera.
- Una fila por agente del grupo `"agents"`: icono de género, nombre, especie · etapa,
  botón **→** (seleccionar) y botón 🗑 (eliminar con confirmación implícita, sin diálogo).
- Escucha `node_added`/`node_removed` para refrescarse mientras está visible.
- Eliminar emite `creature_deselected`, hace `queue_free()` y refresca al frame siguiente.
- Arrastrable.

### 3.5 `SpawnPanel` (`ui/spawn_panel.gd`)

Formulario flotante para crear criaturas. Ancho mínimo 240 px.

Campos:

- **Apariencia:** preview 48×48, botón “Cargar imagen…” (`FileDialog` sobre `res://`,
  imágenes PNG/JPG/WebP/SVG) y “Quitar textura”.
- **Identidad:** nombre + botón 🎲 (nombre aleatorio), género, especie, tamaño
  (0,5–2,0), casilla “Iniciar como adulto”.
- **Químicos iniciales:** hambre, cansancio, dolor y soledad (0–100). La líbido no se
  configura aquí.
- **Retrato:** sección desplegable con `PortraitEditor` (se inicializa con un
  `PortraitData.new()`).
- **＋ Crear criatura.**

Al crear:

1. Instancia `agent_scene` (debe ser un `BaseAgent`; si no está asignado o no es válido,
   muestra error).
2. Construye `IdentityData` con los campos del formulario; `start_age = age_to_adult` si
   se marcó “adulto”, si no 0.
3. Crea `ChemicalProfile.new()` y `BrainWeights.new()` **nuevos** (no usa los del template).
4. Posición aleatoria en `spawn_area_min`–`spawn_area_max`, por defecto
   **(100, 100)–(1180, 620)**.
5. Duplica el retrato del editor y lo asigna.
6. Añade al árbol, espera un frame y aplica los químicos iniciales.
7. Registra el evento, muestra confirmación y vuelve a aleatorizar los campos.

> **Ojo con el área de spawn:** el `Boundary` ocupa de (−600, −350) a (680, 370), pero el
> área por defecto del panel es (100, 100)–(1180, 620). Una parte importante del área de
> spawn cae **fuera** de las paredes. Ajusta `spawn_area_min/max` o el `Boundary` si
> quieres que las criaturas aparezcan dentro.

### 3.6 `PauseMenu` (`ui/pause_menu.gd`)

`CanvasLayer` en capa 100 con `PROCESS_MODE_ALWAYS`. Esc abre/cierra y hace
`get_tree().paused = true/false`.

Contenido: fondo oscurecido, panel centrado (360 px), título “PAUSA”, botón Reanudar,
lista de slots y botones:

- **Cargar** un slot (`SaveManager.load_game`, esperado con `await`); si va bien, cierra el
  menú.
- **↺** sobrescribir el slot con la partida actual.
- **✕** eliminar el slot.
- **+ Guardar como nueva partida**: genera `save_<unix>` y un nombre legible con la fecha.
- **Salir del juego** (`get_tree().quit()`).
- Etiqueta de estado (éxito verde / error rojo).

Se refresca al abrirse y cuando `SaveManager` emite `slots_refreshed`.

### 3.7 `ZoomIndicator` (`ui/zoom_indicator.gd`)

`Label` en la esquina inferior derecha. Se conecta a `zoom_changed` de la cámara del grupo
`"main_camera"` y muestra el porcentaje de zoom (100 % por defecto).

## 4. Creación dinámica y rarezas

- **SpawnPanel duplicado:** la escena incluye un `SpawnPanel` bajo `SpawnAnchor` que se
  oculta en `_ready()` y no tiene botón para mostrarlo. El botón “＋ Criatura” del
  historial crea **otra** instancia. La primera es, en la práctica, un nodo muerto.
- Los paneles creados dinámicamente se añaden al **padre del `EventLogPanel`**
  (`EventLogAnchor`), no a la raíz de la UI, y se posicionan con coordenadas relativas a
  ese contenedor.
- `DebugPanel` y `SpawnPanel` no se destruyen al cerrarse: se ocultan y reutilizan.
- `CreatureInspector` se coloca con `global_position` calculada tras un frame; si cambia el
  tamaño de la ventana no se reancla.
- No hay tema global (`Theme`): colores, tamaños y estilos se definen inline con
  `StyleBoxFlat` y `add_theme_*_override` en cada panel.
- Los botones de la lista de criaturas eliminan sin pedir confirmación.
