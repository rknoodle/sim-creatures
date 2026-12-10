# Sistema social

Cubre las relaciones entre criaturas:

- `agents/social_memory.gd` — memoria, afinidad y estados de relación.
- `agents/social_sensor.gd` — detección de agentes cercanos y aislamiento.
- `agents/romance_controller.gd` — cortejo, pareja y apareamiento.
- `agents/companion_controller.gd` — acompañamiento entre parejas.

## 1. `SocialMemory`

Nodo hijo de cada agente. Almacena lo que ese agente sabe de los demás.

### 1.1 Modelo de datos

```gdscript
enum Relationship { STRANGER, ACQUAINTANCE, FRIEND, PARTNER }

social_memory = {
    instance_id: {
        "name":         String,
        "affinity":     float,          # −100 … 100
        "relationship": Relationship,
        "met_at_unix":  float,          # tiempo real del sistema
    },
}
```

La clave es el `instance_id` del nodo, **no el nombre**. Por eso el guardado persiste los
nombres y la carga reconstruye las claves con los nuevos IDs.

### 1.2 Afinidad

| Constante / export | Valor | Uso |
|---|---|---|
| `AFFINITY_MIN` / `AFFINITY_MAX` | −100 / 100 | Rango. |
| `AFFINITY_BASE` | 0 | Valor inicial. |
| `ACQUAINTANCE_THRESHOLD` | 10 | Pasa a `ACQUAINTANCE`. |
| `FRIEND_THRESHOLD` | 40 | Pasa a `FRIEND`. |
| `affinity_gain_cooldown` | 30 s | Bloquea **ganancias** positivas tras ciertos eventos. |
| `affinity_gain_per_contact` | 2.0 /s | Tasa de ganancia al socializar. |

Reglas:

- `adjust_affinity(id, delta)`: si `delta > 0` y hay cooldown activo, se ignora. Los
  cambios negativos **siempre** se aplican. Recorta y recalcula la relación.
- `adjust_affinity_direct(id, delta)`: ignora el cooldown; se usa solo para eventos
  discretos (cortejo y apareamiento).
- `_recalculate_relationship()`: `PARTNER` es permanente y no se degrada; el resto se
  recalcula por umbrales (≥40 Amigo, ≥10 Conocido, si no Desconocido).
- `start_affinity_cooldown(id)`: fija el cooldown en 30 s; `_process` lo decrementa.
- `get_acquaintance_time(id)` devuelve segundos desde `met_at_unix` usando el reloj real
  (`Time.get_unix_time_from_system()`), no el tiempo de juego. Se persiste al guardar.

### 1.3 API

| Método | Descripción |
|---|---|
| `initialize_for(agent)` | Guarda la referencia al dueño. |
| `meet(agent)` | Registra un agente nuevo (`STRANGER`, afinidad 0) y emite `new_agent_met`. Devuelve `true` si era nuevo. |
| `adjust_affinity(id, delta)` / `adjust_affinity_direct(id, delta)` | Modifica afinidad (con/sin cooldown). |
| `get_affinity(id)` / `get_relationship(id)` / `get_entry(id)` / `has_agent(id)` | Consultas. |
| `set_relationship(id, relationship)` | Fuerza el estado (usado para `PARTNER`). |
| `get_partner_id()` | Primer `PARTNER` o −1. |
| `get_most_affine_id()` | ID con mayor afinidad. |
| `clear()` | Vacía memoria y cooldowns; conserva `pending_restore`. Se usa al cargar. |

Señales: `affinity_changed(agent_id, new_affinity)`,
`new_agent_met(agent_id, agent_name)`, `relationship_changed(agent_id, new_relationship)`.

### 1.4 Reconciliación tras cargar

- `pending_restore: Array` guarda entradas `{name, affinity, relationship, met_at_unix}`
  del guardado.
- Al cargar, `BaseAgent.reset_runtime_state()` llama a `SocialMemory.clear()` (vacía la
  memoria de la sesión actual sin tocar `pending_restore`) y después
  `SaveManager._reconcile_relationships()` aplica el guardado.
- `try_restore_pending(agent)` aplica la entrada que coincide por nombre. **Actualmente
  no se llama desde ningún sitio**: `SaveManager._reconcile_relationships()` hace la
  reconciliación directamente (ver [Guardado y carga](08-guardado-y-carga.md)).

## 2. `SocialSensor`

`Area2D` hija del agente. Detecta a otras criaturas y decide si el agente está
“acompañado”.

- `detection_radius = 120` por defecto; **la plantilla lo pone en 300**.
- `isolation_grace_period = 4.0` s: tiempo sin compañía antes de marcar aislamiento.
- Crea su propio `CollisionShape2D` circular en `_ready`.
- `collision_layer = 2`, `collision_mask = 2`, `monitoring` y `monitorable` activos.
  Al estar todos los sensores en la capa 2, se detectan sensores de otros agentes, no
  cuerpos físicos.
- `_agents_in_range` mantiene la lista de agentes presentes.
- Al entrar un área: `memory.meet(other)` (evento “X conoció a Y”) y, si era nuevo,
  registra en el historial.
- `_recalculate_known_companions()`: **solo cuenta como compañía a `PARTNER`**. Conocidos
  y amigos no detienen pasivamente la subida de soledad; eso fuerza a socializar hasta
  consolidar una pareja.
- Si hay al menos una pareja en rango: `isolation_timer = 0` y
  `profile.set_isolated(false)`; si no, tras 4 s se marca `set_isolated(true)`.

> Código latente: `_on_area_entered` llama a `_romance.begin_courtship()` si
> `_romance.is_courting and _romance.current_partner == null`, pero
> `RomanceController` **no tiene** el método `begin_courtship()`. La condición es
> prácticamente imposible (al cortear siempre se asigna `current_partner`), así que la
> rama no se ejecuta, pero es un error que conviene limpiar.

## 3. `RomanceController`

Nodo hijo. Separa **cortejo entre amigos** de **apareamiento entre parejas**.

### 3.1 Parámetros

| Export | Default | En `base_agent_template.tscn` | Uso |
|---|---|---|---|
| `libido_courtship_threshold` | 50 | — | Líbido mínima para cortejar. |
| `libido_mating_threshold` | 80 | — | Líbido mínima para aparearse. |
| `courtship_duration` | 5.0 s | **2.0 s** | Duración del cortejo en rango. |
| `courtship_success_chance` | 0.50 | — | Probabilidad de éxito. |
| `affinity_on_success` | +15 | — | Afinidad mutua al aceptar. |
| `affinity_on_failure` | −10 | — | Afinidad mutua al rechazar. |
| `bonding_radius` | 40 px | **70 px** | Distancia para cortejo/apareamiento. |
| `bonding_time_required` | 8.0 s | — | Duración del apareamiento. |
| `bonding_affinity_rate` | 5.0 | — | **Sin uso en el código.** |
| `bonding_relief_rate` | 3.0 | — | **Sin uso en el código.** |
| `minimum_acquaintance_time` | 25.0 s | — | Antigüedad mínima para cortejar/promover. |
| `reproduction_health_threshold` | 30.0 | — | Máximo de hambre/fatiga/dolor para concebir. |
| `base_reproduction_chance` | 0.35 | — | Probabilidad de concepción. |

### 3.2 Señales

| Señal | Emitida | Uso |
|---|---|---|
| `courtship_attempt_started(target)` | **Nunca** | El handler en `BaseAgent` es `pass`. |
| `courtship_succeeded(target)` | Al aceptar el cortejo | Partículas 💕; vuelta a deambular. |
| `courtship_failed(target)` | Al rechazar | Partículas 💕; vuelta a deambular. |
| `mating_pleasure(a, b)` | Apareamiento sin concepción | Partículas ✨. |
| `mating_ready(a, b)` | Concepción | Partículas ✨; `world.on_mating_ready()`. |
| `partner_found(partner)` | **Nunca** | — |
| `partner_lost` | **Nunca** | — |
| `bonding_completed(partner)` | Al promocionar a `PARTNER` | Registro “son pareja”. |

### 3.3 Cortejo (amigos → posible pareja)

**Elegibilidad** (`_find_best_courtship_candidate`):

- relación exactamente `FRIEND`;
- `get_acquaintance_time ≥ 25 s`;
- género distinto al del agente;
- el agente no tiene pareja y el candidato tampoco (monogamia);
- se elige el de mayor afinidad.

**Inicio.** `ActionSelector` nivel 3 elige al candidato y `BaseAgent` pasa a `COURTING`.
Si ambos se eligen mutuamente, se negocian roles una sola vez: uno persigue (`is_pursuer`)
y el otro espera. Si solo uno inicia, ese perseguidor por defecto y el receptor no cambia
de estado (se queda quieto en `WANDERING` o realizando otra cosa).

**Desarrollo.**

```
COURTING: perseguidor navega a ×1,6 ; receptor quieto
      │
      ├─ distancia ≤ bonding_radius → COURTING_ACTIVE
      │       cada frame: loneliness −5/s, libido −3/s
      │       timer ≥ courtship_duration (2 s en escena)
      │                 │
      │                 ├─ rand < 0.5  → ÉXITO: afinidad +15 ambos
      │                 │                (ignora cooldown)
      │                 │                → ¿promoción a pareja?
      │                 └─ si no       → FALLO: afinidad −10 ambos
      │
      └─ distancia > bonding_radius → vuelve a COURTING
```

Tras resolver, **ambos** reciben un cooldown de afinidad de 30 s y el cortejo termina.

**Promoción a pareja** (`_check_partner_promotion`, solo el iniciador):

- si ya son pareja, no repite;
- exige afinidad ≥ **75** y antigüedad ≥ **25 s**;
- asigna `bonded_partner` en ambos, `Relationship.PARTNER` en ambas memorias y emite
  `bonding_completed`.

> Aunque el cortejo se resuelve por separado en cada `RomanceController` si ambos están en
> `COURTING_ACTIVE`, en el caso normal solo el iniciador ejecuta el timer y modifica la
> afinidad de ambos.

### 3.4 Apareamiento (parejas)

**Inicio.** `ActionSelector` nivel 2 requiere líbido ≥ 80 y pareja a ≤ `2 × bonding_radius`
(140 px con la plantilla). `BaseAgent._on_mating_triggered()` llama a
`try_begin_mating()`:

- exige pareja válida y no estar cortejando/apareándose;
- marca también a la pareja (`is_bonding = true`, `current_partner`, estado `MATING`,
  detiene su deambular);
- arranca el timer de bonding.

**Desarrollo.** La pareja se acerca hasta `bonding_radius` y ambos quedan quietos. Tras
`bonding_time_required` (8 s):

```
fatiga += 25 en ambos
líbido  = 0  en ambos
afinidad += 10 en ambos (directo, sin cooldown)

¿ambos con pain < 30, hunger < 30, fatigue < 30
  y rand < 0.35?
   ├─ sí → mating_ready   → EventLog "🥚 ... concibieron descendencia"
   └─ no → mating_pleasure → EventLog "✨ ... se aparearon por placer"

end_bonding() en ambos
```

No se crea ninguna cría: la concepción solo emite la señal y el mundo imprime
`[Apareamiento confirmado] … listo para genética`. La herencia genética es un módulo
futuro.

### 3.5 Monogamia

- `_find_best_courtship_candidate()` devuelve `null` si el agente ya tiene pareja.
- Un candidato con `bonded_partner != null` queda excluido.
- `PARTNER` es un estado permanente en `SocialMemory`.
- No hay ruptura ni divorcio implementados.

## 4. `CompanionController`

Nodo hijo que modela el comportamiento de pareja **fuera** del cortejo/apareamiento.

### 4.1 Parámetros

| Export | Default | Uso |
|---|---|---|
| `max_partner_distance` | 250 px | Distancia a partir de la cual se acerca pasivamente. |
| `own_urgency_override` | 80 | Si una necesidad propia llega a este nivel, rechaza acompañar. |
| `partner_action_threshold` | 70 | Nivel de la necesidad de la pareja que activa la invitación. |

### 4.2 Proximidad pasiva

Si el agente está `WANDERING`, no está asistiendo y tiene pareja, y la distancia supera
250 px, redirige el origen del deambular a la posición de la pareja y elige un nuevo
destino. No se pega a ella; solo tiende a quedarse cerca.

### 4.3 Acompañamiento activo

```
Agente A (con pareja B) va a cubrir una necesidad crítica
  │ nivel de su químico ≥ 70
  ▼
A.companion.notify_action_started(objeto, químico)
  → B.companion.companion_assist_requested (señal informativa)
  → B.companion._receive_assist_request(A, objeto)
        │ B rechaza si: ya asiste · necesidad propia ≥ 80 ·
        │               está cortejando, interactuando o apareándose
        ▼
B navega al mismo objeto (estado NAVIGATING_TO_OBJECT, is_assisting = true)
  │ al llegar:
  ├─ objeto disponible → request_interaction(B) → INTERACTING
  └─ objeto ocupado    → INTERACTING quieto, espera el evento del objeto
  │ al completarse/cancelarse la interacción → _end_assisting → WANDERING
```

Detalles:

- El objeto se conecta con `CONNECT_ONE_SHOT`: el acompañante deja de asistir cuando el
  objeto emite `interaction_completed` o `interaction_cancelled`.
- Si A reservó el objeto primero (lo habitual), B se queda quieto esperando y reacciona
  al evento de fin; no hay cola ni reserva compartida.
- `_has_critical_own_need()` comprueba hambre, cansancio, soledad y dolor (no líbido).

## 5. Resumen del ciclo social

```
     meet()                 socializar              cortejo            apareamiento
STRANGER ──afinidad ≥10──→ ACQUAINTANCE ──≥40──→ FRIEND ──éxito +15 y afinidad≥75──→ PARTNER
    ▲                                                        │                        │
    └──────────────── afinidad baja (no degrada PARTNER) ────┘                        │
                                                                                      ▼
                                                                         mating (8 s, +10 afinidad)
                                                                                      │
                                                                       rand 0.35 y ambos sanos
                                                                                      ▼
                                                                              mating_ready (concepción)
```

## 6. Rarezas y cabos sueltos

- `courtship_attempt_started`, `partner_found` y `partner_lost` se declaran pero no se
  emiten.
- `bonding_affinity_rate` y `bonding_relief_rate` son exports sin uso.
- `try_begin_courtship()` y `has_eligible_courtship_candidate()` existen, pero el flujo
  real usa directamente `_find_best_courtship_candidate()` desde `ActionSelector`.
- El cortejo puede ser unilateral: el receptor no necesariamente entra en estado
  `COURTING` ni ve el cortejo en su inspector, pero sí recibe afinidad y cooldown.
- La antigüedad de conocidos usa tiempo real de reloj, no tiempo de juego; pausar el
  juego no detiene ese contador.
- `SocialSensor` no reacciona a nuevos agentes que ya estén dentro del radio cuando el
  área se activa tarde; depende de `area_entered`.
