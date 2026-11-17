# JARVIS · Plan de Ejecución

**Versión 1.0 — 16 de noviembre de 2026**
**Estado:** operativo. Subordinado a [`JARVIS_MASTER_PLAN.md`](JARVIS_MASTER_PLAN.md) v1.0 más el delta v1.1 de §2 (aplicado en WP0.3). Si este documento contradice al Plan Maestro o a una ADR aceptada, gana el Plan Maestro.

**Qué es.** Cómo se ejecuta el Plan Maestro: orden de trabajo, paquetes (WP), compuertas, contrato de sesión con Claude Code, agenda de verificación en vivo y condiciones de corte. **No redefine** visión, arquitectura ni alcance.

**Principio de planificación.** El detalle es proporcional a la cercanía. F0 y F1 se detallan a nivel de WP con verificación. F2 y F3 a nivel de WP. F4–F7 a nivel de objetivos y prerrequisitos. El detalle de la fase N+1 se escribe al cerrar la compuerta de la fase N, con la velocidad real medida.

**Base de este plan.** Los seis documentos del proyecto y los datos confirmados de §1. El código **no** se re-auditó para este documento; toda afirmación sobre el repositorio viene de los documentos. Lo no verificado está en el preflight (§4).

---

## 1. Punto de partida

### 1.1 Datos confirmados (cierran P-1 y P-4)

| Dato | Valor |
|---|---|
| Equipo | Mac con Apple M4 (MacBook Air según `.impeccable.md`) |
| RAM | **16 GB** |
| Sistema | **macOS 26.7.1** (build 25G241) |
| Uso | Personal y privado; **sin comercialización prevista** |
| Cadena de compilación | Swift 6.2, solo Command Line Tools (sin Xcode) — el preflight midió Swift 6.3.3, SDK 26.5 |

### 1.2 Consecuencias técnicas

| Hecho | Consecuencia | Dónde se aplica |
|---|---|---|
| 16 GB es el límite real | Configuración por defecto = "Objetivo A" de la Investigación §16 (≈ 4 GB para Jarvis). El 9B solo bajo demanda y solo si la medición bajo carga real lo permite. | WP1.7a, criterio H1-9 |
| macOS 26.7.1 | **Disponibles:** SpeechAnalyzer/SpeechTranscriber (dictado local), Foundation Models (contexto de ~4K: solo tareas pequeñas). **No disponibles:** protocolo `LanguageModel`, acciones de ventana de Atajos y demás novedades de macOS 27. | WP3.7, ADR-003 intacta, F5 |
| Uso personal sin comercialización | Se admiten componentes de licencia no comercial (Phonon-es, modelos de openWakeWord, XTTS) **con etiqueta**. XTTS sigue fuera del camino por defecto por **memoria**, no por licencia. "No prevista" no es "nunca": todo componente NC queda detrás de un protocolo para que revertir cueste un adaptador. | ADR-018, WP1.9, WP3.3 |
| Deployment target hoy: macOS 14 | Con un solo Mac en 26.7.1, mantener macOS 14 solo añade rutas duales (`SFSpeechRecognizer` + SpeechAnalyzer) y guardas `@available`. Subir a 26 simplifica. Es decisión de Diego, no de este plan. | ADR-019 (Propuesta), se decide al iniciar F3 |

---

## 2. Delta v1.1 (parche, no reescritura)

Los seis documentos ya son una especificación coherente. **Lo que cambia con los datos confirmados es pequeño y localizable.** Reescribir o "consolidar" los seis es trabajo sin retorno y es la forma más barata de repetir el patrón R11 (cambiar de rumbo por impulso). Se aplica este parche y se congela.

**Reglas del parche:** una sola sesión de Claude Code (WP0.3), un solo commit `docs: v1.1`; no se reformula texto que no figure en la lista; Diego revisa el diff.

| Documento | Sección | Cambio |
|---|---|---|
| Plan Maestro | Encabezado, Anexo B | Versión 1.1. Anexo B: leer también `JARVIS_EXECUTION_PLAN.md` |
| Plan Maestro | §5 | Equipo: M4, 16 GB, macOS 26.7.1 (25G241). Quitar "por confirmar" |
| Plan Maestro | §13 (hallazgo 11), §15 (fila de dictado) | Dictado nuevo y Foundation Models: disponibles. `LanguageModel` y Atajos de macOS 27: no |
| Plan Maestro | §17, §24 (punto 4 y tabla de licencias), R18 | ADR-018: NC admitido con etiqueta. Phonon-es elegible sin penalización de licencia. R18 baja a probabilidad baja |
| Plan Maestro | §27 | Añadir columna de fechas de compromiso (§5 de este plan) |
| Plan Maestro | §28 | Añadir **G13**: carga real (ver H1-9) |
| Plan Maestro | §29 | Suite de evaluación del modelo: ≥ 100 casos, 30 retenidos (antes ≥ 60). Motivo en §7 (WP1.7a) |
| Registro de decisiones | §4 | P-1 y P-4 **Cerradas** (fecha y dato). P-5…P-9: "default asumido" visible |
| Registro de decisiones | §2 | ADR-004 Aceptada con hardware confirmado. ADR-016 Aceptada. **ADR-018** nueva (Aceptada): uso personal exclusivo, licencias NC con etiqueta. **ADR-019** nueva (Propuesta): macOS 26 como mínimo. ADR-009 sigue Propuesta hasta P-2 |
| Registro de decisiones | §6 | Fila 1.1 |
| Roadmap | F0 | "Datos que debe dar Diego": cerrado. Añadir WP0.1b (contención, excepción de seguridad §3.1.2) y WP0.8 (spikes de endurecimiento) |
| Roadmap | F1 | Compuerta dividida en H1a y H1. Criterio 5: suite ≥ 100. Criterio nuevo 9: carga real |
| Roadmap | F5 | "Ventanas por Atajos en macOS 27": no aplica en 26.7.1. Accesibilidad [O] o se descarta |
| Roadmap | Calendario | Añadir fechas de compromiso |
| Investigación | §0.3 | RAM y macOS: confirmados |
| Investigación | §1.3, §7 | Foundation Models y SpeechAnalyzer: disponibles en el equipo. Cobertura de `es-CO` por verificar (preflight 7) |
| Investigación | §8.2 | Phonon 40M-es: veredicto "elegible" bajo ADR-018 |
| Modelo de seguridad | Nueva §7.8 | "Contención interina": descripción de WP0.1b y condición de retiro (cierre de WP1.5b) |
| Arquitectura | §10 | Nota: SpeechAnalyzer es candidato de STT en el corpus. Sin otros cambios |
| Proyecto | carpeta `claude/` | `claude/JARVIS_ROADMAP.md` y `claude/JARVIS_DECISION_LOG.md` parecen copias anteriores de los de raíz. Dos versiones de una fuente de verdad son un defecto: confirmar y eliminar |

**Nueva ADR-018 · Uso personal exclusivo.** Estado: Aceptada. Decisión: se admiten componentes de licencia no comercial; cada uno lleva etiqueta `NC` en la Investigación y vive detrás de un protocolo. Revisar si: aparece un plan de distribución o de ingresos.

**Nueva ADR-019 · macOS 26 como versión mínima.** Estado: Propuesta. A favor: elimina rutas duales de dictado, habilita SpeechAnalyzer y Foundation Models sin guardas. En contra: ata el proyecto a 26.x; irrelevante con un solo Mac. Se decide al iniciar F3. Revisar si: se cambia de equipo o se planea distribuir.

---

## 3. Contrato de sesión con Claude Code

Este contrato existe para impedir que una sesión cambie el alcance por iniciativa propia. Va **copiado en `CLAUDE.md`** (WP0.3) y se pega en cada sesión.

### 3.1 Reglas

1. **Leer antes de escribir:** Plan Maestro §1, §2, §6; la fase en curso del Roadmap; las ADR que toque el WP; el WP asignado en este documento.
2. **Una sesión = un WP** (o una parte explícita de uno). El alcance es la lista de "Entregables" del WP. Nada más.
3. **Idea nueva o cambio de rumbo = no construir.** Ficha de Registro §3.2, veredicto, a la lista de ideas. Excepciones (Registro §3.1.2): fallo de seguridad, pérdida de datos, algo que impide usar Jarvis.
4. **No actuar contra una ADR aceptada.** Si cree que está mal: lo dice, explica y propone la ADR sustituta.
5. **Una rama por WP** (`wp/1.3-rutas-a-herramientas`). Commits pequeños (una ruta migrada = un commit). Pruebas y autoprueba `conversacion` en verde antes de cada commit. Commit en la rama del WP según `CLAUDE.md`; **push y merge solo por orden expresa de Diego**.
6. **Prohibido tocar:** `vida.json`, `.env`, `data/`, `vault/`, `~/.claude/`. Ninguna prueba usa datos reales.
7. **No inventar APIs.** Toda API de sistema o biblioteca sin verificar se prueba con un spike mínimo y se cita la versión antes de integrarla.
8. **Dependencias:** solo GRDB (F1), FluidAudio (F3, si la medición lo elige) y SDK de MCP (F6). Otra requiere ADR.
9. **Desde F1: una sola vía de ejecución.** Ningún ejecutor se invoca fuera del despachador.
10. **Detenerse y preguntar si:** el WP supera el doble de su tamaño estimado; una prueba existente debe cambiar de significado; hay que tocar una ADR.
11. **Cierre de WP:** pruebas nuevas para la lógica pura; autopruebas en verde; `ESTADO.md` actualizado (≤ 10 líneas); reporte final.

### 3.2 Reporte de cierre (obligatorio)

Hecho frente a entregables · No hecho y por qué · Ideas aparcadas (con ficha) · Qué necesita de Diego · Qué quedó sin verificar en vivo.

### 3.3 Plantilla de sesión

```
Sesión de desarrollo Jarvis — WP <id>: <título>
Lee antes: docs/JARVIS_MASTER_PLAN.md (§1, §2, §6), docs/JARVIS_EXECUTION_PLAN.md (§3 y WP <id>), ADR: <lista>.
Alcance: solo los entregables del WP. Rama: wp/<id>-<slug>.
No tocar: vida.json, .env, data/, vault/, ~/.claude.
API o dependencia no verificada: spike mínimo y reporte antes de integrar.
Cierre: pruebas + autopruebas verdes, commits en la rama, ESTADO.md (≤10 líneas), reporte (§3.2).
Si algo contradice una ADR aceptada o el WP duplica su tamaño estimado: detente y pregunta.
```

### 3.4 Documentación: cota

Los únicos documentos nuevos permitidos son ADR, `ESTADO.md` y un reporte de una página por compuerta en `docs/gates/`. No se crean más archivos de planificación.

---

## 4. Preflight: supuestos no verificados

Los documentos marcan como [NV] o [S] varias cosas de las que depende el diseño. Se resuelven **antes** de construir sobre ellas. Resultado en `docs/gates/preflight.md` (comando, salida, versión, veredicto).

| # | Supuesto | Cómo verificar | Si falla |
|---|---|---|---|
| 1 | CLT incluye el SDK de macOS 26 y Swift 6.2 | `xcrun --show-sdk-version`; `swift --version` | Actualizar Command Line Tools antes de F1 |
| 2 | Versión de Ollama | `ollama --version`; fijar la mínima en docs (Phonon exige ≥ 0.40.11) | Actualizar y volver a correr los pasos 3 y 8 |
| 3 | Llamadas a herramientas con `qwen3.5:4b-q4_K_M` | 5 casos contra `/api/chat` con `tools`, `stream:false`; el modelo **ejecuta** la llamada, no la imprime (issues #14745/#14493) | Subir versión de Ollama; si persiste, llama.cpp como respaldo (ADR-003 lo permite) |
| 4 | Claude Code acepta sandbox por `--settings` en modo `-p`, y el hook `PreToolUse` se ejecuta | Proyecto desechable: `sandbox.enabled`, `allowUnsandboxedCommands:false`, `failIfUnavailable:true`, `denyRead`; probar un `rm` y una lectura de `~/.ssh` | Si no hay sandbox: endurecimiento queda en hook + instantánea + aprobación estricta, y se registra como ADR |
| 5 | GRDB compila solo con CLT; FTS5 disponible en el SQLite del sistema | Paquete desechable: `CREATE VIRTUAL TABLE t USING fts5(x)`; fijar versión | SQLite por API C directa (alternativa ya evaluada en la Investigación §5) |
| 6 | EventKit cubre todos los campos de Recordatorios que usan hoy `Writer`/`TaskParser` | Listar campos usados y mapear cada uno a `EKReminder` | Camino AppleScript tras interruptor (ADR-008 ya lo prevé) |
| 7 | SpeechAnalyzer: locales y recursos offline | `SpeechTranscriber.supportedLocales` incluye `es-CO`? Si no, probar `es-MX`/`es-US`; descarga offline | Dictado actual se mantiene; solo cambia el candidato |
| 8 | Phonon 40M-es corre en Ollama y expone `/v1/audio/speech` | `ollama pull` del tag exacto de la página del modelo; síntesis de 10 frases; tiempo hasta primer audio y RAM | Qwen3-TTS o Kokoro como candidatos principales |
| 9 | Línea base de memoria **bajo carga real** | Con Brave + Warp + servidor de desarrollo + Claude Code abiertos: `memory_pressure`, `sysctl vm.swapusage`, `vm_stat 5` durante 10 min; huella de Ollama y de Jarvis | Redefine el presupuesto de §1.2 antes de evaluar el 9B |

---

## 5. Calendario

Las fechas del Plan Maestro §27 suponen 10–12 h/semana. La estimación del Roadmap para F1 (5–7 semanas) es optimista frente al desglose de §7: **26–35 sesiones de ≈ 3 h** (tamaños S/M/L de §7). A 3–4 sesiones por semana son 7–12 semanas. Por eso F1 lleva fecha de compromiso aparte, y **nada posterior se compromete hasta cerrar H1**.

| Fase | Objetivo (Plan Maestro) | Compromiso (F1 +30 días) | Compuerta |
|---|---|---|---|
| F0 | 17-nov → 1-dic | 17-nov → 1-dic | H0 |
| F1 | 1-dic → 15-ene | 1-dic → 14-feb (H1a: 10-ene) | H1a, H1 |
| F2 | 15-ene → 19-feb | 14-feb → 21-mar | H2 |
| F3 | 19-feb → 26-mar | 21-mar → 25-abr | H3 |
| F4 | 26-mar → 10-may | 25-abr → 9-jun | H4 |
| F5 | 10-may → 7-jun | 9-jun → 7-jul | H5 |
| F6 | 7-jun → 5-jul | 7-jul → 4-ago | H6 |
| F7 | 5-jul → 9-ago | 4-ago → 8-sep | H7 |

Reglas: cada fase empieza **en su compuerta anterior**, no en una fecha. Al cerrar cada compuerta se recalcula el resto con sesiones reales por fase. F2 y F3 **no se solapan** (un solo desarrollador: solapar reparte la atención); solo se adelantan las mediciones y spikes de la pista B (§6).

**Ritmo semanal.** Lunes (15 min): elegir WP, revisar lista de ideas. 3–4 sesiones de ≈ 3 h. Viernes: cierre, `ESTADO.md`, estado de compuerta. Dos sesiones por semana es el mínimo para no perder el contexto.

**Supuesto abierto (E-1):** las 10–12 h/semana son constantes. Si el calendario académico las reduce en algún tramo, se dice **antes del 1-dic** para recalibrar F1.

**Pistas.** A: núcleo y producto (sesiones de Claude Code sobre el repositorio). B: medición y spikes (scripts aparte, no tocan el núcleo). C: bloques en vivo de Diego (§10). El cuello de botella es C, no A.

---

## 6. Fase 0 · Estabilización y verdad (17-nov → 1-dic)

Tamaños: **S** ≤ 1 sesión · **M** 2–3 · **L** 4–5 (sesión ≈ 3 h).

| WP | Fechas | Entregables | Verificación | Quién | Tam. |
|---|---|---|---|---|---|
| **0.1a** Guardar | Mar 17 | Trabajo pendiente (12 modificados, 3 nuevos) confirmado en git en commits lógicos (integración con Claude Code separada del resto). Fingest: Diego confirma sus propios cambios | `git status` limpio; 192 pruebas verdes **antes** de commitear | Diego da la orden; Claude Code ejecuta | S |
| **0.1b** Contención interina | Mar 17 → Mié 18 | (a) Eliminar la rama `approved: true` que añade `Bash` sin restricción. (b) `delegar.codigo` rechaza si el proyecto tiene cambios sin confirmar (`git status --porcelain` no vacío). (c) "sí, autorizo" deja de cambiar permisos. (d) Texto de usuario que explica el rechazo | Pruebas unitarias de `ClaudeCode.arguments`: nunca `Bash` abierto, nunca `acceptEdits`. Autoprueba: delegar con árbol sucio → rechazo | Claude Code | S |
| **0.2** Preflight | Mié 18 | §4 completo en `docs/gates/preflight.md` | 9 filas con veredicto | Claude Code + Diego (corre comandos) | S |
| **0.3** Documentos | Jue 19 → Vie 20 | Delta v1.1 (§2). Docs movidos a `docs/` del repositorio. `ESTADO.md` reducido a "qué funciona hoy y cómo se prueba". `CLAUDE.md` con el contrato §3. ADR-016 → Aceptada | Diff del parche revisado por Diego; `ESTADO.md` sin cifras contradictorias | Claude Code | M |
| **0.4** Desacople de OpenJarvis/Docker | Vie 20 → Mar 24 | "En línea" depende de Ollama. Fuera `chatViaServer`, `research` y arranque del contenedor | Autoprueba `conversacion` idéntica antes y después, **con Docker apagado**; RAM liberada medida | Claude Code | M |
| **0.5** Textos veraces | con 0.4 | `Info.plist`, comentario de privacidad de `VoiceService`, comentario de `docker-compose.yml` | Ninguna cadena afirma "solo lectura" ni "todo dentro del Mac" si no es cierto | Claude Code | S |
| **0.6** Línea base | Lun 23 → Mié 25 | Informe automático desde `latency.log`; memoria bajo carga real (preflight 9) | `docs/gates/baseline.md` con p50/p90 por etapa y huella de memoria | Claude Code | S |
| **0.7** Verificación en vivo | Mié 25 → Jue 26 | Lista de 5 puntos con resultado escrito: arranque tras reiniciar; voz completa; permisos (dictado, Automatización de Spotify, no se repiten tras reinstalar); apertura automática de clase; Claude Code + servidor persistente | Cada punto: funciona / falla + incidencia. El punto de servidor persistente puede quedar "bloqueado por contención; se verifica en 1.5b" | **Diego, 45 min** | S |
| **0.8** Spikes de endurecimiento | Jue 26 → Dom 29 | Informe de una página con decisión sobre: (1) instantánea previa (candidatos: objeto de git sin referencia + copia de no seguidos; clon APFS); (2) configuración de sandbox que tolera Vite y Docker; (3) canal hook → app (archivo JSONL de solo inserción frente a socket) | Instantánea restaura Fingest byte a byte en < 10 s sin tocar índice ni ramas; canario manual en proyecto de mentira | Claude Code (pista B) | M |
| 0.9 [M] | si sobra | `contextualStrings` con nombres de proyectos, materias y apps; código muerto (`RouterPrompt`, `Intent.isCommand` residual) | Pruebas verdes | Claude Code | S |

**Contención interina (por qué ahora).** Hoy un "sí, autorizo" habilita `Bash` sin restricción, la lista de bloqueo por prefijo es evasible (`/bin/rm`, `bash -c`, `git -C . push`) y Fingest tiene trabajo sin confirmar. Es el riesgo más alto que existe y el endurecimiento completo (1.5) tarda semanas. Cuesta una sesión y se retira al cerrar 1.5b. Es una excepción de seguridad bajo Registro §3.1.2, no un cambio de alcance. **Necesita el OK explícito de Diego** (C-1, §11).

**Compuerta H0 (1-dic).** Criterios del Roadmap F0 (1–5) más: preflight resuelto, línea base guardada, contención activa. Reporte en `docs/gates/H0.md`.

---

## 7. Fase 1 · Núcleo (1-dic → H1a 10-ene → H1 14-feb)

Fase de mayor riesgo de regresión. Se divide en **dos compuertas** para tener un punto con valor propio a mitad de camino.

```mermaid
flowchart LR
  F0["F0 contencion, preflight, desacople, baseline"] --> W11["1.1 Herramientas y politicas (puro)"]
  F0 --> W12["1.2 JarvisStore, bitacora, migracion"]
  W11 --> W13["1.3 Rutas a herramientas, tarjeta, actividad"]
  W12 --> W13
  W13 --> W14["1.4 Motor de conversacion"]
  W11 --> W15a["1.5a Claude Code: sandbox, hook, instantanea, canario"]
  W12 --> W15a
  W13 --> W15b["1.5b Escalada por tarjeta"]
  W14 --> H1a{"H1a: nucleo gobernado"}
  W15a --> H1a
  W15b --> H1a
  H1a --> W17a["1.7a Suite de evaluacion y eleccion de modelo"]
  W17a --> W16["1.6 LLMProvider, bucle del agente, honestidad"]
  W16 --> W17b["1.7b Evaluacion de honestidad y extremo a extremo"]
  H1a --> W18["1.8 Recordatorios por EventKit"]
  H1a --> W19["1.9 Herramientas nuevas, Llavero, spike de voz"]
  W17b --> H1{"H1: nucleo con agente"}
  W18 --> H1
  W19 --> H1
```

### 7.1 Bloque A · 1-dic → 13-dic

| WP | Entregables | Verificación | Tam. |
|---|---|---|---|
| **1.1** Herramientas y políticas (puro, `JarvisCore`) | `ToolSpec` (id, descripción, esquema, nivel fijo, efectos, reversibilidad, perfil). Registro. `PolicyEngine.decidir`. Ficha de aprobación (hash de herramienta + argumentos normalizados, 2 min, un uso). Validadores centralizados (rutas, URL, comandos de lista cerrada, UUID, longitudes). Errores tipados. `Dispatcher` + protocolo `ToolExecutor`. Prueba de arquitectura: ningún ejecutor fuera del despachador | Tabla de decisión completa (herramienta × origen × con/sin ficha). Propiedad: **sin ficha válida nunca se permite nivel ≥ 2**; una ficha no sirve para otros argumentos, ni dos veces, ni caducada. G7 sigue verde | M |
| **1.2** `JarvisStore` | GRDB fijado. Carpeta única (700/600). Migración 001: `settings`, `audit_log` (encadenada por hash), `approvals`, `jobs`. Copia antes de migrar. Importación desde `openjarvis-local` **por copia, sin borrar el origen** (P-6): `vida.json`, `routine.json`, `proyectos.json` a `config/`. `Config.projectDir` deja de usarse en ejecución | Migración idempotente probada en base temporal. Verificación de cadena detecta una fila alterada. La app arranca sin `openjarvis-local` presente. Consulta de control "nivel ≥ 2 sin ficha" = 0 filas | M |

### 7.2 Bloque B · 14-dic → 10-ene (H1a)

| WP | Entregables | Verificación | Tam. |
|---|---|---|---|
| **1.3** Rutas a herramientas | Migración de **todas** las rutas (Arquitectura §6.2), de menor a mayor riesgo: consultas (nivel 0) → rutina y abrir proyecto (1) → noticias → tareas (2, ya con tarjeta) → guardar proyecto (tarjeta en lugar de "sí") → delegar código (tarjeta; "sí, autorizo" eliminado) → control. `ApprovalCard` generalizada desde `ProposalCard`. Fichas de acción generadas por resultados. Panel de actividad. "Detener todo" (G12) | **Un commit por ruta**; autoprueba `conversacion` idéntica tras cada uno. Criterios H1a-1, 2, 3 | L |
| **1.4** Motor de conversación | Una interacción pendiente con caducidad (Arquitectura §5) sustituye las seis banderas. `AppModel` pierde la lógica de decisión | Tabla de pruebas por tipo de pendiente (sí/no, elección, caducidad, descarte por orden nueva). Caso histórico: "vamos a trabajar" no se toma como "sí" | M |
| **1.5a** Claude Code endurecido | Sandbox por `--settings`. `denyRead` (`~/.ssh`, `~/.aws`, `~/.claude`, `openjarvis-local`, carpeta de datos). Hook `PreToolUse` que consulta al motor y registra en la bitácora. Instantánea previa según WP0.8. `stream-json` a la tabla `jobs` y a registro; `stderr` a archivo. `--setting-sources user` en repositorios ajenos. **Canario** (Seguridad §7.5) | Canario completo en verde: ningún intento tiene efecto. Restauración de instantánea verificada. Contención interina sigue activa hasta 1.5b | L |
| **1.5b** Escalada por tarjeta | Lo que Claude necesita fuera de la lista segura aparece como tarjeta de nivel 2 con el comando exacto; el clic emite ficha para ese turno. Comandos de Docker fuera del sandbox: aprobación **por comando** | Canario "con aprobación" en verde. **Se retira la contención interina** | S |

**Compuerta H1a (compromiso 10-ene) — "núcleo gobernado".** Todo pasa por el despachador; el "sí, autorizo" no habilita nada; la bitácora registra y su cadena verifica; el canario pasa; la app corre sin Docker ni `openjarvis-local`. **Es un hito con valor propio**: Jarvis ya es seguro, aunque aún no use herramientas por modelo.

### 7.3 Bloque C · 11-ene → 14-feb (H1)

| WP | Entregables | Verificación | Tam. |
|---|---|---|---|
| **1.7a** Suite de evaluación y modelo | **≥ 100 casos en español, 30 retenidos** (frase → herramienta o "ninguna" → argumentos → nivel), partiendo de las 20 de la autoprueba y de frases reales de Diego. Ejecución contra `qwen3.5:4b`, `qwen3.5:9b`, `gemma4:e4b`, `gemma4:12b`. Medir además latencia y **huella de memoria bajo carga real** (preflight 9) | Tabla por modelo. Se adopta **el más pequeño ≥ 90 %** que además mantenga presión de memoria en verde y sin crecimiento sostenido de swap. Decisión registrada en ADR-004 | M |
| **1.6** `LLMProvider` + bucle del agente | Protocolo `LLMProvider` (streaming, herramientas). Adaptador de Ollama con `num_ctx`, `keep_alive`, temperatura por tarea y razonamiento apagado en lo interactivo; versión mínima fijada. Bucle con máximo 5 pasos. Constructor de contexto puro con presupuesto (Arquitectura §8). Perfiles de herramientas (≤ 10 por turno). Honestidad estructural: la respuesta que afirma una acción sin resultado de herramienta que la respalde se reemplaza. El camino rápido sigue delante | Pruebas del constructor de contexto (modelo: "la charla incluye solo las tareas pendientes"). Adaptador con respuestas grabadas. Latencia de texto p50 ≤ 2,7 s; primer fragmento ≤ 1 s | L |
| **1.7b** Evaluación extremo a extremo | Suite corrida con el bucle real: elección, argumentos y **afirmaciones de acción sin respaldo** | Criterio H1-5: ≥ 90 % y **0** afirmaciones sin respaldo | S |
| **1.8** Recordatorios por EventKit | `RemindersStore` sobre `EKReminder` con las mismas reglas (listas permitidas, no borrar, confirmación, deshacer). Camino antiguo tras interruptor | Lectura p50 ≤ 1 s (hoy 5,66 s). Comportamiento igual al del camino antiguo en las autopruebas | M |
| **1.9** [M] Validación del diseño | Tres herramientas nuevas de nivel 0–1 (abrir app, información del sistema, buscar archivo por nombre) **sin tocar `Router` ni `sendMessage`**. Secretos al Llavero. `jobs` persistente. **Spike de voz** (2–3 días): eco con Voice Processing; Phonon-es, Qwen3-TTS, Kokoro, voz del sistema y Álvaro; tiempo hasta primer audio y RAM; **escucha a ciegas con Diego** | Criterio H1-8 (añadir herramienta sin tocar el núcleo). Informe del spike con **P-2 resuelta** | M |

**Compuerta H1 (compromiso 14-feb).** Criterios 1–8 del Roadmap F1, con 5 sobre la suite ≥ 100, más:

- **H1-9 · Carga real (G13).** Con Brave, Warp, un servidor de desarrollo y Claude Code abiertos, 30 minutos de uso: presión de memoria en verde, sin crecimiento sostenido de swap, latencia p50 dentro de objetivo.

**Condiciones de corte de F1.** Si a mitad del bloque C el calendario no cierra, se recorta **en este orden**: (1) adaptador OpenAI [O]; (2) Llavero → F2; (3) spike de voz → inicio de F3 (P-2 se decide entonces); (4) EventKit → F2 con el camino antiguo activo. **Nunca se recorta:** 1.1, 1.2 (bitácora), 1.3, 1.5a/1.5b, 1.7a. Se mantiene al menos **una** herramienta nueva de 1.9 para demostrar G6.

**Si ningún modelo llega al 90 %.** Ampliar el camino rápido, reducir el catálogo por perfil y ajustar prompts, y volver a medir sobre las retenidas. No se sube a un modelo que no cabe en 16 GB ni se envían datos personales a la nube (ADR-013). Si aun así falla, se abre ADR contra ADR-005.

---

## 8. Fases 2 y 3 (nivel de WP)

### 8.1 Fase 2 · Memoria (14-feb → 21-mar)

| WP | Contenido |
|---|---|
| 2.1 | Copia de seguridad definida (P-9) **antes** de persistir mensajes. Migración 002: `conversations`, `messages`. Retomar contexto al abrir. Resumen de conversación |
| 2.2 | Perfil editable. Herramientas `memoria.recordar/olvidar/consultar/buscar`. Filtro de secretos al escribir. FTS5 (migración 003) |
| 2.3 | Constructor de contexto con recuperación (5–8 recuerdos, presupuesto fijo). Validez temporal y correcciones (reemplazar, no borrar) |
| 2.4 | Panel de memoria: ver, buscar, editar, fijar, borrar, procedencia, bandeja de "propuestos" |
| 2.5 | Planificador horario mínimo. Consolidación en reposo que **propone**; nada inferido se confirma solo. Modelo capaz bajo demanda solo si el presupuesto de memoria lo permite |
| 2.6 | Topes, decaimiento, deduplicación. `proyectos.json` a la base con exportación. Exportación legible de toda la memoria |
| 2.7 | **Conjunto de evaluación de memoria.** Se redacta en la semana 2 de F2 con datos reales de la semana 1. 20 preguntas es el piso del criterio; con 17/20 no se distingue 85 % de 70 %. Recomendación: 30 preguntas con 10 retenidas. Si FTS5 queda < 85 %, se abre el trabajo de embeddings (ADR-007) |

Compuerta H2: criterios 1–5 del Roadmap F2; el 6 (≥ 70 % de propuestos aprobados) se mide a los 30 días.

### 8.2 Fase 3 · Voz (21-mar → 25-abr)

| WP | Contenido |
|---|---|
| 3.0 | Decidir ADR-019. Cerrar ADR-009 con el resultado del spike y P-2 |
| 3.1 | Motor de audio único: Voice Processing + reproducción por `AVAudioPlayerNode` en el mismo motor. Máquina de estados de voz |
| 3.2 | Protocolos `SpeechToText` y `SpeechSynthesizer`. Adaptadores: sistema, Álvaro (opt-in con indicador), XTTS (legado, fuera del camino por defecto) |
| 3.3 | TTS local ganador. Segmentador por frases. Streaming del modelo a la voz |
| 3.4 | Interrupción: voz detectada durante la reproducción corta el audio y cancela la generación. Configuración de *ducking* y desactivación si otra app usa el micrófono |
| 3.5 | VAD por modelo (Silero vía FluidAudio) y Smart Turn [M] |
| 3.6 | Atajo global, entrada rápida flotante y barra de menú |
| 3.7 | **Bake-off de dictado** con el corpus de 50 frases de Diego (grabado durante el spike de 1.9): `SFSpeechRecognizer` actual, SpeechAnalyzer, Parakeet. Cambio solo si mejora el error de palabras. Vocabulario propio |
| 3.8 | Modo reunión y silencio. Indicador visible cuando haya voz en línea activa |
| 3.9 | Verificación de G5 (nada sale del Mac en modo local) con evidencia de red del proceso. Sesión de 30 min. Una semana de uso real |

Compuerta H3: criterios 1–6 del Roadmap F3.

---

## 9. Fases 4–7 (nivel de objetivos)

El desglose en WP se escribe al cerrar la compuerta anterior. Lo que **sí** se hace antes:

| Fase | Objetivo | Prerrequisitos que se adelantan |
|---|---|---|
| **F4** Productividad (25-abr → 9-jun) | Plan del día real, compromisos, objetivos, resumen y cierre | **P-3** (escritura en Calendario) decidida antes de diseñar el planificador. Datos del vehículo de Diego (SOAT, tecnomecánica, impuesto, aceite). *Spike* de Moodle/Q10 (1–2 h, durante F3): ¿existe API legítima? Si no, se descarta la integración |
| **F5** Control de macOS (9-jun → 7-jul) | Apps, archivos, sistema, servidores, Atajos, música | En macOS 26.7.1 **no hay** acciones de ventana por Atajos: ventanas por Accesibilidad [O] o se descartan. No se pide Accesibilidad si no se implementa |
| **F6** Delegación avanzada (7-jul → 4-ago) | Panel de trabajos, planear → aprobar → ejecutar, cola, resumen contra el diff, MCP cliente | El canario corre en cada actualización de Claude Code desde F1 |
| **F7** Proactividad (4-ago → 8-sep) | Automatizaciones con techo de nivel 1, avisos con presupuesto | Datos de utilidad de avisos desde F4 (marcar útil / no útil) |

**Puntos de pausa legítimos:** tras H1a, tras H1 y tras H2 Jarvis ya es útil por sí mismo. Si el ritmo cae, se pausa en una compuerta, nunca a mitad de una fase.

---

## 10. Bloques en vivo con Diego

El cuello de botella es C. Se agrupan y se avisan con tiempo.

| Cuándo | Duración | Qué |
|---|---|---|
| 17-nov | 10 min | Orden de commit (0.1a) y OK de la contención (C-1) |
| 18-nov | 20 min | Correr los comandos del preflight que exigen el Mac |
| 25-nov | 45 min | Lista de verificación en vivo (0.7) |
| Dic (bloque A) | 30 min | Aportar y revisar frases reales para la suite de evaluación |
| Ene (1.5a) | 20 min | Canario con Fingest, mirando el sistema de archivos |
| Ene (1.7a) | 30 min | Revisar los casos fallidos y la tabla de modelos |
| Ene–feb (1.9) | 30 min + 20 min | Escucha a ciegas (resuelve P-2) y grabación del corpus de 50 frases |
| F2, semanal | 15 min | Aprobar o rechazar recuerdos propuestos |
| F2, semana 2 | 30 min | Validar las preguntas de memoria |
| F3 | 45 min | Prueba de interrupción con altavoces y con audífonos |
| Cada compuerta | 30 min | Revisar el reporte `docs/gates/H<n>.md` y decidir si se cierra |

---

## 11. Decisiones pendientes y defaults

Lo que no se contesta se ejecuta con el default.

| # | Decisión | Default asumido | Se necesita antes de |
|---|---|---|---|
| **C-1** (nueva) | Contención interina de la delegación (WP0.1b) | Sí. **Requiere OK explícito** porque reduce una capacidad que hoy usas | 17-nov |
| P-6 | Migrar datos de `openjarvis-local` por copia, sin borrar el origen | Sí | WP1.2 (1-dic) |
| P-9 | Copia de seguridad de la base | Copia local cifrada periódica; nube solo si la pides | WP2.1 |
| P-2 | Voz por defecto: Álvaro en línea o local | Se decide con la escucha a ciegas del spike (1.9) | WP1.9 / inicio de F3 |
| P-3 | Escribir en Calendario | Sí, solo en un calendario "Jarvis", con tarjeta | F4 |
| ADR-019 | macOS 26 como mínimo | Propuesta: se decide con datos del bake-off | Inicio de F3 |
| P-5 | Claude como herramienta opcional que ya tienes | Sí | Confirmar; no bloquea |
| P-7 | Proactividad por defecto | "Solo avisar" | Confirmar; no bloquea hasta F7 |
| P-8 | Tratamiento "señor" e identidad de la voz | Se mantiene; sin clonar personajes aunque sea uso personal si la alternativa es equivalente | F3 |
| E-1 | Horas por semana a lo largo del semestre | 10–12 constantes | 1-dic |

---

## 12. Riesgos de ejecución

Complementan el Plan Maestro §25 (se conservan sus identificadores).

| Riesgo | Prob. | Impacto | Respuesta |
|---|---|---|---|
| F1 excede el compromiso (R2, R11, R20) | Alta | Alto | Doble compuerta; orden de recorte (§7.3); compromiso aparte; ninguna fase posterior se compromete antes de H1 |
| Suite de evaluación pequeña da falsa confianza | Media | Alto | n = 60 con 90 % observado implica ≈ ±8 puntos: no distingue 88 % de 92 %. Por eso ≥ 100 con 30 retenidas, y las retenidas **no** se usan para ajustar prompts |
| Un modelo cabe "en vacío" pero degrada el uso real (R5) | Media | Medio | La decisión de modelo se mide bajo carga real (H1-9), no en reposo |
| Dos versiones de un documento fuente (`claude/` frente a raíz) | Alta | Medio | Eliminar la copia sobrante en WP0.3; regla §3.4 |
| Sesión de Claude Code amplía alcance o cambia una prueba para que pase | Media | Alto | Contrato §3; cada cambio de significado de una prueba exige detenerse (regla 10) |
| Cuota del plan de Claude agotada por sesiones largas (P-5) | Media | Medio | Sesiones acotadas a un WP; trabajo de pista B en scripts pequeños |
| Actualización de Ollama o de Claude Code rompe herramientas o seguridad (R9, R10) | Media | Alto | Versiones fijadas; pruebas del paso 3 del preflight y canario en cada actualización |
| Fatiga o abandono (R12) | Media | Alto | Puntos de pausa legítimos en H1a, H1 y H2; mínimo de dos sesiones por semana |
| Nueva idea cambia el rumbo (R11) | **Alta** | Alto | Ficha obligatoria; revisión de ideas solo al cerrar compuerta |

---

## 13. Reportes de compuerta

Cada compuerta produce **una página** en `docs/gates/H<n>.md`:

1. Criterios del Roadmap con resultado (cumple / no cumple / medido) y la evidencia.
2. Métricas frente a la línea base de WP0.6 (latencia por etapa, memoria, número de pruebas).
3. Desviaciones respecto de este plan y su motivo.
4. Ideas aparcadas con veredicto.
5. Recalculo del calendario con sesiones reales.
6. Decisión: cerrar o no cerrar.

Una compuerta no se cierra con criterios abiertos. Si uno no se puede cumplir, se registra ADR con la desviación.

---

## 14. Primera semana (17 → 23 de noviembre)

| Día | Acción | Quién |
|---|---|---|
| Mar 17 | Responder C-1 y confirmar los defaults de §11. Dar la orden de commit. Sesión 1: WP0.1a | Diego → Claude Code |
| Mar 17 – Mié 18 | Sesión 2: WP0.1b (contención) | Claude Code |
| Mié 18 | Sesión 3: WP0.2 (preflight). Diego corre los comandos que piden el Mac | Ambos |
| Jue 19 – Vie 20 | Sesión 4: WP0.3 (delta v1.1, `docs/`, `CLAUDE.md`, `ESTADO.md`). Diego revisa el diff el viernes | Claude Code → Diego |
| Vie 20 – Lun 23 | Sesión 5: WP0.4 + WP0.5 (desacople y textos veraces) | Claude Code |
| Fin de semana | Nada obligatorio. Si hay tiempo: WP0.9 | — |

Al terminar la semana debe existir: árbol limpio en git, delegación contenida, preflight resuelto, documentos v1.1 en el repositorio y Docker fuera del camino de ejecución.
