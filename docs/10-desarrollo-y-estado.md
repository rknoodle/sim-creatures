# Desarrollo y estado del proyecto

## 1. Requisitos y ejecución

- **Godot Engine 4.7** (o una versión compatible con `config/features = ["4.7", "Forward Plus"]`).
- Windows con driver D3D12 (configurado), aunque el proyecto es 2D y debería funcionar con
  cualquier backend.
- Abrir la carpeta del proyecto en Godot y ejecutar con **F5** (escena principal:
  `main_world.tscn`).

No hay scripts de build, tests ni CI. El proyecto se ejecuta directamente desde el editor.

> `project.godot` declara Jolt Physics para físicas **3D**; el juego usa física 2D, por lo
> que esa configuración no tiene efecto práctico (probablemente residual).

## 2. Contenido no versionado (importante)

`.gitignore` excluye deliberadamente:

```
/_resources/          # perfiles, cerebros, identidades y retratos de ejemplo
/_sprites/            # sprites de ejemplo (Kri, Noe, pan, cama, suelo)
/assets/portrait/**/*.png
/assets/portrait/**/*.import
```

Consecuencias en un clon limpio:

- `main_world.tscn` referencia `_sprites/*.png` y `_resources/*.tres` que **no existen**;
  la escena mostrará recursos faltantes y los agentes de ejemplo no tendrán sprite,
  perfil, cerebro ni retrato.
- `assets/portrait/` solo conserva las carpetas con `.gitkeep`; no habrá variantes de
  retrato hasta aportar las imágenes (`00.png`, `01.png`, …).

Es una decisión consciente del proyecto (assets privados). Quien clone el repositorio debe
aportar esos archivos localmente. No propongas versionarlos.

## 3. Configuración del proyecto

| Ajuste | Valor |
|---|---|
| Nombre | `sims-creatures` |
| Escena principal | `main_world.tscn` |
| Features | Godot 4.7, Forward+ |
| Ventana | 1920×1080 |
| Capas físicas | `world`, `agents ` |
| Física 3D | Jolt (sin uso) |
| Driver Windows | `d3d12` |
| Autoloads | ObjectRegistry, EventBus, EventLog, SaveManager, AgentDragger |
| Input Map | vacío (keycodes directos) |

## 4. Convenciones de código

- **GDScript con tabs**, UTF-8 (`.editorconfig`), normalización LF (`.gitattributes`).
- Nombres de API en inglés; comentarios, logs y textos de UI en español.
- Los `Resource` llevan `class_name` y se editan desde el Inspector.
- Los nodos hijos se obtienen con `@onready` y se validan con `assert` en
  `_validate_setup()`.
- La UI se construye en `_build_ui()` con `StyleBoxFlat` inline; no hay escenas de UI ni
  tema global.
- Las rutas a otros nodos usan accesores (`agent.memory`, `agent.romance`) cuando existen,
  aunque en varios componentes se accede a miembros privados (`_state`, `_wander`,
  `_nav_agent`).

## 5. Cómo extender el proyecto

### 5.1 Añadir un objeto interactivo

1. `Area2D` + `objects/smart_object.gd`.
2. `InteractionDefinition` con duración y cambios (negativos = alivio).
3. `CollisionShape2D` y `Sprite2D`.
4. Colocarlo dentro del `NavigationRegion2D`.

El alta en `ObjectRegistry` es automática. Ver
[Mundo y objetos §8](05-mundo-y-objetos.md#8-cómo-añadir-un-objeto-interactivo).

### 5.2 Añadir una criatura desde la escena

1. Instanciar `base_agent_template.tscn`.
2. Asignar `identity`, `chemical_profile` y `brain` (o dejar los defaults de la plantilla).
3. Opcional: ajustar `move_speed`, `start_age` y parámetros de `RomanceController`.

### 5.3 Añadir una capa de retrato

1. Añadir el ID a `PortraitData.LAYER_NAMES` y `LAYER_LABELS`.
2. Crear `assets/portrait/<carpeta>/` con PNGs numerados.
3. Si el ID no coincide con la carpeta, mapearlo en `_initialize_layer_paths()`.

El renderer, editor y guardado se adaptan solos.

### 5.4 Añadir un químico

Actualmente un químico está “cableado” en varios sitios. Para añadir uno hay que tocar:

1. `ChemicalProfile` (campo, tasa, `get_level`, `set_level`, `tick`, `to_dict`,
   `from_dict`).
2. `ChemicalMonitor` (`CHEMICALS`, señales, `_is_critical`, `_emit_critical`).
3. `BaseAgent` (señal y reemisión, si aplica).
4. `ActionSelector` (mapeo y lógica de prioridad).
5. `BrainWeights` (columna en cada acción) y `ActionSnapshot`.
6. `ReinforcementSystem` (si debe aprender).
7. `SocialSensor`/`CompanionController` si participa en aislamiento/acompañamiento.
8. `InteractionDefinition` si los objetos pueden alterarlo.
9. `ObjectRegistry` si hay objetos que lo alivien.
10. UI: `CreatureInspector`, `DebugPanel` y `SpawnPanel`.

Conviene extraer listas/constantes compartidas antes de añadir más químicos.

### 5.5 Añadir una acción

1. Añadir la acción a `BrainWeights.weights` (con pesos por químico).
2. Añadirla a `ActionSelector.ACTION_TO_CHEMICAL` si tiene objeto asociado.
3. Crear/mapear un objeto que aplique el efecto.
4. Actualizar `DebugPanel` (`ACTIONS`, `ACTION_LABELS`) y los overlays si se usan.
5. Si la acción no es de objeto (p. ej. `wander`), manejarla explícitamente en
   `ActionSelector` y `BaseAgent`.

### 5.6 Añadir un panel de UI

Seguir el patrón existente: `extends PanelContainer`, `_build_ui()` en `_ready()`,
`hide()` inicial, arrastre con `_gui_input`, y creación desde `EventLogPanel` o la escena.
Usa los helpers de `UiStyle` (`apply_panel`, `separator`, `section_label`, `button`,
`close_button`, `show_status`...) en lugar de repetir `StyleBoxFlat` inline. Si necesita
el agente seleccionado, suscribirse a `EventBus.creature_selected` / `creature_deselected`.
Añádelo a la raíz `UI`, nunca a un `MarginContainer`, y alterna visibilidad con
`_toggle_panel()`.

## 6. Problemas conocidos y deuda técnica

Ordenados por impacto. Las referencias son orientativas (líneas del estado actual).

### Críticos

Ninguno pendiente.

1. ~~**La carga de partidas está rota.**~~ **Resuelto (2026-12-10).**
   - La carga usa `res://base_agent_template.tscn`; `is_spawned` refleja el flag real
     `BaseAgent.is_runtime_spawned`; los presets se emparejan por nombre y las criaturas
     de runtime se eliminan antes de reconstruir.
   - Formato con `format_version` (v1); los saves sin versión usan el camino legacy.
   - Quedan limitaciones no críticas (estado del mundo, saves legacy, nombres
     duplicados). Ver [Guardado y carga §6](08-guardado-y-carga.md#6-limitaciones-conocidas).

### Altos

2. ~~**El área de spawn cae fuera del mundo.**~~ **Resuelto (2026-12-10).**
   `SpawnPanel` usa por defecto (−560,−310)–(640,330), dentro del `Boundary`.
3. ~~**El guardado no conserva el aprendizaje ni la configuración.**~~ **Resuelto
   (2026-12-10).** Se persisten `BrainWeights`, tasas químicas, `move_speed`,
   `start_age`, `body_scale_range`, el multiplicador de cortejo y `sprite_path`.

### Medios

4. **Llamada a un método inexistente.**
   `SocialSensor._on_area_entered()` llama a `_romance.begin_courtship()`, que no existe
   en `RomanceController` (`agents/social_sensor.gd:70`). La condición es casi imposible,
   pero es código roto.
5. ~~**Lista de relaciones del inspector puede desincronizarse.**~~ **Resuelto
   (2026-12-10).** Se reconstruye cuando cambia el conjunto o el orden por afinidad, y el
   desplegable se cierra al cambiar de criatura.
6. ~~**`SubViewport` de retrato siempre activo.**~~ **Resuelto (2026-12-11).** Los
   viewports de agente y el preview del editor usan `UPDATE_ONCE` y re-renderizan solo al
   cambiar.
7. **Edición unilateral de pareja en debug.**
   Elegir `Pareja` en el `DebugPanel` solo actualiza el agente seleccionado; no crea el
   vínculo recíproco ni actualiza la memoria del otro (`ui/debug_panel.gd:754-769`).
8. **El slider de escala corporal no actualiza radios.**
   `DebugPanel` cambia `scale` directamente sin reajustar `SocialSensor.detection_radius`
   ni `SelectionComponent.indicator_radius` (`ui/debug_panel.gd:224-231`).

### Bajos (limpieza)

9. **Código y recursos sin uso:**
   - Señales nunca emitidas: `courtship_attempt_started`, `partner_found`, `partner_lost`,
     `libido_critical`.
   - Exports sin uso: `bonding_affinity_rate`, `bonding_relief_rate`,
     `FreeCamera.drag_threshold`.
   - Métodos sin uso: `SocialMemory.try_restore_pending()`,
     `RomanceController.try_begin_courtship()`,
     `RomanceController.has_eligible_courtship_candidate()`,
     `BaseAgent._on_creature_selected()`.
10. ~~**`SpawnPanel` duplicado en la escena.**~~ **Resuelto (2026-12-10).** Hay una sola
    instancia en la escena (grupo `spawn_panel`) y el botón del historial la alterna.
11. ~~**El primer clic en Debug no muestra el panel de debug.**~~ **Resuelto (2026-12-10).**
    Debug y Lista se crean al arrancar (ocultos); el botón alterna visibilidad desde el
    primer clic y F1/F2 funcionan desde el inicio.
12. **`Libido` sin monitor de umbral.**
    `BaseAgent.libido_critical` nunca se emite porque `ChemicalMonitor` no incluye líbido.
13. ~~**`CreatureInspector` refresca la lista de relaciones dos veces.**~~ **Resuelto
    (2026-12-10).**
14. **README desactualizado.**
    Menciona una carpeta `scripts/` para la cámara; la cámara está en `world/`.
15. **Recursos faltantes en clones limpios** (ver §2).
16. **Criaturas eliminadas dejan referencias.**
    `CreatureListPanel` hace `queue_free()` sin limpiar la memoria social de los demás ni
    `bonded_partner`; los chequeos `is_instance_valid()` evitan errores en la mayoría de
    rutas, pero quedan entradas huérfanas.

## 7. Observaciones de diseño

- **Acoplamiento por miembros privados:** `CompanionController`, `AgentDragger` y
  `BaseAgent` acceden a `_state`, `_wander`, `_nav_agent`, `_particles` de otros objetos.
  Funciona, pero complica refactorizaciones y tests.
- **Duplicación de listas de químicos:** aparecen en `ChemicalProfile`, `ChemicalMonitor`,
  `ActionSelector`, `ActionSnapshot`, `BrainWeights`, `SocialSensor`, `CompanionController`,
  `CreatureInspector`, `DebugPanel` y `SpawnPanel`.
- **Lógica de negocio en Resources:** `ActionSelector` y `ReinforcementSystem` son `Node`
  con `class_name` dentro de `resources/`; el nombre de carpeta no refleja que contienen
  lógica.
- **Dos vías de selección** (cámara y `SelectionComponent`) generan posibles dobles
  emisiones; la UI es idempotente, pero conviene unificar.
- **Tiempo real vs tiempo de juego:** la antigüedad social usa `Time.get_unix_time_from_system()`
  y no se detiene al pausar.

## 8. Trabajo futuro ya previsto

- **Genética y descendencia:** la concepción (`mating_ready`) está implementada, pero no
  se crean crías. `main_world.gd` imprime “listo para genética”; falta herencia de
  identidad, químicos, cerebro y retrato.
- ~~**Limpieza:** eliminar código muerto y el `.tmp`.~~ **Hecho (2026-12-11):**
  eliminados `decision_maker.gd`, los overlays deprecados, `inspector_anchor.gd`,
  `noxara.tres` y el `.tmp`.
- **Persistencia del mundo:** objetos (reservas), estado de la máquina de estados y
  flags como `_libido_active` / `_is_isolated`.
- **Muerte/vejez:** no existen; podrían añadirse etapas y causas.
- ~~**Rendimiento de retratos:** renderizado bajo demanda.~~ **Hecho (2026-12-11).**
- **Tests:** no hay ninguno; los sistemas con lógica pura (`BrainWeights`,
  `ChemicalProfile`, `SocialMemory`, `ActionSnapshot`) son los candidatos más sencillos
  para pruebas unitarias.
- **Consolidar constantes** de químicos/acciones en un único recurso o script de
  configuración.

## 9. Cómo verificar cambios

Al no haber tests, la verificación es manual:

1. Abrir el proyecto en Godot 4.7 y ejecutar `main_world.tscn`.
2. Comprobar que Kri y Noe deambulan, comen del pan y duermen en la cama (con
   `_resources`/`_sprites` presentes).
3. UI: F1/F2 funcionan desde el primer frame; Debug abre el panel al primer clic; los paneles
   aparecen en posiciones distintas; el inspector se recoloca al redimensionar; al
   seleccionar una criatura se ve el anillo de selección.
4. Seleccionar una criatura (clic o F2) e inspeccionar químicos/relaciones; cambiar de
   criatura y comprobar que el desplegable de relaciones se cierra y no se desincroniza.
5. Crear una criatura desde Crear criatura: debe aparecer dentro del `Boundary`; el estado
   de confirmación se limpia solo y el formulario se resetea.
6. Forzar estados desde `DebugPanel` (F1): subir libido y afinidad para probar cortejo y
   apareamiento.
7. Probar guardado/carga desde `PauseMenu` (Esc): crear una criatura, modificar su
   cerebro/tasas/escala desde F1, guardar, cargar y comprobar que no hay duplicados y que
   se conservan sprite, escala, cerebro, tasas y `move_speed`.
8. Probar borrar criatura, borrar partida y salir: deben pedir confirmación.
9. Revisar el historial de eventos (esquina inferior izquierda) para seguir el flujo y
   probar el escalado redimensionando o maximizando la ventana.
10. Probar los filtros del historial (Todo/Social/Romance/Sistema/Debug), el plegado y
    los colores por categoría; comprobar los avisos críticos arriba al centro.
11. Abrir la sección Controles del menú de pausa y comprobar la lista de atajos.
12. Crear, cargar y editar retratos y comprobar que siguen renderizándose con
    `UPDATE_ONCE`; el panel Debug debe refrescar cabecera y edad sin pisar los sliders.
