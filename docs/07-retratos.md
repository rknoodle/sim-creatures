# Sistema de retratos por capas

Las criaturas pueden tener un retrato compuesto por hasta diez capas PNG (cabello, cabeza,
ojos, boca…), renderizado en un `SubViewport` y aplicado al `Sprite2D` del agente.

Archivos:

- `resources/portrait_data.gd`, `resources/portrait_layer_data.gd`
- `ui/portrait/portrait_renderer.gd`, `ui/portrait/portrait_viewport.gd`,
  `ui/portrait/portrait_editor.gd`
- `agents/agent_portrait.gd`, `portrait_viewport.tscn`
- `assets/portrait/` (imágenes)
- Serialización en `autoloads/save_manager.gd`

## 1. Modelo de datos

### 1.1 `PortraitLayerData`

`Resource` que describe una capa:

| Propiedad | Tipo | Default | Uso |
|---|---|---|---|
| `texture` | `Texture2D` | `null` | Imagen de la capa. |
| `color` | `Color` | blanco | Tinte (`modulate`). |
| `offset` | `Vector2` | (0,0) | Desplazamiento en píxeles del lienzo 512×512. |
| `visible` | `bool` | `true` | Visibilidad. |

`duplicate_layer()` devuelve una copia independiente.

### 1.2 `PortraitData`

`Resource` con un diccionario `layers: { StringName → PortraitLayerData }`.

Orden de renderizado, **de atrás hacia delante**:

```gdscript
const LAYER_NAMES = [
    &"hair_back",   &"head",  &"ear",   &"horn",   &"face_detail",
    &"eye",         &"nose",  &"mouth", &"eyebrow", &"hair_front",
]
```

Etiquetas en español (`LAYER_LABELS`): Cabello (fondo), Cabeza, Orejas, Cuernos, Detalle
facial, Ojos, Nariz, Boca, Cejas, Cabello (frente).

`_init()` garantiza que exista una `PortraitLayerData` por cada capa (aunque esté vacía).

### 1.3 Descubrimiento de variantes

`PortraitData` escanea una sola vez por ejecución (`static var layer_paths`) las carpetas
de `res://assets/portrait/`:

| ID de capa | Carpeta real |
|---|---|
| `hair_back` | `hair (background)/` |
| `head` | `head/` |
| `ear` | `ear/` |
| `horn` | `horn/` |
| `face_detail` | `face detail/` |
| `eye` | `eye/` |
| `nose` | `nose/` |
| `mouth` | `mouth/` |
| `eyebrow` | `eyebrow/` |
| `hair_front` | `hair (front)/` |

- Acepta `.png` y `.png.remap` (para builds exportados).
- Ordena alfabéticamente/numericamente (`00.png`, `01.png`, …).
- `get_paths_for(layer)` es **estático** y devuelve las rutas disponibles.
- `get_layer(name)` crea la capa vacía si no existe.
- `duplicate_portrait()` copia todas las capas.

### 1.4 Inventario actual de assets

| Carpeta | Variantes |
|---|---|
| `ear` | 2 |
| `eye` | 9 |
| `eyebrow` | 3 |
| `face detail` | 3 |
| `hair (background)` | 2 |
| `hair (front)` | 5 |
| `head` | 5 |
| `horn` | 4 |
| `mouth` | 5 |
| `nose` | 3 |
| **Total** | **41 PNG** |

> Las imágenes **no están versionadas**: `.gitignore` ignora
> `assets/portrait/**/*.png` y `*.import`, y solo conserva los `.gitkeep` de cada carpeta.
> Para que los retratos funcionen hay que aportar localmente las imágenes con el
> nombrado `00.png`, `01.png`, etc.

## 2. Pipeline de renderizado

```
IdentityData.portrait (PortraitData)
        │
        ▼
AgentPortrait (Node del agente)
        │ apply(data)
        ▼
PortraitViewport (SubViewport 512×512, transparente, UPDATE_ONCE)
        │
        ▼
PortraitRenderer (Node2D)
        └── 10 × Sprite2D, uno por capa, en orden de LAYER_NAMES
              texture  = layer.texture
              modulate = layer.color
              position = layer.offset
              visible  = layer.visible && texture != null
              centered = false
        │
        ▼
viewport.get_texture()
        │
        ▼
Sprite2D del agente (sobrescribe cualquier sprite_texture previo)
```

### 2.1 `PortraitRenderer`

- En `_ready()` reconstruye la pila de `Sprite2D` (uno por capa, `centered = false`,
  filtro linear).
- `apply_portrait(data)` y `refresh()` actualizan todas las capas.
- `refresh_layer(name)` actualiza solo una (lo usa el editor).
- El **orden de los hijos** determina el z-order: la última capa del array
  (`hair_front`) se dibuja encima.

### 2.2 `PortraitViewport`

`SubViewport` de 512×512, fondo transparente y `render_target_update_mode = ONCE`: el
retrato es estático, así que se renderiza solo al aplicar cambios. `apply_portrait(data)`
y `refresh_layer(name)` delegan en el renderer y vuelven a pedir un render.
`portrait_viewport.tscn` empaqueta viewport + renderer y se instancia dentro de cada
agente.

### 2.3 `AgentPortrait`

- `target_display_size = 57` px: tamaño visual deseado en el mundo (los sprites originales
  eran 114×114 a escala 0.5).
- En `_ready()`, espera un frame y aplica `identity.portrait` si existe.
- `apply(data)`:
  1. aplica el retrato al viewport;
  2. espera **dos** frames para que el `SubViewport` renderice;
  3. asigna `viewport.get_texture()` al `Sprite2D` del padre;
  4. calcula la escala `57 / (512 × body_scale)` para compensar el `scale` del nodo raíz;
  5. pone `centered = true`;
  6. actualiza el radio de `SelectionComponent` a `28,5 / body_scale` unidades locales y
   el grosor de línea a `2,0 / body_scale`, para que el anillo mida siempre 57 px de
   diámetro y 2 px de grosor en pantalla sea cual sea la escala; además lo desplaza al
   centro del contenido opaco del retrato (útil si el arte no está centrado en el
   lienzo 512×512).
- `refresh_layer(name)` refresca una capa y vuelve a aplicar la textura.

> `IdentityData.sprite_texture` también puede asignar una textura al `Sprite2D` en
> `BaseAgent._ready`, pero `AgentPortrait` la sobrescribe con el retrato compuesto al
> cabo de unos frames. Si el agente no tiene `PortraitData` aplicable, se conserva la
> textura plana.

## 3. Editor de retratos (`PortraitEditor`)

Panel reutilizable (520 px de ancho) usado en `SpawnPanel` y `DebugPanel`. Recibe un
`PortraitData` con `load_portrait(data)` y emite `portrait_changed(data)` en cada cambio.

Distribución:

- **Columna izquierda**
  - Vista previa de 180×180 que muestra la textura del `SubViewport` 512×512.
  - Instrucción: arrastrar la vista previa mueve la **capa activa**; el movimiento se
    escala por `512 / 180`.
  - Botón “Centrar capa activa”.
  - “Aleatorio”: elige una variante aleatoria por capa, color aleatorio y offset 0.
  - “Limpiar todo”: quita texturas y colores, deja todo visible.
- **Columna derecha**
  - Lista de capas en orden **inverso** (primero las de delante).
  - Por capa: checkbox de visibilidad, nombre que la marca como activa, fila de
    miniaturas de variantes (incluye “Ninguno”) y selector de color HSV con reset.
  - Vínculos de color puntuales:
    - `ear` ↔ `head` (“Mismo color que la Cabeza”);
    - `hair_front` ↔ `hair_back`;
    - `hair_back` ↔ `hair_front`.
    El check copia el color en ese momento y se desactiva (no es un vínculo continuo).

La capa activa se resalta con un fondo azulado. El editor permite capas sin textura
(se renderizan invisibles).

## 4. Guardado y carga de retratos

### 4.1 Como `.tres`

`DebugPanel` ofrece:

- **Guardar retrato (.tres)** → `FileDialog` de guardado sobre `res://`, nombre
  sugerido `<nombre>_portrait.tres`, `ResourceSaver.save(portrait, path)`.
- **Cargar retrato (.tres)** → `FileDialog` de apertura, valida que sea
  `PortraitData`, lo asigna a `identity.portrait`, refresca el editor y el agente.

### 4.2 En la partida (`SaveManager`)

Cada capa se serializa con:

```json
"hair_front": {
  "variant_index": 3,
  "color_r": 1.0, "color_g": 0.8, "color_b": 0.2, "color_a": 1.0,
  "offset_x": 0.0, "offset_y": 0.0,
  "visible": true
}
```

- `variant_index` se obtiene comparando la textura de la capa con cada textura cargada de
  `PortraitData.get_paths_for(layer)`; `-1` significa “sin textura”.
- Al cargar se reconstruye el `PortraitData` y se aplica al `AgentPortrait` del agente.

Limitaciones:

- Si la textura no proviene de las carpetas escaneadas, no se puede guardar su variante
  (queda `-1`).
- Si cambia el número u orden de archivos en disco, los índices guardados apuntan a otra
  variante.
- La comparación depende de que `load(path)` devuelva la misma instancia de recurso
  cacheada; es equivalente por referencia, no por contenido.

## 5. Recursos de ejemplo

- `_resources/kri_portrait.tres` y `_resources/noe_portrait.tres`: retratos completos de
  los agentes de la escena principal (fuera de Git).
- `_resources/agent_02_portrait.tres`: retrato vacío (placeholder).

## 6. Cómo añadir una capa nueva

1. Añade el ID a `PortraitData.LAYER_NAMES` (en la posición de z-order correcta) y una
   etiqueta en `LAYER_LABELS`.
2. Crea la carpeta correspondiente en `assets/portrait/` con los PNG (`00.png`, …).
3. Si el nombre de la carpeta no coincide con el ID, añade la traducción en
   `_initialize_layer_paths()`.
4. El renderer, el editor y el guardado se adaptan automáticamente: recorren
   `LAYER_NAMES`.

## 7. Rendimiento y notas

- Cada agente instancia su propio `SubViewport` 512×512, pero usa `UPDATE_ONCE`: solo
  renderiza cuando cambia el retrato (carga, edición o creación). El preview del editor
  funciona igual.
- Las texturas de 512×512 se escalan a 57 px en pantalla; el filtro es linear.
- No hay animación de parpadeo/expresiones ni capas condicionales por estado.
