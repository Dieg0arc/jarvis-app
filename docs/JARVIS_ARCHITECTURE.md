# JARVIS · Arquitectura

> Documento complementario de [`JARVIS_MASTER_PLAN.md`](JARVIS_MASTER_PLAN.md) (§9–§12, §16–§19). Describe la arquitectura actual tal como está en el código, la arquitectura objetivo, y el camino de una a otra sin reescribir.

## 1. Arquitectura actual (auditada el 16-nov-2026)

### 1.1 Vista de componentes

```mermaid
flowchart TB
  subgraph APP["Jarvis.app (SwiftUI, sin dependencias externas)"]
    UI["Pantallas: Inicio, Tareas, Agenda, Charla, Orbe"]
    AM["AppModel (estado + 7 extensiones)"]
    VS["VoiceService (escucha, habla, 4 motores)"]
    CR["ClaudeRunner"]
    TS["TaskStore / Writer"]
    CS["CalendarStore"]
    JC["JarvisClient"]
    CORE["JarvisCore: Router, QuickAnswers, LifeBook, Proyectos, ClaudeCode, Wake, MorningRoutine"]
  end

  subgraph OJL["~/Projects/openjarvis-local (otro repositorio)"]
    PY["reminders_write.py"]
    SH["export_reminders.sh"]
    VAULT["vault/recordatorios.md"]
    CFG["vida.json, routine.json, proyectos.json"]
    XTTS["voice/xtts_server.py :5005"]
    DOCK["Docker: servidor OpenJarvis :8000"]
  end

  OLL["Ollama :11434"]
  MS["Microsoft (edge-tts, en linea)"]
  REM["Recordatorios (AppleScript)"]
  EK["EventKit: Calendario"]
  CC["claude -p"]
  WARP["Warp, navegador, Spotify"]

  UI --> AM
  AM --> CORE
  AM --> VS
  AM --> CR
  AM --> TS
  AM --> CS
  AM --> JC
  JC -->|chat directo| OLL
  JC -->|salud, info, plan B| DOCK
  DOCK --> OLL
  TS --> SH --> REM
  SH --> VAULT --> TS
  TS --> PY --> REM
  CS --> EK
  VS --> MS
  VS --> XTTS
  CR --> CC
  AM --> CFG
  AM --> WARP
```

### 1.2 Lo que está bien y se conserva

| Decisión existente | Por qué es valiosa |
|---|---|
| **`JarvisCore` puro (solo Foundation), exigido por una prueba** | La lógica se prueba sin Mac, sin modelo y sin permisos. 192 pruebas declaradas en 10 archivos. |
| **Reglas en código antes que el modelo** (`Router`, `QuickAnswers`, `SmallTalk`) | Respuestas instantáneas, sin invención, que funcionan con el modelo apagado. |
| **El código calcula, el modelo solo traduce** (fechas, huecos, prioridades) | Compensa la debilidad de un modelo de 4B. |
| **Tarjeta de confirmación con clic** para escribir en Recordatorios | Patrón correcto de aprobación; se generaliza a todo el sistema. |
| **Listas cerradas** de destinos y comandos; procesos con lista de argumentos, sin shell | Elimina la inyección de comandos por diseño. |
| **Tiempos límite** en todo proceso externo | Corrige cuelgues reales (hasta 966 s registrados). |
| **Autopruebas de punta a punta** (`JARVIS_SELFTEST=…`) con modo simulado | Permiten verificar con la pantalla bloqueada. |
| **Registro de latencias sin contenido** | Hay datos reales para decidir. |
| **Firma con certificado fijo** | Evita que macOS repita permisos. |
| **Cero dependencias externas** | Compilación rápida y sin sorpresas. |

### 1.3 Debilidades (con evidencia)

| # | Debilidad | Evidencia | Consecuencia |
|---|---|---|---|
| D1 | **Nada persiste.** La conversación es `@Published var chat` en memoria. | `AppModel.swift`; "el chat empieza vacío cada vez que abres la app" (`AppModel+Vida`) | No hay memoria. Es la brecha mayor frente a la visión. |
| D2 | **El `Router` no escala.** Cada capacidad nueva exige léxico nuevo, un caso en `Route`, una rama en `sendMessage` y cuidar el orden. | `Router.swift` (17 rutas); comentarios "va ANTES…", "va DESPUÉS…" | "Controlar el Mac" con este patrón es inmantenible. |
| D3 | **Estado conversacional disperso.** Seis banderas independientes deciden cómo se interpreta la frase siguiente. | `awaitingNewsKind`, `pendingProject`, `projectFollowUp`, `spokenDayDone`, `routine`, `ClaudeRunner.awaitingReply/lastDenied` | Errores de precedencia (ya hubo uno: "vamos a trabajar" tomado como "sí"). |
| D4 | **El modelo no usa herramientas.** Solo charla (220 tokens) y extracción JSON de órdenes de tareas. | `JarvisClient.ollamaChat` | El modelo no puede actuar; todo lo decide el `Router`. |
| D5 | **Sin streaming.** `"stream": false`. | `JarvisClient.swift` | La voz espera la respuesta completa; se disimula con frases de relleno. |
| D6 | **Dependencia de OpenJarvis/Docker que ya no aporta.** "En línea" = `/health` del contenedor, aunque el chat va directo a Ollama. | `JarvisClient.checkStatus`; comentario sobre el bucle del agente | Punto de fallo y RAM sin beneficio. `chatViaServer` y `research` son código casi muerto. |
| D7 | **Datos y scripts en otro repositorio, con ruta fija.** | `Config.projectDir = ~/Projects/openjarvis-local` | Acoplamiento a una carpeta de desarrollo; estado repartido entre JSON, `UserDefaults` y esa carpeta. |
| D8 | **Recordatorios por AppleScript + Markdown + Python.** | `export_reminders.sh`, `TaskParser`, `reminders_write.py`. Lectura: mediana 5,66 s, p90 13,9 s | Lento y frágil frente a EventKit, que ya se usa para el calendario. |
| D9 | **Voz semidúplex.** El micrófono se silencia mientras Jarvis habla. | `beginSpeaking()` | No se le puede interrumpir. |
| D10 | **Voz por defecto en línea, no oficial, con datos personales.** | `VoiceService+Alvaro.swift` | Fragilidad y contradicción con los textos de privacidad. |
| D11 | **Seguridad de la delegación basada en texto.** | Ver `JARVIS_SECURITY_MODEL.md` §7 | Evasible. |
| D12 | **Sin bitácora de acciones.** Solo existe `changes.log` de Recordatorios. | — | No se puede auditar qué hizo Jarvis. |
| D13 | **Código de pruebas dentro del ejecutable.** | `Sources/Jarvis/Pruebas/` (≈1.260 líneas) se compila en la app de producción | Tamaño y superficie innecesarios. |
| D14 | **Documentación con deriva.** | `ESTADO.md` cita 128, 134, 149, 150, 151, 158, 174 y 182 pruebas en distintas secciones; `CLAUDE.md` dice 190; hay 192 declaraciones. Una sección dice "no hay remoto" y otra que sí. | La hoja de estado deja de ser fiable. |
| D15 | **Trabajo sin confirmar en git.** 12 archivos modificados y 3 nuevos (toda la integración con Claude Code). | `git status` | Riesgo de pérdida. |

## 2. Principios de la arquitectura objetivo

1. **Evolución, no reescritura.** Cada paso deja la app funcionando y las pruebas en verde.
2. **Una sola vía de ejecución.** Voz, chat, interfaz, automatizaciones y el modelo llegan a los mismos ejecutores por el mismo despachador y el mismo motor de políticas.
3. **Determinista primero, modelo después.** Lo que se puede resolver con reglas se resuelve con reglas.
4. **El núcleo no conoce proveedores.** Modelo, voz, base de datos y delegación entran por protocolos definidos en `JarvisCore`.
5. **Un proceso, un archivo de datos.** Sin microservicios. Los únicos procesos externos son los que ya son productos aparte (Ollama, `claude`) y, si hace falta, un servicio de voz.
6. **Todo lo que pasa en segundo plano se ve** en la interfaz y queda en la bitácora.
7. **Complejidad cuando duele, no antes.** Se separa en módulos cuando hay un motivo medible.

## 3. Arquitectura objetivo

### 3.1 Vista de capas

```mermaid
flowchart TB
  subgraph ENTRADAS["Entradas"]
    V["Voz"]
    C["Chat"]
    I["Interfaz"]
    A["Automatizaciones"]
  end

  subgraph NUCLEO["Nucleo (JarvisCore, puro)"]
    CE["Motor de conversacion (maquina de estados)"]
    FP["Camino rapido: reglas deterministas"]
    AL["Bucle del agente"]
    CTX["Constructor de contexto"]
    PE["Motor de politicas"]
    TR["Registro de herramientas"]
    MEM["Logica de memoria"]
    SCH["Logica de planificacion y horarios"]
  end

  subgraph PUERTOS["Puertos (protocolos)"]
    P1["LLMProvider"]
    P2["SpeechToText / SpeechSynthesizer"]
    P3["Store"]
    P4["ToolExecutor"]
  end

  subgraph ADAPT["Adaptadores"]
    OLL["Ollama"]
    OAI["HTTP compatible con OpenAI (opcional)"]
    STT["Dictado del sistema / Parakeet"]
    TTS["Voz local / sistema / en linea opcional"]
    DB["SQLite (GRDB)"]
    SYS["macOS: EventKit, NSWorkspace, AppleScript, Atajos"]
    DEL["Claude Code"]
  end

  BUS["Bus de eventos"]
  AUD["Bitacora"]
  UIX["Interfaz: paneles, tarjetas, barra de menu"]

  V --> CE
  C --> CE
  I --> PE
  A --> PE
  CE --> FP
  CE --> AL
  AL --> CTX
  CTX --> MEM
  AL --> P1
  FP --> TR
  AL --> TR
  TR --> PE
  PE --> P4
  P4 --> SYS
  P4 --> DEL
  P1 --> OLL
  P1 --> OAI
  P2 --> STT
  P2 --> TTS
  MEM --> P3
  P3 --> DB
  PE --> AUD
  P4 --> BUS
  BUS --> UIX
  BUS --> AUD
  UIX -->|fichas de aprobacion| PE
```

### 3.2 Módulos (objetivos de SwiftPM)

Se empieza con el mínimo y se divide solo con motivo.

| Módulo | Importa | Contenido | Cuándo |
|---|---|---|---|
| `JarvisCore` | Foundation | Dominio, camino rápido, motor de conversación, bucle del agente, políticas, registro de herramientas, lógica de memoria y de horarios, prompts. **Sigue siendo puro.** | Ya existe |
| `JarvisStore` | Foundation, GRDB | Esquema, migraciones, repositorios, FTS5 | Fase 1 |
| `Jarvis` (app) | SwiftUI, AVFoundation, Speech, EventKit, AppKit | Interfaz + adaptadores, organizados por carpetas (`LLM/`, `Voz/`, `Sistema/`, `Delegación/`) | Ya existe |
| `JarvisSelfTest` | — | Las autopruebas que hoy viven en `Sources/Jarvis/Pruebas` | Fase 0–1 |
| `JarvisVoice`, `JarvisSystem` | — | Extraer de la app | **Solo si** los tiempos de compilación o el aislamiento de pruebas lo exigen |

### 3.3 Comunicación entre módulos

- **Llamadas asíncronas directas a través de protocolos.** Sin XPC, sin HTTP entre módulos propios, sin colas externas.
- **Un bus de eventos en proceso** (`AsyncStream` de eventos de dominio) para lo que tiene varios interesados: interfaz, bitácora, automatizaciones.
- **HTTP local** solo hacia procesos que ya son servicios: Ollama y, si se elige, el servicio de voz.

Eventos de dominio iniciales: `MensajeRecibido`, `HerramientaPropuesta`, `AprobacionSolicitada`, `AprobacionResuelta`, `HerramientaEjecutada`, `TrabajoIniciado/Progreso/Terminado`, `RecuerdoPropuesto`, `AutomatizacionDisparada`, `EstadoDeVozCambio`.

## 4. Flujo de un turno

```mermaid
sequenceDiagram
  autonumber
  participant U as Usuario
  participant CE as Motor de conversacion
  participant FP as Camino rapido
  participant AL as Bucle del agente
  participant LLM as LLMProvider
  participant PE as Motor de politicas
  participant UI as Interfaz
  participant EX as Ejecutor
  participant AU as Bitacora

  U->>CE: frase (voz o chat)
  CE->>CE: hay interaccion pendiente?
  alt responde a una pregunta abierta
    CE->>FP: resolver pendiente (si/no, eleccion)
  else frase nueva
    CE->>FP: coincide con una regla?
  end
  alt regla determinista
    FP->>PE: solicitud de herramienta
  else sin regla
    CE->>AL: turno del agente
    AL->>LLM: contexto + herramientas (streaming)
    LLM-->>AL: texto o llamada a herramienta
    AL->>PE: solicitud de herramienta
  end
  PE->>AU: intencion + decision
  alt nivel 0 o 1
    PE->>EX: ejecutar
  else nivel 2 o 3
    PE->>UI: tarjeta con la accion exacta
    UI-->>PE: ficha de aprobacion (clic / Touch ID)
    PE->>EX: ejecutar
  else denegado
    PE-->>AL: motivo
  end
  EX-->>AU: resultado
  EX-->>AL: resultado de herramienta
  AL->>LLM: continuar (max. N pasos)
  LLM-->>CE: respuesta final
  CE-->>U: texto + voz + fichas de accion
```

Puntos de diseño:

- **El camino rápido y el agente producen el mismo tipo de solicitud.** Las reglas del `Router` actual no desaparecen: pasan a ser atajos que rellenan una herramienta sin consultar al modelo.
- **Máximo de pasos por turno** (inicial: 5). Al alcanzarlo, Jarvis informa y se detiene.
- **Las respuestas del modelo llegan en streaming**; la voz empieza con la primera frase completa.

## 5. Motor de conversación

Sustituye las banderas dispersas por **una** interacción pendiente con caducidad.

```mermaid
stateDiagram-v2
  [*] --> Libre
  Libre --> Pendiente: Jarvis pregunta o propone
  Pendiente --> Libre: respuesta valida
  Pendiente --> Libre: caducidad
  Pendiente --> Libre: frase no relacionada (se descarta la pendiente)
  Libre --> EnTurno: frase nueva
  EnTurno --> EsperandoAprobacion: herramienta nivel 2 o 3
  EsperandoAprobacion --> EnTurno: ficha emitida
  EsperandoAprobacion --> Libre: rechazada o caducada
  EnTurno --> Libre: respuesta final
```

Tipos de interacción pendiente (uno a la vez):

| Pendiente | Reemplaza a | Respuestas que acepta |
|---|---|---|
| `eleccionDeNoticias` | `awaitingNewsKind` | IA · gym · no |
| `guardarProyecto(borrador)` | `pendingProject` | sí · no |
| `seguimientoDeProyecto(paso)` | `projectFollowUp` | sí · no |
| `respuestaADelegado(proyecto)` | `ClaudeRunner.awaitingReply` | texto libre · no |
| `rutina(paso)` | `routine.isActive` | según el paso |
| `anotarComoTarea(texto)` | caso `askToNote` | sí · no |

Reglas: la pendiente se evalúa **primero**; una frase que es claramente una orden nueva la descarta; toda pendiente caduca. Esto convierte el orden implícito de `sendMessage` en una tabla probada.

## 6. Sistema de herramientas y "agentes"

### 6.1 Especificación de una herramienta

| Campo | Descripción |
|---|---|
| `id` | Nombre estable (`tareas.crear`, `proyecto.abrir`, `delegar.codigo`) |
| `descripcion` | Una frase para el modelo |
| `parametros` | JSON Schema (compatible con el formato de herramientas de Ollama/OpenAI y con MCP) |
| `nivel` | 0–3, fijo en código |
| `efectos` | `lee` · `escribe-local` · `proceso` · `sale-del-mac` · `gasta` |
| `reversible` | Sí/No + cómo deshacer |
| `ejecutor` | Función asíncrona en un adaptador |
| `perfil` | A qué perfiles pertenece |

### 6.2 Migración de las rutas actuales

| Ruta del `Router` actual | Herramienta | Nivel |
|---|---|---|
| `QuickAnswers`, `LifeAnswers`, resumen | `dia.consultar`, `vida.consultar` | 0 |
| `.ultron(links)` | `rutina.abrir` | 1 |
| `.news` | `noticias.leer` | 0 (sale del Mac sin datos personales) |
| `.openProject` | `proyecto.abrir` | 1 |
| `.teachProject` | `proyecto.guardar` | 2 (hoy: confirmación por "sí" → pasa a tarjeta) |
| `.createTask`, `.taskOrder` | `tareas.crear`, `tareas.completar`, `tareas.editar` | 2 (ya con tarjeta) |
| `.tellClaude` | `delegar.codigo` | 2 |
| `.claudeStatus` / `.claudeStop` | `trabajos.estado` / `trabajos.detener` | 0 |
| `.control` | `voz.silenciar`, `voz.apagarMicrofono` | 0 |
| `.cantDo` | Respuesta del sistema cuando ninguna herramienta aplica | — |

### 6.3 Un agente, varios perfiles

- **Un solo bucle de agente.** No hay orquestador de agentes ni agentes que se hablen entre sí.
- Un **perfil** es un subconjunto de herramientas más unas instrucciones cortas: `general`, `productividad`, `proyectos`, `estudio`, `sistema`.
- El perfil se elige por la categoría que detecta el camino rápido o por palabras clave; el modelo recibe **como máximo ~10 herramientas** por turno. Con modelos pequeños, exponer más degrada la elección.
- **Delegación** (Claude Code hoy; otros después) es una **herramienta** que arranca un trabajo en segundo plano. El "agente de programación" es Claude Code, no un segundo modelo local.
- Se introduce un subagente real **solo** si se demuestra contaminación de contexto que un perfil no resuelve.

## 7. Gestión de modelos

### 7.1 Puerto

`LLMProvider` (definido en `JarvisCore`): una operación de chat con mensajes, herramientas opcionales, formato estructurado opcional y **salida en streaming** (texto parcial, llamadas a herramienta, métricas). El formato de mensajes y herramientas es el de *chat completions*, que entienden Ollama, llama.cpp y los proveedores en la nube.

### 7.2 Adaptadores

| Adaptador | Uso | Fase |
|---|---|---|
| Ollama | Principal | 1 |
| HTTP compatible con OpenAI | Nube opcional (gratuita con límites hoy, de pago mañana) | 1 (mismo código, otra URL) |
| Foundation Models | Tareas pequeñas en macOS 26+ | Opcional |

### 7.3 Enrutado de modelos

| Tarea | Modelo | Motivo |
|---|---|---|
| Elegir herramienta, charla corta, extracción | Rápido (hoy `qwen3.5:4b`) | Latencia de voz |
| Planificar el día, resumir conversación, consolidar memoria | Capaz (candidato: 9B/12B), bajo demanda y preferiblemente en reposo | Calidad; no es interactivo |
| Código | Delegado (Claude Code) | Fuera del alcance local |

La selección es una tabla en configuración. **El modelo capaz no es requisito**: si no cabe en memoria, todo corre con el rápido. Qué modelo ocupa cada casilla lo decide la suite de evaluación.

### 7.4 Parámetros que hay que fijar de forma explícita

`num_ctx` (contexto), `keep_alive`, temperatura por tipo de tarea (0 para herramientas, baja para charla), razonamiento desactivado en el camino interactivo, y versión mínima de Ollama.

## 8. Gestión de contexto

Presupuesto inicial para una ventana de 8K tokens:

| Bloque | Tokens | Notas |
|---|---|---|
| Instrucciones y carácter | ~350 | Fijo. Hoy `ChatPrompt` |
| Perfil del usuario (memoria núcleo) | ~300 | Siempre presente, editable |
| Herramientas del perfil activo | ≤ 1.200 | Máx. ~10 herramientas |
| Recuerdos recuperados | ≤ 600 | 5–8 elementos |
| Contexto del día | ≤ 600 | **Solo si la frase lo necesita** (ya se hace con `needsDayContext`) |
| Resumen de la conversación | ≤ 400 | Se regenera al superar un umbral |
| Últimos turnos | ≤ 1.500 | Hoy: últimos 10 mensajes |
| Resultados de herramientas del turno | ≤ 1.500 | Truncados con aviso |
| Respuesta | ≤ 600 | Corta: se dice en voz alta |

Reglas: lo no confiable entra delimitado; ningún secreto entra; los resultados largos se resumen antes de volver al modelo; el constructor de contexto es puro y se prueba (la prueba existente "la charla incluye solo las tareas pendientes" es el modelo a seguir).

## 9. Memoria

Diseño funcional en el Plan Maestro §16. Aquí, el modelo de datos.

### 9.1 Tipos de memoria y dónde viven

| Tipo | Implementación |
|---|---|
| De trabajo | Contexto del turno (§8) |
| Corto plazo | Mensajes de la conversación en curso + resumen |
| Episódica | Tablas `conversations`, `messages`, `audit_log`, indexadas con FTS5 |
| Semántica | Tabla `memories` (hechos atómicos) |
| Procedimental | Tablas `projects`, `procedures` (hoy `proyectos.json` y `routine.json`) |
| Núcleo | Tabla `profile` (bloque siempre en contexto) |

### 9.2 Esquema (borrador)

```sql
-- Episódica
conversations(id, started_at, ended_at, channel, summary)
messages(id, conversation_id, role, text, created_at, by_voice, tool_call_json)
messages_fts USING fts5(text, content='messages', tokenize='unicode61 remove_diacritics 2')

-- Semántica
memories(
  id, kind,                -- hecho | preferencia | objetivo | decision | rutina | persona | conocimiento
  text,                    -- una afirmación atómica, en tercera persona
  subject,                 -- p. ej. 'Fingest', 'gimnasio'
  status,                  -- propuesto | confirmado | rechazado | reemplazado
  confidence,              -- 0..1
  source_message_id,       -- procedencia
  created_at, last_used_at, use_count,
  valid_from, valid_to,    -- validez temporal
  superseded_by,           -- encadena correcciones
  pinned,                  -- nunca decae
  embedding BLOB NULL      -- segunda etapa
)
memories_fts USING fts5(text, subject, ...)

-- Núcleo
profile(key, value, updated_at)

-- Procedimental
projects(id, name, aliases_json, links_json, terminals_json, files_json, local_url)
procedures(id, name, trigger_phrases_json, steps_json, max_level)

-- Operación
jobs(id, kind, project_id, status, started_at, finished_at, external_session, result_json)
approvals(id, tool, args_hash, level, issued_at, expires_at, consumed_at, channel)
audit_log(id, at, origin, tool, args_redacted, level, decision, approval_id, result, duration_ms, job_id, prev_hash, hash)
automations(id, name, trigger_json, condition_json, action_json, max_level, enabled, last_run_at, catch_up)
settings(key, value)
```

### 9.3 Flujo de escritura de un recuerdo

```mermaid
flowchart LR
  A["Conversacion"] --> B{"Dijo 'recuerda que...'?"}
  B -- si --> C["Recuerdo confirmado"]
  B -- no --> D["Consolidacion en reposo: extraer candidatos"]
  D --> E["Filtros: secretos, duplicados, trivialidades"]
  E --> F{"Contradice uno existente?"}
  F -- si --> G["Proponer reemplazo (validez temporal)"]
  F -- no --> H["Recuerdo propuesto"]
  G --> I["Panel de memoria: aprobar, editar, rechazar"]
  H --> I
  I --> C
  C --> J["Indice FTS5 (y embeddings en la 2a etapa)"]
```

### 9.4 Recuperación

1. Perfil: siempre.
2. Búsqueda por la frase del usuario en `memories_fts` (y por vectores cuando existan), fusionada por rangos.
3. Reordenado por: confirmado > propuesto, fijado, recencia de uso, coincidencia de `subject` con el proyecto activo.
4. Se inyectan 5–8. Cada uso actualiza `last_used_at`.
5. Además, herramienta `memoria.buscar` para que el modelo consulte bajo demanda.

## 10. Voz

> Nota v1.1: SpeechAnalyzer (macOS 26, disponible en el equipo, sin `es-CO`) es candidato para el adaptador `SpeechToText`; ver Investigación §7 y `gates/preflight.md`. Sin otros cambios.

```mermaid
flowchart LR
  MIC["Microfono"] --> VPIO["Voice Processing (cancelacion de eco)"]
  VPIO --> VAD["VAD (Silero)"]
  VAD --> STT["SpeechToText"]
  STT --> EOT{"Fin de turno? (silencio + Smart Turn)"}
  EOT -- si --> CE["Motor de conversacion"]
  CE --> LLM["LLM en streaming"]
  LLM --> SEG["Segmentador por frases"]
  SEG --> TTS["SpeechSynthesizer (streaming)"]
  TTS --> OUT["Reproduccion por el mismo motor de audio"]
  OUT -. referencia de eco .-> VPIO
  VAD -- "voz durante la reproduccion" --> BARGE["Interrupcion: cortar TTS y cancelar LLM"]
  BARGE --> STT
```

Estados: `inactivo` → `escuchando` → `transcribiendo` → `pensando` → `hablando` → (`interrumpido` → `transcribiendo`) → `escuchando`. El orbe ya representa cuatro de ellos.

Cambios sobre lo actual:

| Hoy | Objetivo |
|---|---|
| Micrófono silenciado mientras habla | Micrófono abierto con cancelación de eco; la voz del usuario corta la de Jarvis |
| `AVAudioPlayer` aparte | Reproducción por `AVAudioPlayerNode` en el mismo `AVAudioEngine` |
| Fin de frase a 1,5 s de silencio fijo | Pausa corta (200–300 ms) + clasificador de fin de turno; el silencio fijo queda como respaldo |
| Respuesta completa → síntesis | Síntesis por frases según llegan del modelo |
| Umbral de energía | VAD por modelo |
| Solo "Jarvis" como vocabulario | Vocabulario con nombres de proyectos, materias y apps |
| Voz en línea por defecto | Voz local por defecto; en línea opcional |
| Activar tocando el orbe | + atajo global de teclado (pulsar para hablar) |

Presupuesto de latencia (fin de la frase → primer audio):

| Etapa | Hoy (medido o del código) | Objetivo |
|---|---|---|
| Detección de fin de frase | 1,5 s | 0,3–0,6 s |
| Modelo hasta la primera frase | ~2,2 s (respuesta completa) | 0,4–0,8 s (primer fragmento en streaming) |
| Síntesis del primer fragmento | 1,6 s (en línea) | 0,1–0,4 s (local en streaming) |
| **Total** | **~5 s** (oculto tras una frase de relleno) | **≤ 1,5 s p50** |

Se conserva lo que funciona: frases fijas pregrabadas, ventana de conversación sin repetir "Jarvis", cierre con "eso es todo", modo silencioso en clase.

## 11. Automatización

```mermaid
flowchart LR
  T1["Tiempo (horario)"] --> EV["Evaluador"]
  T2["Evento: calendario, trabajo terminado, app abierta, archivo cambiado"] --> EV
  T3["Arranque / despertar del Mac"] --> EV
  EV --> CO{"Condicion (estado: en clase, modo silencio, presupuesto)"}
  CO -- cumple --> NV{"Nivel de la accion"}
  NV -- "0 o 1" --> RUN["Ejecutar por el despachador"]
  NV -- "2 o mas" --> REQ["Solicitud de aprobacion (notificacion)"]
  RUN --> LOG["Bitacora + panel"]
  REQ --> LOG
```

- Las automatizaciones son **datos** (tabla `automations`): disparador + condición + acción (una llamada a herramienta) + nivel máximo.
- Usan **el mismo despachador y el mismo motor de políticas**. No hay un camino privilegiado.
- Política de recuperación por automatización: `omitir` o `ejecutar una vez` si el Mac estaba dormido.
- Los comportamientos proactivos actuales (aviso de clase, cobros, saludo con el día) se reexpresan como automatizaciones predefinidas y dejan de ser temporizadores sueltos en `AppModel`.

## 12. Persistencia y ubicación de datos

Carpeta única: `~/Library/Application Support/Jarvis/`

```
jarvis.db            base de datos (WAL)
config/              vida.json, routine.json, writable_lists.txt   (editables a mano)
voice/               frases pregrabadas, modelos de voz
logs/                latency.log, registros de procesos externos
snapshots/           instantáneas previas a trabajos delegados
backups/             copias antes de migraciones
```

- La ruta es configurable (variable de entorno para pruebas, como ya se hace con `JARVIS_PROYECTOS_DIR`).
- `openjarvis-local` deja de ser dependencia en ejecución. Migración en un paso, con copia previa y sin borrar el origen.
- Los archivos de configuración siguen siendo JSON legible: son cómodos de editar y ya tienen validación. Lo **nuevo** (mensajes, memoria, bitácora, trabajos, aprobaciones, automatizaciones) va a la base de datos.

## 13. Gestión de errores

| Regla | Detalle |
|---|---|
| Errores tipados por capa | `ErrorDeHerramienta`, `ErrorDePolitica`, `ErrorDeProveedor`, con causa y sugerencia |
| Mensaje al usuario | Una frase clara en español (ya existe `ErrorText.friendly`) |
| Mensaje al modelo | El resultado de herramienta fallido incluye **por qué** y si conviene reintentar |
| Reintentos | Solo en lecturas idempotentes; máximo uno |
| Degradación | Sin modelo: reglas deterministas. Sin voz local: voz del sistema. Sin base de datos: modo sin memoria, con aviso |
| Nunca | Silenciar un error, dejar un proceso sin tiempo límite, mostrar JSON crudo (ya se evita) |

## 14. Mapa de migración

| Hoy | Mañana | Fase |
|---|---|---|
| `JarvisClient` (salud por :8000, chat directo, plan B por servidor) | `OllamaProvider` con streaming y herramientas; salud por Ollama | 0–1 |
| `Router.decide` → `Route` → `switch` en `sendMessage` | Camino rápido → solicitud de herramienta → despachador | 1 |
| Banderas en `AppModel` | Motor de conversación con una pendiente | 1 |
| `Writer` + `reminders_write.py` + `export_reminders.sh` + `TaskParser` | `RemindersStore` sobre EventKit, con las mismas reglas | 1 |
| `ClaudeCode` + `ClaudeRunner` | Igual, más sandbox, hook, instantánea, streaming, tabla `jobs` | 1 (seguridad) / 6 (capacidad) |
| `UserDefaults` (sesiones, último proyecto, marcas) | Tablas `jobs`, `settings` | 1 |
| `chat` en memoria | `conversations` / `messages` | 2 |
| `proyectos.json` | Tabla `projects` con exportación JSON | 2 |
| `VoiceService` (4 motores encadenados con `if`) | `SpeechSynthesizer` con proveedores registrados | 3 |
| Temporizadores en `AppModel` (`watchClasses`, sondeos) | Motor de automatizaciones | 2 (horario) / 7 (completo) |
| `Sources/Jarvis/Pruebas` | Objetivo `JarvisSelfTest` | 0–1 |

## 15. Decisiones de arquitectura explícitamente rechazadas

| Propuesta | Motivo del rechazo |
|---|---|
| Reescribir en Python, Electron o Tauri | Todo lo que Jarvis necesita del Mac es API nativa; se perderían 11.600 líneas y 192 pruebas |
| Separar en servicios locales comunicados por HTTP | Complejidad operativa sin beneficio para un usuario |
| Un proceso demonio además de la app | La app ya es residente |
| Adoptar el protocolo `LanguageModel` de Apple como abstracción central | Exige macOS 27 y su SDK; ata el núcleo al calendario de Apple |
| Un agente por dominio | Latencia y errores multiplicados con modelos pequeños |
| Base vectorial o de grafos | Sobredimensionado |
| Que el modelo clasifique todo (sin camino rápido) | Ya se probó: "casi todo salía orden" (ESTADO.md) |
| Que el camino rápido lo resuelva todo (sin herramientas del modelo) | No escala a controlar el Mac |
