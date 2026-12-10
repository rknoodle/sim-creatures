# Decisión y aprendizaje

Este documento cubre el ciclo **químicos → decisión → acción → refuerzo**:

- `resources/chemical_profile.gd` — estado fisiológico.
- `components/chemical_monitor.gd` — señales de umbral.
- `resources/action_selector.gd` — selector híbrido por prioridades.
- `resources/brain_weights.gd` — matriz de pesos asociativos.
- `resources/reinforcement_system.gd` + `resources/action_snapshot.gd` — aprendizaje.
- `agents/decision_maker.gd` — versión antigua, **no usada**.

## 1. `ChemicalProfile`

`Resource` con cinco químicos, todos en rango **[0, 100]**:

| Químico | Campo | Tasa por defecto | Comentario |
|---|---|---|---|
| Hambre | `hunger` | `hunger_rate = 1.0` /s | Siempre sube. |
| Cansancio | `fatigue` | `fatigue_rate = 0.8` /s | Siempre sube. |
| Dolor | `pain` | `pain_rate = -0.3` /s | **Baja** con el tiempo (se cura solo). |
| Líbido | `libido` | `libido_rate = 0.4` /s | Solo sube si `_libido_active` (adulto). |
| Soledad | `loneliness` | `0.9` o `-1.2` /s | Depende de `_is_isolated`. |

La soledad usa `loneliness_isolated_rate` (0.9) cuando no hay compañía y
`loneliness_accompanied_rate` (−1.2, alivio) cuando sí la hay. Quién cuenta como compañía
lo decide `SocialSensor`: **solo una pareja (`PARTNER`) dentro del radio** evita la
subida de soledad (ver [Sistema social](04-sistema-social.md)).

API:

- `tick(delta)` — aplica tasas y recorta a [0, 100].
- `set_libido_active(active)` / `set_isolated(isolated)` — interruptores externos.
- `get_level(name)` / `set_level(name, value)` — por `StringName` (`&"hunger"`, …);
  un nombre desconocido produce `push_error`.
- `to_dict()` / `from_dict(data)` — serialización para el guardado.

## 2. `ChemicalMonitor`

Nodo hijo que observa el `ChemicalProfile` y emite señales al **cruzar** umbrales:

- `critical_threshold = 80`: al llegar o superar, emite la señal del químico una sola vez.
- `normal_threshold = 60`: al bajar de 60 tras haber estado crítico, emite
  `chemical_normalized`.

Químicos monitorizados: `hunger`, `fatigue`, `loneliness`, `pain`. **No incluye líbido**
(por eso `BaseAgent.libido_critical` nunca se emite).

`BaseAgent._physics_process` llama a `_monitor.evaluate()` cada frame; `profile` se inyecta
desde `BaseAgent._ready`.

## 3. `ActionSelector` (selector híbrido)

Se evalúa cada `evaluation_interval` segundos (2,5 s por defecto) y también al forzarlo
(`evaluate_now()`), por ejemplo al hacerse adulto o al cancelar una interacción.

### 3.1 Parámetros

| Export | Default | Significado |
|---|---|---|
| `evaluation_interval` | 2.5 | Periodo de evaluación. |
| `activation_threshold` | 0.2 | Score mínimo para que el cerebro elija algo distinto de vagar. |
| `loneliness_social_threshold` | 60.0 | Soledad a partir de la cual busca socializar. |
| `survival_fatigue_threshold` | 65.0 | Cansancio crítico (prioridad absoluta). |
| `survival_hunger_threshold` | 65.0 | Hambre crítica (prioridad absoluta). |

### 3.2 Niveles de prioridad

Se evalúan **en orden**, y el primero que se cumple decide:

**Nivel 1 — Supervivencia (cansancio primero, luego hambre).**
Si `fatigue ≥ 65`, busca el `SmartObject` más cercano que alivie `fatigue` y emite
`action_chosen("sleep", objeto)`. Si no hay, `no_action_available("sleep")`.
Si `fatigue < 65` pero `hunger ≥ 65`, hace lo mismo con `hunger` → `eat`.

> El orden cansancio → hambre es intencional aunque el hambre tenga tasa mayor.

**Nivel 2 — Apareamiento.**
Si `libido ≥ romance.libido_mating_threshold` (80) **y** la pareja vinculada está a menos de
`2 × bonding_radius`, emite `mating_triggered`.

**Nivel 3 — Cortejo.**
Si `libido ≥ romance.libido_courtship_threshold` (50):

- si ya está cortejando (`COURTING`/`COURTING_ACTIVE`), no hace nada ese ciclo;
- si ya tiene pareja (`bonded_partner != null`), **ignora** el cortejo y cae al nivel 4;
- si no, pide el mejor candidato a `RomanceController._find_best_courtship_candidate()` y
  emite `courtship_target_chosen(candidato)`.

**Nivel 4 — Socializar.**
Si `loneliness ≥ 60`, elige al **agente más cercano** (sin filtrar por relación ni por
género) y emite `social_target_chosen(agente)`.

**Nivel 5 — Cerebro asociativo.**
Calcula `brain.get_best_action(profile)` y su score:

- si score < 0,2 → `action_chosen("wander", null)`;
- si la mejor acción es `wander` → `action_chosen("wander", null)`;
- si no, traduce acción→químico mediante `ACTION_TO_CHEMICAL`
  (`eat→hunger`, `sleep→fatigue`, `wander→loneliness`), busca el objeto más cercano y
  emite `action_chosen(acción, objeto)` o `no_action_available(acción)`.

> El nivel 5 no vuelve a comprobar el umbral de hambre/cansancio: el cerebro puede elegir
> `eat` con hambre baja si el score asociativo es suficiente.

### 3.3 `ACTION_TO_CHEMICAL`

```gdscript
const ACTION_TO_CHEMICAL := {
    &"eat":    &"hunger",
    &"sleep":  &"fatigue",
    &"wander": &"loneliness",
}
```

`BaseAgent` usa este mapa para notificar a `CompanionController` qué necesidad se va a
resolver al iniciar una acción con objeto (eat/sleep).

## 4. `BrainWeights`

`Resource` con una matriz **acciones × químicos**. Un peso positivo indica que la acción
se asocia con aliviar ese químico; negativo, con empeorarlo. Rango [−1, 1].

Valores iniciales:

| Acción | hunger | fatigue | loneliness | pain |
|---|---|---|---|---|
| `eat` | **0.6** | 0.0 | 0.0 | 0.0 |
| `sleep` | 0.0 | **0.6** | 0.0 | 0.1 |
| `wander` | 0.0 | −0.1 | **0.3** | 0.0 |

API:

- `get_weight(action, chemical)` → peso o 0 si no existe.
- `score_action(action, profile)` → `Σ peso × (nivel / 100)`.
- `get_best_action(profile)` → acción con mayor score.
- `adjust(action, chemical, delta_reward)` → suma `delta_reward × LEARNING_RATE` (0,08) y
  recorta a [−1, 1].
- `to_dict()` / `from_dict(data)` → serialización para el guardado; `from_dict`
  superpone los pesos guardados sobre los defaults.

Ejemplo de score con hambre 80, fatiga 10, soledad 0, dolor 0:

```
eat   = 0.6×0.8 + 0×0.1 + 0×0 + 0×0 = 0.48
sleep = 0×0.8 + 0.6×0.1 + 0 + 0.1×0 = 0.06
wander= 0×0.8 − 0.1×0.1 + 0.3×0 + 0 = −0.01
→ eat
```

## 5. `ReinforcementSystem`

Aprende comparando el estado químico **antes y después** de cada interacción con un
objeto.

| Export | Default | Uso |
|---|---|---|
| `relief_threshold` | 5.0 | Cambio mínimo para considerar que hubo alivio real. |

Flujo:

1. `record_before(action, profile)` crea un `ActionSnapshot` con hambre, fatiga, soledad y
   dolor (la líbido **no** se incluye).
2. `evaluate_after(profile)` calcula `delta = nivel_actual − nivel_antes` por químico:
   - `delta ≤ −5` → **recompensa** `reward = |delta| / 100`;
     `brain.adjust(action, chemical, reward)` y emite `reward_applied`.
   - `delta ≥ 0` → **penalización** fija `−0.1`;
     `brain.adjust(action, chemical, −0.1)` y emite `penalty_applied`.
   - `−5 < delta < 0` → no hace nada (zona muerta).
3. Limpia el snapshot.

Con `LEARNING_RATE = 0.08`, una recompensa de 0,6 mueve el peso +0,048; una penalización
mueve el peso −0,008.

Ejemplo con el comedero (`hunger_change = −60`, `fatigue_change = +5`), partiendo de
hambre 80 y fatiga 10:

```
hunger:  80 → 20  delta −60  → reward 0.600 → eat.hunger += 0.048
fatigue: 10 → 15  delta  +5  → penalty      → eat.fatigue −= 0.008
loneliness: sin cambio (+0)  → penalty      → eat.loneliness −= 0.008
pain:       sin cambio (+0)  → penalty      → eat.pain −= 0.008
```

Implicación: **toda** acción con objeto penaliza los químicos que no alivia, aunque el
peso inicial sea 0. Es un sesgo deliberado hacia asociaciones específicas, pero conviene
tenerlo en cuenta al depurar pesos.

## 6. `ActionSnapshot`

`RefCounted` efímero:

- `capture(action, profile)` guarda `action_name`, marca de tiempo (`Time.get_ticks_msec`)
  y los cuatro niveles.
- `compute_deltas(profile)` devuelve un diccionario con los deltas (negativo = alivio).

## 7. Límites del aprendizaje

- Solo se aprende de acciones con `SmartObject` (completadas o canceladas: en la
  cancelación no se llama a `evaluate_after`, así que no se aprende nada).
- El deambular (`wander`) nunca pasa por `record_before`/`evaluate_after`; sus pesos solo
  cambian si el jugador los edita en el panel de debug.
- La matriz no incluye líbido, así que ninguna acción aprende sobre ella.
- El peso `wander → loneliness 0.3` no se corresponde con una reducción real de soledad
  (vagar no reduce soledad; solo la presencia de la pareja lo hace), por lo que es un
  valor inicial heurístico, no aprendido.
- No hay decaimiento (`forgetting`) ni exploración (ε-greedy): los pesos solo se mueven
  con refuerzo o edición manual.

## 8. `DecisionMaker` (legado, no usado)

`agents/decision_maker.gd` implementa un selector anterior y más simple:

- evalúa cada 2 s (configurable), umbral crítico 60;
- busca el químico más alto y el objeto más cercano vía `ObjectRegistry`;
- emite `target_selected(object, chemical)` o `no_target_found(chemical)`.

**No está referenciado** por ninguna escena ni script (verificado con búsqueda en el
repositorio). Fue reemplazado por `ActionSelector`; puede eliminarse o archivarse.
