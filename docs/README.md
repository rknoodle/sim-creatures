# Documentación de sim-creatures

Documentación técnica del proyecto **sim-creatures**: un prototipo de simulación de vida
artificial en **Godot 4.7** donde criaturas autónomas gestionan necesidades fisiológicas,
aprenden asociaciones simples, se socializan, cortejan, forman parejas y se reproducen.

> Estado documentado: **10 de diciembre de 2026**, rama `claude-test`, commit `0bcdf56`
> más cambios locales (carga v1 y revisión de UI). La documentación describe el código
> tal cual está; incluye una sección de
> [problemas conocidos](10-desarrollo-y-estado.md#6-problemas-conocidos-y-deuda-técnica)
> con la deuda técnica pendiente.

## Por dónde empezar

| Si quieres… | Lee |
|---|---|
| Entender el proyecto en 5 minutos | [Arquitectura](01-arquitectura.md) |
| Saber cómo funciona una criatura | [Agentes](02-agentes.md) |
| Entender la toma de decisiones y el aprendizaje | [Decisión y aprendizaje](03-decision-y-aprendizaje.md) |
| Entender relaciones, cortejo y apareamiento | [Sistema social](04-sistema-social.md) |
| Saber cómo se mueve el mundo y los objetos | [Mundo y objetos](05-mundo-y-objetos.md) |
| Usar la interfaz y los atajos | [UI y controles](06-ui-y-controles.md) |
| Entender el sistema de retratos por capas | [Retratos](07-retratos.md) |
| Entender el guardado/carga | [Guardado y carga](08-guardado-y-carga.md) |
| Consultar clases, señales y métodos | [Referencia técnica](09-referencia-tecnica.md) |
| Ejecutar, extender o arreglar el proyecto | [Desarrollo y estado](10-desarrollo-y-estado.md) |

## Resumen ejecutivo

- **Motor:** Godot 4.7, renderer Forward+, ventana 1920×1080, física **2D**
  (`CharacterBody2D`, `Area2D`, `NavigationAgent2D`).
- **Escena principal:** `main_world.tscn` con dos agentes de ejemplo (`Kri`, `Noe`),
  una cama, un comedero, cámara libre, navegación y UI.
- **Idea central:** cada criatura (`BaseAgent`) tiene cinco químicos internos
  (`hunger`, `fatigue`, `loneliness`, `pain`, `libido`) que suben o bajan con el tiempo.
  Un selector de acciones híbrido decide qué hacer según prioridades
  (supervivencia → apareamiento → cortejo → socializar → cerebro asociativo).
- **Aprendizaje:** `BrainWeights` guarda pesos acción↔químico; `ReinforcementSystem`
  los ajusta comparando el estado químico antes y después de cada interacción.
- **Vida social:** memoria social con afinidad (−100 a 100) y estados
  `Desconocido → Conocido → Amigo → Pareja`; cortejo entre amigos del sexo opuesto,
  vínculo monógamo y apareamiento con posibilidad de concepción.
- **Persistencia:** `SaveManager` guarda en JSON (`user://saves/`) con múltiples slots,
  incluyendo químicos y tasas, identidad y sprite, `BrainWeights`, `move_speed`, memoria
  social y retratos.
- **Presentación:** retratos compuestos por capas PNG (10 capas) renderizados en un
  `SubViewport` de 512×512; todos los paneles de UI se construyen por código.

## Estructura del repositorio

```
sim-creatures/
├── main_world.tscn / .gd        Escena y script del mundo principal
├── base_agent_template.tscn     Plantilla de criatura (todos sus componentes)
├── portrait_viewport.tscn       SubViewport reutilizable para retratos
├── noxara.tres                  PortraitData suelto (no referenciado)
├── project.godot                Configuración, autoloads, capas, renderer
├── agents/                      BaseAgent y componentes de comportamiento social
├── autoloads/                   Singletons: EventBus, EventLog, ObjectRegistry,
│                                SaveManager, AgentDragger
├── components/                  Componentes genéricos: WanderController, ChemicalMonitor
├── debug/                       Overlays de depuración (2 deprecados, 1 en uso potencial)
├── objects/                     SmartObject base y FoodBowl
├── resources/                   Resources y componente de lógica: ChemicalProfile,
│                                BrainWeights, ActionSelector, ReinforcementSystem,
│                                IdentityData, InteractionDefinition, PortraitData,
│                                ParticleConfig, ActionSnapshot
├── ui/                          Paneles de interfaz construidos por código
│   ├── ui_style.gd              Tokens y helpers visuales compartidos (UiStyle)
│   ├── confirm_dialog.gd        Modal de confirmación propio (ConfirmDialog)
│   └── portrait/                Editor, renderer y viewport de retratos
├── world/                       Boundary (paredes/fondo) y FreeCamera
├── assets/portrait/             10 carpetas de capas PNG (imágenes fuera de Git)
├── _resources/                  Datos de ejemplo de agentes (fuera de Git)
├── _sprites/                    Sprites de ejemplo (fuera de Git)
└── docs/                        Esta documentación
```

> **Nota sobre rutas:** todas las rutas de archivo en esta documentación son relativas a
> la raíz del repositorio, salvo que se indique lo contrario.

## Convenciones del código

- Código, comentarios, nombres de eventos y mensajes de log están **en español**;
  los identificadores de API (clases, señales, propiedades) están **en inglés** en su
  mayoría (`BaseAgent`, `SocialMemory`, `hunger`, `relationship`…). Se mantiene ese estilo.
- La UI se construye **íntegramente por código** (`_build_ui()`); las escenas contienen
  solo contenedores vacíos y scripts. Sin `Theme`: los tokens y helpers viven en
  `ui/ui_style.gd` y se aplican como overrides inline.
- La comunicación entre sistemas usa **señales** y **grupos** (`"agents"`, `"world"`,
  `"main_camera"`), más cinco **autoloads**.
- Los datos configurables viven en **Resources** (`ChemicalProfile`, `IdentityData`,
  `BrainWeights`, `InteractionDefinition`, `PortraitData`, `ParticleConfig`) para poder
  editarlos desde el Inspector y serializarlos.

## Documentos relacionados

- `README.md` (raíz): introducción original del proyecto. Está algo desactualizado
  (menciona una carpeta `scripts/` que no existe; la cámara vive en `world/`).
- `CLAUDE.md`: contexto operativo para Claude; **está versionado**. `docs/progreso.md`
  es un diario local e ignorado por Git.
