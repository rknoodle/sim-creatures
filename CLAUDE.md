# CLAUDE.md

Contexto operativo para Claude en este repositorio. La idea central, los sistemas y la
estructura de carpetas están en `README.md`; la documentación detallada por subsistema
está en `docs/README.md`. No repitas esa información.

## Ejecutar y comprobar

- **No hay tests automatizados** (verificado). La comprobación es manual/headless.
- Godot 4.7 no está en `PATH`; en esta máquina el binario verificado es
  `D:/Programas/Godot/Godot_v4.7-stable_win64_console.exe`.
- Arranque headless verificado (exit 0, errores de parseo/compilación visibles):

  ```bash
  "/d/Programas/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path . --quit
  ```

  Debe salir limpio (exit 0, sin errores de script). Los antiguos errores de
  `portrait_editor.gd` (`add_child` duplicado) se corrigieron el 2026-12-10.
- `--check-only --script` **no sirve** aquí (verificado): no carga autoloads y reporta
  falsos `Identifier not found: EventLog`. No lo uses como validación.
- Verificación manual: F5 en el editor (`main_world.tscn`) probando químicos, selección,
  F1/F2/Esc y guardado. Abrir el editor por CLI: sin verificar. `docs/` describe el
  estado real del código.

## Convenciones

- GDScript con **tabs**, UTF-8 y LF (`.editorconfig`, `.gitattributes`).
- **Comentarios, logs, textos de UI y eventos visibles en español**; API en inglés.
- Tipado explícito cuando aporte (`func foo(x: float) -> bool`); `StringName` con
  `&"hunger"` para químicos/acciones; arrays tipados (`Array[StringName]`).
- Nombres: archivos/variables/funciones `snake_case`; clases/Resources `PascalCase`;
  constantes `UPPER_SNAKE`; señales en pasado (`action_chosen`, `bonding_completed`).
- UI **por código** (`_build_ui()`), sin escenas de UI ni `Theme`. Usa los tokens y
  helpers de `ui/ui_style.gd` (`UiStyle.apply_panel`, `separator`, `section_label`,
  `button`, `close_button`, `show_status`...) en lugar de duplicar `StyleBoxFlat` inline.
  `project.godot` usa stretch `canvas_items` sobre 1920×1080.
- Paneles flotantes: añádelos a la raíz `UI` (nunca a un `MarginContainer`) y alterna
  visibilidad con `EventLogPanel._toggle_panel()`.
- Confirmaciones: usa `ConfirmDialog.ask(...)` (`ui/confirm_dialog.gd`), no
  `ConfirmationDialog`: el nativo tiene borde de ventana y se puede redimensionar.
- Comunicación por señales, grupos (`agents`, `world`, `main_camera`) y autoloads.
  Eventos de jugador con `EventLog.push()`; depuración con `print()`.
- Sin `InputMap`: atajos por `keycode` (`F1`, `F2`, `Esc`).

## Trampas y reglas del proyecto

- **Versiona los `.uid`** junto a cada script (47 en Git). No los borres, renombres ni
  edites a mano: Godot resuelve recursos y autoloads con ellos.
- `.tscn`/`.tres`: edítalos con el editor; si lo haces a mano, conserva `uid`/
  `ext_resource` y verifica en headless. `project.godot` referencia autoloads y escena por UID.
- **Assets:** trabaja con `_resources/` y `_sprites/` (assets propios, ignorados a
  propósito). `assets/` es solo plantilla/placeholder. No propongas versionarlos.
- `CLAUDE.md` **se versiona** (contexto operativo compartido). `docs/progreso.md` es local
  y está en `.gitignore`; no se versiona.
- **No uses como referencia**: `agents/decision_maker.gd` (legado; el vigente es
  `ActionSelector`), `debug/*_debug_overlay_(deprecated).gd`,
  `debug/social_debug_overlay.gd`, `ui/inspector_anchor.gd`, `noxara.tres`. El `.tmp` de
  la raíz es basura: no lo reutilices ni lo commitees.
- **SaveManager/JSON:** agentes por nombre, `relationship` entero, retratos por índice de
  variante. Cambia campos de forma compatible (defaults). La carga funciona (formato v1,
  2026-12-10): usa `res://base_agent_template.tscn`, `BaseAgent.is_runtime_spawned`
  distingue preset de runtime, los presets se emparejan por nombre y los saves sin
  `format_version` van por el camino legacy. Persiste `BrainWeights` (superpuesto sobre
  defaults), tasas químicas, `move_speed`, `start_age`, identidad configurable y
  `sprite_path` (solo texturas con `resource_path`). No persiste el estado del mundo
  (objetos, máquina de estados, flags).
- **Jolt** es física 3D en un juego 2D: residual, no afecta. Igual D3D12.
- `BaseAgent._validate_setup()` exige todos los nodos hijos: al añadir/quitar componentes
  actualiza `base_agent_template.tscn`, instancias y asserts.
- Deuda de UI conocida (retratos con `UPDATE_ALWAYS`, edición unilateral de pareja en
  Debug, slider de escala que no reajusta radios) en `docs/10-desarrollo-y-estado.md`; no
  la arregles sin pedirlo.

## Flujo de trabajo

Sigue siempre este orden. No avances de paso sin mi confirmación.

1. **Proponer**: ante una petición, resume qué cambiarías y por qué, sin
   tocar archivos. Si hay varias opciones razonables, preséntalas con sus
   pros y contras.
2. **Planear**: una vez elegida la propuesta, escribe un plan con los archivos
   a modificar y el orden de los cambios. Espera mi aprobación.
3. **Resolver dudas**: haz tus preguntas antes de implementar, todas juntas.
   No supongas respuestas ni decidas por tu cuenta.
4. **Aplicar**: implementa solo lo aprobado en el plan. Si surge algo fuera del
   plan, detente y avísame en vez de ampliar el alcance.
5. **Documentar**: al terminar, actualiza `docs/` y `README.md` si el cambio
   afecta lo que describen. Actualiza este CLAUDE.md solo si cambió algo que
   Claude necesita saber en cada sesión (comandos, convenciones, trampas).
   Dime qué archivos de documentación tocaste.

Para cambios triviales (typos, renombrar una variable) puedes saltar los pasos
1 a 3, pero avísame.

## Reglas permanentes

- Cambios pequeños y acotados; sigue los patrones existentes.
- No añadas dependencias/addons, no refactorices ni renombres en masa sin pedirlo; no
  arregles código no relacionado.
- No toques assets privados ni hagas commit/push salvo petición expresa.
- Responde en español; escribe los mensajes de commit en inglés.

## Dudas por resolver

- ¿Se pueden eliminar `decision_maker.gd`, los overlays deprecados y el `.tmp`, o se
  conservan por historial?
- ¿El área de spawn de `SpawnPanel` fuera del `Boundary` es intencional?
- ¿Jolt/D3D12 son configuración intencional o residuo que se puede limpiar?
