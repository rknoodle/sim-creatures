# UI y controles

Toda la interfaz se construye **por código** dentro de métodos `_build_ui()`. Las escenas
solo aportan `CanvasLayer`/contenedores vacíos con el script asignado.

## 1. Controles

No hay `InputMap`: los atajos se leen por `keycode` en `_unhandled_input`.

| Entrada | Acción | Implementado en |
|---|---|---|
| **F1** | Mostrar/ocultar panel de debug del agente seleccionado. | `ui/debug_panel.gd` |
| **F2** | Mostrar/ocultar lista de criaturas. | `ui/creature_list_panel.gd` |

> `DebugPanel` y `CreatureListPanel` se crean **al arrancar** (ocultos) desde
> `EventLogPanel._ready()`, así que F1/F2 funcionan desde el primer frame. Los botones del
> historial solo alternan su visibilidad. Las teclas ignoran el autorepeat (`key.echo`).
| **Esc** | Abrir/cerrar menú de pausa (pausa el árbol). | `ui/pause_menu.gd` |
| Clic izquierdo corto | Seleccionar criatura cercana / deseleccionar. | `FreeCamera._try_select_agent` y `SelectionComponent` |
| Clic izquierdo sostenido (≥ 0,18 s) | Arrastrar una criatura. | `FreeCamera` → `AgentDragger` |
| Clic derecho + arrastrar | Mover la cámara. | `FreeCamera` |
| Rueda del ratón | Zoom (30 %–300 %). | `FreeCamera` |

Los paneles flotantes (inspector, debug, lista, spawn, editor de retrato) se pueden mover
arrastrando su fondo.

## 2. Jerarquía de UI en la escena

```
UI (CanvasLayer)
├── CreatureInspector (PanelContainer)        esquina superior derecha
├── EventLogAnchor (MarginContainer)          esquina inferior izquierda
│   └── EventLogPanel (PanelContainer)
├── HUD (CanvasLayer, layer = 5)
│   └── ZoomIndicator (Label)                 esquina inferior derecha
├── SpawnPanel (PanelContainer)               instancia única, oculta al inicio
└── PauseMenu (CanvasLayer, layer = 100)
```

`EventLogAnchor` fija anclas a la esquina inferior izquierda (16 px de margen; caja de
324×224). `CreatureInspector` se posiciona arriba a la derecha y se recoloca al cambiar el
tamaño de la ventana (salvo que el usuario lo haya arrastrado). Los paneles flotantes
creados por código (`DebugPanel`, `CreatureListPanel`) se añaden a la raíz `UI`, **fuera**
del `MarginContainer` del historial, para que este no sobrescriba su posición.

`project.godot` usa `display/window/stretch/mode = "canvas_items"` con
`aspect = "keep"` sobre una base de 1920×1080: la UI se escala con la ventana.

## 3. Paneles

### 3.1 `CreatureInspector` (`ui/creature_inspector.gd`)

Panel de solo lectura que se muestra al seleccionar una criatura. Ancho mínimo 280 px,
esquina superior derecha (se recoloca al redimensionar la ventana), arrastrable desde
cualquier zona del fondo, incluida la cabecera.

Secciones:

- **Cabecera:** nombre, etiqueta de género (Macho azul / Hembra rosa) y botón Cerrar.
- **Identidad:** especie, edad (`Adulto`/`Juvenil` y segundos acumulados), pareja actual.
- **Estado:** estado de la máquina (`Vagando`, `Desplazándose`, `Interactuando`,
  `Yendo a cortejar`, `Cortejando...`, `Apareándose`, `Socializando`) y texto de cortejo.
- **Necesidades:** barras de hambre, cansancio, soledad, dolor y libido. Colores: verde
  (OK), amarillo (≥ 40), rojo (≥ 70). El dolor usa rosa.
- **Relaciones (desplegable):** número de contactos; lista ordenada por afinidad con
  nombre, etiqueta de relación (Desconocido/Conocido/Amigo/Pareja), barra de afinidad
  (-100 a 100) y valor numérico. Se reconstruye si cambia el conjunto de contactos **o su
  orden** por afinidad; al cambiar de criatura, el desplegable se cierra.

Se refresca cada `_process`; si el agente seleccionado se libera, se oculta. El botón Cerrar
emite `EventBus.creature_deselected`. La selección se resalta en el mundo con un anillo
blanco (`SelectionComponent`).

### 3.2 `DebugPanel` (`ui/debug_panel.gd`)

Panel de edición en vivo. Se crea al arrancar (oculto) junto al resto de paneles
flotantes y se añade a la raíz `UI`; el botón Debug y **F1** alternan su visibilidad desde
el primer clic. Ancho mínimo 300 px, scroll de 520 px, arrastrable. Al deseleccionar una
criatura se oculta.

Secciones desplegables:

| Sección | Controles |
|---|---|
| **Identidad** | Nombre y especie (`LineEdit`), género, escala corporal (0,5–2,0), edad adulta (10–300 s), multiplicador de velocidad de cortejo (1,0–3,0), edad actual (solo lectura). |
| **Movimiento** | Velocidad 10–300 px/s. |
| **Niveles químicos** | Sliders 0–100 de hambre, cansancio, soledad, dolor y líbido. |
| **Tasas químicas** | Sliders de -3 a 5 para `hunger_rate`, `fatigue_rate`, `pain_rate`, `libido_rate`, `loneliness_isolated_rate`, `loneliness_accompanied_rate`. |
| **Cerebro (pesos)** | Sliders de -1 a 1 para `eat/sleep/wander` con `hunger/fatigue/loneliness/pain` y botón de reset a valores por defecto. |
| **Retrato** | `PortraitEditor` embebido + guardar/cargar `.tres`. |
| **Relaciones** | Por contacto: slider de afinidad, selector de relación, botón Reset. Al elegir `Pareja`, vincula `bonded_partner` (solo en el agente seleccionado). |
| Acciones rápidas | “Llenar todo”, “Vaciar todo”, “Forzar adulto” (fuerza madurez y activa líbido). |

Detalles:

- Al seleccionar un agente, crea `PortraitData` si no tiene y carga los sliders con sus
  valores.
- El slider de escala corporal hace `scale = v` directamente; **no** reajusta los radios
  del sensor social ni del indicador de selección (a diferencia de
  `BaseAgent._apply_body_scale()`).
- El reset de cerebro reemplaza `weights` por una copia de un `BrainWeights` nuevo.
- El selector de relación `PARTNER` no actualiza la memoria ni el `bonded_partner` del
  otro agente; es una edición unilateral para depuración.
- El panel refresca cada ~0,25 s los campos de solo lectura (cabecera y edad actual); no
  toca los sliders mientras se editan.

### 3.3 `EventLogPanel` (`ui/event_log_panel.gd`)

Historial de eventos en la esquina inferior izquierda. Muestra entradas
`[hh:mm:ss] texto`, coloreadas según su categoría (`social`, `romance`, `system`,
`debug`), con auto-scroll y un máximo de 200 etiquetas visibles.

Cabecera:

- Botón **Ocultar/Mostrar** para plegar la lista.
- Botones (en fila con salto automático) que alternan paneles flotantes:

  | Botón | Panel | Posición inicial |
  |---|---|---|
  | Debug | `DebugPanel` (creado al arrancar) | `(16, 16)` |
  | Crear criatura | `SpawnPanel` de la escena (grupo `spawn_panel`) | `(350, 16)` |
  | Lista | `CreatureListPanel` (creado al arrancar) | `(640, 16)` |

- Filtros **Todo / Social / Romance / Sistema / Debug**: al elegir uno se reconstruye la
  lista solo con esa categoría y el botón activo se resalta.

Se suscribe a `EventLog.entry_added` (texto, hora y categoría) y rellena las entradas
existentes al crearse. También crea el `ToastLayer` de avisos críticos. Los paneles se
añaden a la raíz `UI` y se elevan al mostrarse, para que no queden debajo de otros paneles
flotantes.

### 3.4 `CreatureListPanel` (`ui/creature_list_panel.gd`)

Lista flotante de criaturas. Se crea con el botón Lista (que la muestra) y, una vez creada,
**F2** alterna su visibilidad. Ancho mínimo 200 px, scroll de 300 px.

- Contador `(n)` en la cabecera.
- Una fila por agente del grupo `"agents"`: etiqueta de género (Macho/Hembra), nombre,
  especie - etapa, botón **Seleccionar** y botón **Eliminar**.
- Escucha `node_added`/`node_removed` para refrescarse mientras está visible.
- Eliminar abre un `ConfirmDialog` (modal propio); al confirmar emite
  `creature_deselected`, hace `queue_free()` y refresca al frame siguiente.
- Arrastrable. Nombres y especies largos se recortan con elipsis y tooltip.

### 3.5 `SpawnPanel` (`ui/spawn_panel.gd`)

Formulario flotante para crear criaturas. Ancho mínimo 240 px.

Campos:

- **Apariencia:** vista previa 48×48, botón “Cargar imagen…” (`FileDialog` sobre `res://`,
  imágenes PNG/JPG/WebP/SVG) y “Quitar textura”.
- **Identidad:** nombre + botón Aleatorio, género, especie, tamaño
  (0,5–2,0), casilla “Iniciar como adulto”.
- **Químicos iniciales:** hambre, cansancio, dolor y soledad (0–100). La líbido no se
  configura aquí.
- **Retrato:** sección desplegable con `PortraitEditor` (se inicializa con un
  `PortraitData.new()`).
- **Crear criatura.**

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
7. Registra el evento, muestra confirmación (se limpia sola a los ~3 s) y resetea el
   formulario: nombre/género/tamaño aleatorios, especie “Human”, químicos a 0, textura y
   retrato limpios.

El área por defecto es **(-560, -310) a (640, 330)**, dentro del `Boundary`
((-600, -350) a (680, 370)).

### 3.6 `PauseMenu` (`ui/pause_menu.gd`)

`CanvasLayer` en capa 100 con `PROCESS_MODE_ALWAYS`. Esc abre/cierra y hace
`get_tree().paused = true/false`.

Contenido: fondo oscurecido, panel centrado (360 px), título “PAUSA”, botón Reanudar,
lista de slots y botones:

- **Cargar** un slot (`SaveManager.load_game`, esperado con `await`); si va bien, cierra el
  menú.
- **Sobrescribir** el slot con la partida actual.
- **Eliminar** el slot (pide confirmación con `ConfirmDialog`).
- **Guardar como nueva partida**: genera `save_<unix>` y un nombre legible con la fecha.
- **Mostrar/Ocultar controles**: sección plegable con los atajos (F1, F2, Esc, clic,
  arrastre, cámara, zoom y mover paneles).
- **Salir del juego** (`get_tree().quit()`, pide confirmación con `ConfirmDialog`).
- Etiqueta de estado con color (verde/rojo) que se limpia sola a los ~3 s; plural correcto
  en el conteo.

Se refresca al abrirse y cuando `SaveManager` emite `slots_refreshed`.

### 3.7 `ZoomIndicator` (`ui/zoom_indicator.gd`)

`Label` en la esquina inferior derecha. Se conecta a `zoom_changed` de la cámara del grupo
`"main_camera"` y muestra el porcentaje de zoom (100 % por defecto).

### 3.8 `ToastLayer` (`ui/toast_layer.gd`)

Capa de avisos transitorios (capa 105) para eventos críticos: pareja formada, concepción,
rechazo de cortejo, nueva criatura y partida cargada. Escucha `EventLog.critical_event`,
muestra el texto arriba al centro con el color de su categoría durante ~4 s y mantiene
como máximo 4 avisos simultáneos. Se crea desde `EventLogPanel` al arrancar.

## 4. Creación dinámica y paneles

- Hay **una sola instancia** de `SpawnPanel`, declarada en la escena bajo `UI` y
  registrada en el grupo `spawn_panel`. El botón “Crear criatura” la alterna.
- `DebugPanel` y `CreatureListPanel` se crean al arrancar (ocultos) y se añaden a la raíz
  `UI` en diferido. Los tres paneles se ocultan y reutilizan; no se destruyen.
- `CreatureInspector` se recoloca arriba a la derecha tras un frame y al redimensionar la
  ventana, salvo que el usuario lo haya arrastrado.
- Los paneles se elevan al mostrarse para quedar por encima de otros paneles flotantes.

## 5. Sistema visual (`ui/ui_style.gd`)

No hay `Theme` de proyecto. Los paneles se siguen construyendo por código con overrides
inline, pero los valores viven en `UiStyle` (`class_name UiStyle extends RefCounted`):

- **Tokens:** colores de panel/fila/texto/estado, géneros, pareja, dolor, acentos por
  herramienta (debug, spawn, lista, retrato) y colores/etiquetas de las categorías del
  historial (`CATEGORY_*`); tamaños de fuente y botón; radios y márgenes.
- **Helpers:** `panel_style()`, `apply_panel()`, `row_style()`, `apply_margins()`,
  `separator()`, `title_label()`, `section_label()`, `body_label()`, `header()`,
  `button()`, `primary_button()`, `icon_button()`, `close_button()`, `toggle_button()` y
  `show_status()` (estado con color y limpieza automática).
- Los botones tienen estilos `normal`/`hover`/`pressed`/`focus` coherentes.

### 5.1 Modales de confirmación

`ui/confirm_dialog.gd` (`class_name ConfirmDialog extends CanvasLayer`) sustituye a
`ConfirmationDialog` para eliminar el borde de ventana nativo y la posibilidad de
redimensionar. Es un modal propio (capa 110, `PROCESS_MODE_ALWAYS`) con fondo oscurecido,
panel centrado de 360 px con el estilo de `UiStyle`, mensaje con wrap y botones
Cancelar/Confirmar (Confirmar en rojo si `danger`). Esc lo cierra sin afectar al menú de
pausa. API: `ConfirmDialog.ask(host, título, mensaje, texto_confirmar, danger)`.

Al añadir un panel nuevo, usa estos helpers en lugar de repetir `StyleBoxFlat` inline.
