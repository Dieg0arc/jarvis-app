# JARVIS · Registro de decisiones

> Documento complementario de [`JARVIS_MASTER_PLAN.md`](JARVIS_MASTER_PLAN.md). Contiene las decisiones de arquitectura (ADR), las decisiones pendientes y **el procedimiento para cambiar el plan**.
>
> Versión del plan a la que corresponde: **1.0 — 16 de noviembre de 2026**.

## 1. Cómo usar este registro

- Cada decisión tiene un identificador estable (`ADR-NNN`). No se editan para cambiar su sentido: **se reemplazan** con una nueva que indica a cuál sustituye.
- Estados: `Aceptada` · `Propuesta` (espera confirmación de Diego) · `Reemplazada por ADR-NNN` · `Rechazada`.
- Toda decisión lleva una **condición de revisión**: el hecho concreto que justificaría reabrirla. Si esa condición no se cumple, no se reabre.

## 2. Decisiones

### ADR-001 · Swift y SwiftUI nativos como base
- **Estado:** Aceptada.
- **Contexto:** la app ya es Swift/SwiftUI con SwiftPM; 11.673 líneas, 192 pruebas, lógica pura separada.
- **Decisión:** conservar. La lógica sigue en `JarvisCore` (solo Foundation).
- **Alternativas:** Electron/Tauri (interfaz web); núcleo en Python con interfaz Swift.
- **Motivo:** todo lo que Jarvis necesita del Mac es API nativa (EventKit, Speech, AVAudioEngine con cancelación de eco, Apple Events, NSWorkspace, Llavero, Touch ID). Un núcleo en otro lenguaje pondría un puente delante de cada una.
- **Consecuencia:** los modelos que solo existen en Python (algunos TTS) corren como **servicio local opcional**, nunca como requisito.
- **Revisar si:** una capacidad imprescindible resulta imposible desde Swift.

### ADR-002 · Retirar OpenJarvis y Docker del camino de ejecución
- **Estado:** Aceptada.
- **Contexto:** la app habla directo con Ollama porque el agente del servidor entraba en bucle. Del servidor solo se usa `/health`, `/v1/info` y un plan B. Aun así, la app se declara "desconectada" si el contenedor no responde.
- **Decisión:** el estado "en línea" depende de Ollama. Se eliminan `chatViaServer`, `research` y el arranque del contenedor. `openjarvis-local` queda como archivo histórico; sus scripts y datos migran.
- **Alternativas:** arreglar y adoptar el agente de OpenJarvis; mantenerlo solo como respaldo.
- **Motivo:** costo (Docker Desktop en 16 GB, imagen parcheada, punto de fallo) sin beneficio en el flujo real. Adoptar su agente significaría mover la inteligencia a Python.
- **Consecuencia:** se renuncia a la memoria, trazas y agentes de OpenJarvis, que no se usan. Se toman ideas, no código.
- **Revisar si:** OpenJarvis ofrece una biblioteca nativa embebible en Swift.

### ADR-003 · Abstracción de modelo propia y mínima
- **Estado:** Aceptada.
- **Decisión:** un protocolo `LLMProvider` en `JarvisCore` con formato de mensajes y herramientas de *chat completions* y salida en streaming. Adaptadores: Ollama (principal) y HTTP compatible con OpenAI (opcional).
- **Alternativas:** adoptar el protocolo `LanguageModel` de Apple (macOS 27); usar un SDK de terceros.
- **Motivo:** el protocolo de Apple exige macOS 27 y su SDK; el proyecto apunta a macOS 14 y compila sin Xcode. Un protocolo propio de pocas líneas da independencia de proveedor hoy.
- **Consecuencia:** un adaptador hacia Foundation Models se puede añadir sin tocar el núcleo.
- **Revisar si:** el proyecto fija macOS 27 como mínimo.

### ADR-004 · El modelo local se elige con evaluación propia
- **Estado:** Aceptada con hardware confirmado (MacBook Air M4, 16 GB, macOS 26.7.1; 16-nov-2026). El modelo concreto lo decide WP1.7a.
- **Decisión:** se mantiene `qwen3.5:4b` como modelo rápido. Se evalúan `qwen3.5:9b`, `gemma4:e4b` y `gemma4:12b` con la suite propia (precisión de herramientas en español, latencia, memoria). Se adopta **el más pequeño que supere el umbral** (≥ 90 %). Un modelo mayor puede cargarse bajo demanda para tareas no interactivas.
- **Alternativas:** elegir por rankings públicos; subir directamente a 9B.
- **Motivo:** los rankings discrepan y ninguno mide este caso. En 16 GB la memoria es el recurso escaso.
- **Revisar si:** cambia el hardware o aparece una generación nueva de modelos pequeños.

### ADR-005 · Un agente con herramientas, precedido por un camino rápido determinista
- **Estado:** Aceptada.
- **Decisión:** un solo bucle de agente. Las reglas del `Router` actual se conservan como atajos que producen la misma solicitud de herramienta que produciría el modelo. Los "agentes especializados" son **perfiles** (subconjunto de herramientas + instrucciones). La delegación a Claude Code es una herramienta.
- **Alternativas:** varios agentes coordinados; que el modelo decida todo; seguir solo con reglas.
- **Motivo:** el modelo clasificándolo todo ya falló ("casi todo salía orden"); solo reglas no escala a controlar el Mac; varios agentes multiplican latencia y errores con modelos pequeños.
- **Revisar si:** se mide contaminación de contexto que un perfil no resuelve.

### ADR-006 · SQLite con GRDB y una carpeta de datos única
- **Estado:** Aceptada.
- **Decisión:** `~/Library/Application Support/Jarvis/jarvis.db` (WAL). GRDB.swift en un módulo `JarvisStore`. La configuración editable sigue en JSON dentro de la misma carpeta.
- **Alternativas:** SQLite con API C sin dependencias; SwiftData; seguir con JSON y `UserDefaults`.
- **Motivo:** se necesitan consultas, historial, FTS5 y migraciones. GRDB evita escribir a mano la parte propensa a errores.
- **Consecuencia:** primera dependencia externa del proyecto. Es deliberada y única en la Fase 1.
- **Revisar si:** GRDB deja de mantenerse.

### ADR-007 · Memoria propia: explícita, revisable y con validez temporal
- **Estado:** Aceptada.
- **Decisión:** hechos atómicos en una tabla; lo dicho de forma explícita se confirma al instante; lo inferido queda **propuesto** hasta que Diego lo aprueba; las correcciones reemplazan con fechas, no borran; búsqueda por FTS5 primero, embeddings solo si la evaluación lo exige.
- **Alternativas:** Mem0, Letta, Graphiti; extracción automática sin revisión; base vectorial desde el inicio.
- **Motivo:** el riesgo principal de la memoria es guardar cosas falsas, no la tecnología de búsqueda. A escala personal, texto completo resuelve la mayoría.
- **Revisar si:** menos del 85 % de acierto en el conjunto de preguntas de memoria con FTS5.

### ADR-008 · Recordatorios por EventKit
- **Estado:** Aceptada.
- **Decisión:** sustituir AppleScript → Markdown → analizador y el script de Python por `EKReminder`, conservando las mismas reglas (listas permitidas, no borrar, confirmación, registro con deshacer).
- **Motivo:** lectura actual con mediana de 5,66 s y un máximo registrado de 966 s; EventKit ya se usa para el calendario.
- **Riesgo:** campos que EventKit no exponga. El camino antiguo se mantiene tras un interruptor hasta igualar comportamiento.
- **Revisar si:** EventKit no puede cubrir un caso que hoy funciona.

### ADR-009 · Voz local por defecto, pipeline en cascada interrumpible, motores por medición
- **Estado:** Propuesta (depende de P-2).
- **Decisión:** dictado → modelo en streaming → síntesis por frases, con cancelación de eco para poder interrumpir. La voz por defecto es local. El motor de síntesis se elige por prueba de escucha a ciegas; el de dictado, por error de palabras en un corpus personal. La voz en línea actual y XTTS dejan de ser el camino por defecto.
- **Alternativas:** mantener la voz en línea como principal; modelo de voz a voz.
- **Motivo:** la voz en línea usa un endpoint no publicado que en octubre de 2026 dejó de funcionar para versiones antiguas del cliente, y envía a un tercero todo lo que Jarvis dice. XTTS tiene licencia no comercial sin salida. Los modelos de voz a voz no dejan interponer el control de permisos.
- **Nota:** la elección de Álvaro fue una decisión informada de Diego. Esta ADR no la revoca: la convierte en una **opción** y pide una prueba comparativa.
- **Revisar si:** ninguna voz local supera la prueba de escucha.

### ADR-010 · Seguridad fuera del modelo: políticas en código, cuatro niveles, fichas de aprobación
- **Estado:** Aceptada.
- **Decisión:** motor de políticas puro en `JarvisCore`, denegación por defecto, nivel fijado por la herramienta. La aprobación de nivel 2 es un clic en una tarjeta; la de nivel 3, clic + Touch ID. **Voz y chat no aprueban nivel 2 o superior.**
- **Alternativas:** instrucciones en el prompt; listas de palabras; confirmación verbal.
- **Motivo:** una frase transcrita o un texto leído no prueban la intención de Diego.
- **Consecuencia:** el "sí, autorizo" actual desaparece como mecanismo. Hay algo más de fricción por diseño.
- **Revisar si:** nunca en lo esencial. Los umbrales concretos se ajustan con uso.

### ADR-011 · Claude Code como herramienta opcional y endurecida
- **Estado:** Aceptada.
- **Decisión:** se conserva la integración. Se añaden sandbox del sistema operativo, hook de compuerta, instantánea previa, aprobación por acción y una prueba canario. Jarvis debe funcionar si Claude Code no está.
- **Motivo:** las reglas por texto no son frontera de seguridad según su propia documentación; Claude Code exige un plan de pago, así que no puede ser requisito.
- **Consecuencia:** no se construye una abstracción de "agente de programación" hasta que haya un segundo.
- **Revisar si:** cambia el modelo de permisos de Claude Code (el canario lo detecta).

### ADR-012 · Automatización en proceso, como datos, con techo de nivel 1
- **Estado:** Aceptada.
- **Decisión:** las automatizaciones son filas (disparador, condición, acción, nivel máximo) ejecutadas por la app, por el mismo despachador y motor de políticas. Sin supervisión, nunca por encima de nivel 1.
- **Alternativas:** demonio aparte; `cron`; Atajos como motor principal.
- **Motivo:** la app ya es residente; un segundo proceso duplica estado y permisos.
- **Revisar si:** se necesita ejecutar con la app cerrada.

### ADR-013 · La nube es opcional, apagada y sin datos personales
- **Estado:** Aceptada.
- **Decisión:** ningún servicio externo es requisito. Los proveedores gratuitos con límites pueden activarse para consultas generales; nunca reciben memoria, tareas, agenda ni archivos.
- **Motivo:** las cuotas gratuitas cambian (un proveedor pasó de gratis a pago en 2026) y al menos uno usa el contenido del nivel gratuito para mejorar sus productos.
- **Revisar si:** hay ingresos y se decide pagar por un proveedor con garantías de privacidad.

### ADR-014 · Sin escucha permanente con modelo dedicado, por ahora
- **Estado:** Aceptada.
- **Decisión:** se activa por orbe o por atajo global; dentro de la sesión sigue la detección de "Jarvis" en la transcripción. La palabra de activación permanente queda como opcional de la Fase 3.
- **Motivo:** el motor comercial habitual dejó de ser gratuito; las opciones abiertas añaden una dependencia nativa y activaciones falsas para un beneficio que el atajo cubre mejor en un portátil.
- **Revisar si:** Diego quiere usar Jarvis lejos del teclado de forma habitual.

### ADR-015 · Sin automatización por visión; Accesibilidad solo opcional
- **Estado:** Aceptada.
- **Decisión:** orden de preferencia: API nativa → Atajos → AppleScript → Accesibilidad. Nada de capturas de pantalla + modelo.
- **Motivo:** fiabilidad, latencia, memoria y riesgo.
- **Revisar si:** una tarea de alto valor no tiene otra vía.

### ADR-016 · El Plan Maestro es la fuente de verdad; `ESTADO.md` solo describe el presente
- **Estado:** Aceptada (16-nov-2026; aplicada en WP0.3: `CLAUDE.md` obliga a leer el Plan Maestro y `ESTADO.md` se reduce a lo actual).
- **Decisión:** visión, alcance, arquitectura y fases viven en `docs/`. `ESTADO.md` se reduce a "qué funciona hoy y cómo se prueba". `CLAUDE.md` obliga a leer el Plan Maestro antes de proponer funcionalidades.
- **Motivo:** `ESTADO.md` tiene 35 KB y cifras que se contradicen entre secciones.

### ADR-017 · Módulos mínimos; dividir con motivo medible
- **Estado:** Aceptada.
- **Decisión:** `JarvisCore`, `JarvisStore`, la app y `JarvisSelfTest`. Voz y sistema siguen como carpetas de la app hasta que el tiempo de compilación o el aislamiento de pruebas justifiquen separarlos.
- **Motivo:** evitar abstracciones que no pagan su costo.

### ADR-018 · Uso personal exclusivo: licencias no comerciales admitidas con etiqueta
- **Estado:** Aceptada (16-nov-2026).
- **Decisión:** se admiten componentes de licencia no comercial (Phonon en español, modelos de openWakeWord, XTTS). Cada uno lleva etiqueta `NC` en la Investigación y vive detrás de un protocolo, de modo que revertir cueste un adaptador. XTTS sigue fuera del camino por defecto por **memoria**, no por licencia.
- **Motivo:** Diego usa Jarvis solo para sí mismo; sin comercialización prevista. «No prevista» no es «nunca».
- **Revisar si:** aparece un plan de distribución o de ingresos.

### ADR-019 · macOS 26 como versión mínima
- **Estado:** Propuesta (se decide al iniciar F3, con los datos del bake-off de dictado).
- **Decisión propuesta:** subir el *deployment target* de macOS 14 a 26.
- **A favor:** elimina rutas duales de dictado (`SFSpeechRecognizer` y SpeechAnalyzer) y guardas `@available`; habilita SpeechAnalyzer y Foundation Models sin guardas. **En contra:** ata el proyecto a 26.x; irrelevante con un solo Mac.
- **Revisar si:** se cambia de equipo o se planea distribuir.

## 3. Procedimiento de control de cambios

Este procedimiento existe para que el proyecto no cambie de dirección con cada idea.

### 3.1 Regla general

1. **Una idea nueva no modifica el roadmap.** Entra al registro de ideas (§5) con su evaluación.
2. **El alcance de la fase en curso no se amplía.** Excepciones: fallos de seguridad, pérdida de datos, o algo que impide usar Jarvis.
3. **El roadmap se revisa solo al cerrar una fase.** Ahí se decide qué ideas entran y dónde.
4. **Un cambio de arquitectura exige una ADR nueva** que diga a cuál reemplaza y qué consecuencias tiene.
5. **Cada revisión sube la versión del plan** y deja una línea en el historial (§6).

### 3.2 Evaluación de una idea (ficha obligatoria)

| Pregunta | Respuesta esperada |
|---|---|
| ¿Encaja en "qué es Jarvis" (Plan Maestro §2)? | Sí / No. Si es No, se descarta aquí. |
| ¿Qué problema concreto resuelve y con qué frecuencia? | Diario / semanal / ocasional |
| ¿Existe ya una forma de lograrlo con lo que hay? | — |
| ¿De qué depende? | Fases, herramientas, datos, permisos |
| ¿Toca la arquitectura? | No / Nueva herramienta / Nuevo módulo / Cambia una ADR |
| ¿Cuánto cuesta? | Semanas, memoria, dinero recurrente |
| ¿Qué nivel de permiso implica? | 0–3 |
| ¿Cómo se sabría que funcionó? | Criterio medible |
| **Veredicto** | Ahora (solo por excepción) · Fase N · Ideas · Descartada |

### 3.3 Criterios de priorización

Orden de desempate: seguridad y pérdida de datos → desbloquea otras fases → uso diario → bajo costo → todo lo demás.

Una idea "impresionante" que se usaría una vez al mes va al final, sea cual sea su atractivo.

### 3.4 Qué puede hacer un asistente de IA en sesiones futuras

- Debe leer el Plan Maestro y este registro antes de proponer trabajo.
- Ante una idea nueva de Diego: rellenar la ficha de §3.2 y dar el veredicto. **No** empezar a construir.
- Si cree que una ADR está equivocada: decirlo, explicar por qué y proponer la ADR sustituta. No actuar en contra de una ADR aceptada.

## 4. Decisiones pendientes (necesitan a Diego)

| # | Decisión | Por qué importa | Opción recomendada |
|---|---|---|---|
| **P-1** | ~~Versión de macOS y RAM del Mac~~ | **CERRADA 16-nov-2026:** macOS 26.7.1 (25G241), MacBook Air M4, 16 GB. Dictado nuevo y Foundation Models disponibles; `LanguageModel` y Atajos de macOS 27, no | Dato confirmado |
| **P-2** | Voz por defecto: ¿seguir con Álvaro en línea o pasar a una voz local? | Privacidad, fragilidad y latencia frente a un timbre que Diego ya eligió | Prueba de escucha a ciegas con cuatro candidatos; local si alguno convence |
| **P-3** | ¿Jarvis puede escribir en el Calendario (con aprobación)? | Hoy la regla es solo lectura; sin esto, "organízame el día" solo propone | Sí, únicamente en un calendario propio "Jarvis", con tarjeta |
| **P-4** | ~~¿Uso personal o producto a futuro?~~ | **CERRADA 16-nov-2026:** uso personal y privado, sin comercialización prevista → ADR-018 (licencias NC admitidas con etiqueta) | Dato confirmado |
| **P-5** | Suscripción de Claude: ¿se considera "herramienta que ya tengo"? | La delegación de código depende de ella | **Default asumido (si no se contesta):** Sí, como opcional; Jarvis no debe requerirla |
| **P-6** | Migración de datos fuera de `openjarvis-local` | Mueve `vida.json`, `routine.json`, `proyectos.json`, voces | **Default asumido (si no se contesta):** Sí, con copia y sin borrar el origen |
| **P-7** | Nivel de proactividad por defecto | Cuánto interrumpe Jarvis | **Default asumido (si no se contesta):** "Solo avisar" |
| **P-8** | Tratamiento ("señor") e identidad "Ultron" de la voz | Coherencia del personaje; "Ultron" y el timbre de película son propiedad de terceros | **Default asumido (si no se contesta):** Mantener el tratamiento; nombre e identidad de voz propios si algún día se distribuye |
| **P-9** | Copia de seguridad de la base de datos | La memoria será valiosa y vive fuera de git | **Default asumido (si no se contesta):** Copia local cifrada periódica; nube solo si Diego lo pide |

## 5. Registro de ideas (aparcadas con evaluación)

Estas ideas ya estaban anotadas en `ESTADO.md` o surgieron en la auditoría. Están ubicadas; no hay que volver a discutirlas hasta su fase.

| Idea | Origen | Veredicto |
|---|---|---|
| Recordatorios del vehículo (SOAT, tecnomecánica, impuesto, aceite) | ESTADO.md, pendiente B1 | Fase 4. Bloqueada por datos de Diego |
| Mantener el enfoque en proyectos ("¿en qué vas?") | ESTADO.md, pendiente B2 | Fase 4 (comprobación opcional) → Fase 7 (proactiva) |
| Que Claude haga commit con autorización expresa | ESTADO.md | Fase 6, como herramienta de nivel 3 de Jarvis |
| Mostrar el costo acumulado de Claude | ESTADO.md | Fase 6 (panel de trabajos) |
| Elegir el modelo de Claude | ESTADO.md | Fase 6, opcional |
| Cambiar de rama de git al abrir un proyecto | ESTADO.md | Descartada por ahora: modifica el árbol de trabajo (nivel 3) |
| Olvidar un proyecto hablando | ESTADO.md | Fase 2 (con tarjeta) |
| Claude Code también en el back | ESTADO.md | Fase 6 |
| Enlaces `http://` normales en proyectos | ESTADO.md | Descartada: se mantiene solo `https` y `localhost` |
| Filtrar noticias de gym a "entrenamiento" | ESTADO.md | Menor; cuando moleste |
| Saludo diario con novedades | ESTADO.md | Fase 7 |
| Dictado con vocabulario propio | Auditoría | Fase 0 |
| Control de música (pausa, siguiente, volumen) | Auditoría (`cantDo`) | Fase 5 |
| Correr / desplegar el proyecto por chat o voz (Warp + el comando de cada carpeta, sin Claude) | Diego, 16-nov-2026 | **Hecha de inmediato** por orden expresa: «dile a Claude» no era lo que esperaba y le impedía usar Jarvis (excepción §3.1.2). Solo local (nunca publica) y solo comandos de la lista cerrada |
| Inicio tipo dashboard sobrio (variante «Oscuro · neurona híbrida»), neurona 3D y módulo **Gastos**: gastos anotados hablando o escribiendo («gasté 38 mil en almuerzo»), con tarjeta de confirmación; gráficas y análisis de gastos, tareas y agenda | Diego, 19-nov-2026 | **Hecha de inmediato** por orden expresa de Diego (excepción §3.1.2, mismo caso que «correr el proyecto»). Nivel 1: solo escribe `gastos.json` (local, fuera de git, permiso 600) y SOLO con el clic de Diego en la tarjeta; sin red ni dependencias nuevas (gráficas con Swift Charts del propio sistema). Se sabrá que funcionó si «gasté 38 mil en almuerzo» + Confirmar suma 38.000 a Comida y las gráficas lo reflejan |

## 6. Historial de versiones del plan

| Versión | Fecha | Cambio |
|---|---|---|
| 1.0 | 2026-11-16 | Primera versión: auditoría, investigación, arquitectura objetivo, fases 0–8, ADR-001 a ADR-017 |
| 1.1 | 2026-11-16 | Delta v1.1 (WP0.3): hardware confirmado (P-1, P-4 cerradas); ADR-004 y ADR-016 aceptadas; ADR-018 (uso personal, licencias NC) y ADR-019 (macOS 26 mínimo, propuesta); suite de evaluación ≥ 100 casos; G13 (carga real); WP0.1b y WP0.8; compuertas H1a/H1; fechas de compromiso; preflight en `docs/gates/preflight.md` |

## 7. Plantilla de ADR

```markdown
### ADR-NNN · Título
- **Estado:** Propuesta | Aceptada | Reemplazada por ADR-XXX | Rechazada
- **Fecha:**
- **Reemplaza a:** (si aplica)
- **Contexto:** hechos y restricciones, con evidencia.
- **Decisión:** qué se hace.
- **Alternativas consideradas:** y por qué no.
- **Consecuencias:** lo que se gana, lo que se pierde, lo que obliga a hacer.
- **Revisar si:** condición concreta y observable.
```
