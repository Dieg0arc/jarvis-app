# JARVIS · Roadmap

> Documento complementario de [`JARVIS_MASTER_PLAN.md`](JARVIS_MASTER_PLAN.md) (§26–§28). Detalla cada fase. Las reglas para cambiar este roadmap están en [`JARVIS_DECISION_LOG.md`](JARVIS_DECISION_LOG.md) §3.

## 1. Supuestos de estimación

- Un desarrollador, estudiante, con **10–12 horas efectivas por semana**.
- Implementación asistida por un agente de programación; la **verificación en vivo con Diego** (micrófono, permisos, pantalla desbloqueada) es el cuello de botella real, no la escritura de código. Hoy hay cinco bloques marcados "sin verificar con Diego" en `ESTADO.md`.
- Los rangos son semanas de calendario a ese ritmo. Con el doble de horas, la mitad de tiempo; no menos.
- Costo recurrente de todas las fases imprescindibles: **0**.

## 2. Orden y dependencias

```mermaid
flowchart LR
  F0["F0 Estabilizacion"] --> F1["F1 Nucleo: herramientas, permisos, persistencia"]
  F1 --> F2["F2 Memoria"]
  F1 --> F3["F3 Voz conversacional"]
  F2 --> F4["F4 Productividad y planificacion"]
  F1 --> F5["F5 Control de macOS"]
  F1 --> F6["F6 Delegacion avanzada e integraciones"]
  F2 --> F7["F7 Proactividad"]
  F4 --> F7
  F5 --> F7
  F7 --> F8["F8 Expansion"]
  F6 --> F8
```

Por qué este orden y no el de la propuesta inicial:

| Cambio | Motivo técnico |
|---|---|
| Aparece una **Fase 1 de núcleo** que la propuesta no tenía | Herramientas, permisos, bitácora y base de datos son prerrequisito de **todas** las demás. Sin ellos, cada fase añade ramas al `Router` y banderas al `AppModel`. |
| **La seguridad no es una fase**: va dentro de F1 | Añadir capacidades antes que el motor de políticas es construir deuda de seguridad. |
| **Memoria antes que voz** | La memoria solo depende de F1 y es la mayor brecha frente a la visión. La voz tiene la mayor incertidumbre técnica (eco, elección de motores) y exige más pruebas en vivo. Se reduce el riesgo con un *spike* de voz corto durante F1. |
| **Productividad antes que control amplio de macOS** | "Organízame el día" es el deseo explícito más concreto y depende de memoria + calendario + tareas. |
| **Agentes especializados dejan de ser una fase** | Son perfiles de herramientas (F1) más delegación (ya existe; se amplía en F6). |
| F2 y F3 pueden **solaparse** | Solo comparten F1. |

## 3. Clasificación de funcionalidades

- **[I] Imprescindible:** sin esto la fase no cumple su objetivo.
- **[M] Importante:** se hace en la fase salvo que aparezca un bloqueo.
- **[O] Opcional:** solo si sobra tiempo; no bloquea el cierre.

---

## Fase 0 · Estabilización y verdad

**Objetivo.** Dejar el sistema actual guardado, verificado en vivo, con documentación veraz y sin la dependencia que ya no aporta. No añade funcionalidades.

**Funcionalidades**

- [I] Guardar en git el trabajo pendiente (12 archivos modificados, 3 nuevos). *Requiere la orden de Diego.*
- [I] **WP0.1b · Contención interina** (excepción de seguridad, Registro §3.1.2): sin `Bash` libre, «sí, autorizo» no cambia permisos, no se delega con cambios sin guardar. Se retira al cerrar WP1.5b.
- [I] Lista de verificación en vivo, con resultado anotado: arranque automático tras reiniciar; flujo de voz completo (habla, escucha, responde); permisos (dictado, Automatización de Spotify, que no se repitan tras reinstalar); Claude Code con un servidor persistente (Vite); apertura automática de clase.
- [I] Retirar la dependencia de OpenJarvis/Docker en ejecución: "en línea" pasa a depender de Ollama; fuera `chatViaServer`, `research` y el arranque del contenedor.
- [I] Textos veraces: cadenas de `Info.plist`, comentario de privacidad de `VoiceService`, comentario obsoleto de `docker-compose.yml`.
- [I] `ESTADO.md` reducido a estado actual + enlace al Plan Maestro; `CLAUDE.md` con una línea que haga obligatorio leer `docs/JARVIS_MASTER_PLAN.md`.
- [I] **WP0.8 · Spikes de endurecimiento:** instantánea previa, sandbox que tolere Vite y Docker, canal hook → app.
- [M] Código muerto: `RouterPrompt`, usos residuales de `Intent.isCommand`.
- [M] Autopruebas fuera del ejecutable de producción (objetivo `JarvisSelfTest`).
- [M] Vocabulario del dictado: nombres de proyectos, materias y apps en `contextualStrings`.
- [M] Línea base de métricas: informe automático a partir de `latency.log`.
- [O] Guion de comprobación previo a `git push` (pruebas + compilación).

**Requisitos previos.** Ninguno. **Datos que debe dar Diego:** cerrado (M4, 16 GB, macOS 26.7.1).

**Arquitectura involucrada.** `JarvisClient`, `Config`, documentación, `Package.swift`.

**Tecnologías.** Las actuales. **Costo.** 0. **Dificultad.** Baja.

**Riesgos.** Que al quitar Docker falle algo que dependía de él sin saberlo (mitigación: la autoprueba `conversacion` antes y después). Que la verificación en vivo destape errores de voz o permisos que alarguen la fase.

**Tiempo.** 1–2 semanas.

**Criterios de aceptación**

1. `git status` limpio y remoto al día.
2. Las 193 pruebas y la autoprueba `conversacion` pasan **con Docker apagado**.
3. Cada punto de la lista en vivo tiene resultado escrito (funciona / falla + incidencia).
4. Ninguna cadena de permisos afirma algo falso.
5. `ESTADO.md` no contiene cifras contradictorias.

**Pruebas.** Suite existente; autopruebas `conversacion`, `proyectos`, `voz`; comprobación manual en vivo.

**Terminada cuando** los cinco criterios se cumplen y hay una medición base de latencia y memoria guardada.

---

## Fase 1 · Núcleo: herramientas, permisos y persistencia

**Objetivo.** Convertir a Jarvis de "enrutador de frases" en "agente con herramientas gobernadas por políticas", sin perder nada de lo que hoy funciona.

**Funcionalidades**

- [I] Registro de herramientas y despachador único; migración de **todas** las rutas actuales a herramientas (tabla en `JARVIS_ARCHITECTURE.md` §6.2).
- [I] Motor de políticas con cuatro niveles y fichas de aprobación; tarjeta genérica de aprobación en la interfaz.
- [I] Base de datos (SQLite + GRDB), carpeta de datos única y migración desde `openjarvis-local`.
- [I] Bitácora de auditoría y panel "Historial de actividad".
- [I] `LLMProvider` + adaptador de Ollama con **streaming** y **llamadas a herramientas**.
- [I] Bucle del agente con límite de pasos; el camino rápido determinista se conserva delante.
- [I] Motor de conversación (una interacción pendiente con caducidad) en lugar de las banderas de `AppModel`.
- [I] **Endurecimiento de Claude Code:** sandbox, hook `PreToolUse`, instantánea previa, aprobación por tarjeta, prueba canario.
- [I] Suite de evaluación de herramientas (≥ 100 frases, 30 retenidas) y **elección del modelo por datos**.
- [M] Recordatorios por EventKit (retira AppleScript + Python + Markdown intermedio).
- [M] Juego inicial de herramientas nuevas de nivel 0–1 para validar el diseño: abrir app, información del sistema, buscar archivo por nombre.
- [M] Tabla `jobs`: los trabajos delegados sobreviven al cierre de la app.
- [M] Secretos en el Llavero.
- [M] *Spike* de voz (2–3 días): medir cancelación de eco y los candidatos de TTS en el Mac real. Solo mediciones; decide la Fase 3.
- [O] Adaptador HTTP compatible con OpenAI para nube opcional (apagado).

**Requisitos previos.** Fase 0.

**Arquitectura involucrada.** `JarvisCore` (nuevos: herramientas, políticas, bucle, motor de conversación), nuevo `JarvisStore`, `AppModel` (se adelgaza), `ClaudeCode`/`ClaudeRunner`.

**Tecnologías.** GRDB.swift (primera dependencia externa), API de herramientas de Ollama, EventKit, LocalAuthentication, Keychain, opciones de sandbox y hooks de Claude Code.

**Costo.** 0. **Dificultad.** Alta. Es la fase de mayor riesgo de regresión.

**Riesgos**

| Riesgo | Mitigación |
|---|---|
| Regresiones al mover rutas a herramientas | Migrar una ruta por vez; las pruebas de `Router` se convierten en pruebas de camino rápido; la autoprueba `conversacion` debe pasar tras cada paso |
| El modelo de 4B elige mal la herramienta | El camino rápido sigue cubriendo lo conocido; ≤ 10 herramientas por turno; evaluar 9B/12B |
| Errores de herramientas de Ollama con Qwen 3.5 | Fijar versión mínima; prueba de regresión |
| Sandbox de Claude incompatible con el flujo real (Docker, Vite) | Probar con Fingest; excepciones explícitas con aprobación por comando |
| EventKit no expone algo que hoy se usa | Mantener el camino antiguo detrás de un interruptor hasta igualar comportamiento |

**Tiempo.** 5–7 semanas.

**Criterios de aceptación**

1. Todas las frases de la autoprueba `conversacion` producen el mismo resultado que antes.
2. Ninguna ejecución de nivel ≥ 2 sin ficha (prueba de propiedad + consulta de control de la bitácora).
3. "Sí, autorizo" por voz **no** habilita nada de nivel 2.
4. Prueba canario de Claude Code en verde (`JARVIS_SECURITY_MODEL.md` §7.5).
5. Suite de evaluación (≥ 100 casos, 30 retenidos): ≥ 90 % de elección correcta de herramienta y 0 afirmaciones de acción sin respaldo, con el modelo elegido.
6. Latencia de texto no peor que la línea base (p50 ≤ 2,7 s) y primer fragmento en streaming ≤ 1 s p50.
7. Lectura de tareas ≤ 1 s p50 (hoy 5,7 s).
8. Añadir una herramienta nueva no requiere tocar el `Router` ni `sendMessage`.
9. **Carga real (G13):** con Brave, Warp, un servidor de desarrollo y Claude Code abiertos, 30 min de uso: presión de memoria en verde, sin crecimiento sostenido de swap, latencia p50 dentro de objetivo.

**Pruebas.** Unitarias del motor de políticas (tabla de decisión completa, propiedades), del motor de conversación, del registro; integración del adaptador de Ollama con respuestas grabadas; migraciones de la base de datos; evaluación con modelo real; canario.

**Compuertas de F1:** H1a (núcleo gobernado, tras WP1.1–1.5b; compromiso 10-ene-2027) y H1 (núcleo con agente, criterios 1–9; compromiso 14-feb-2027). **Terminada cuando** los nueve criterios se cumplen y `AppModel` ya no contiene lógica de decisión.

---

## Fase 2 · Memoria personal

**Objetivo.** Que Jarvis recuerde entre sesiones, de forma visible, corregible y acotada.

**Funcionalidades**

- [I] Persistencia de conversaciones y mensajes; al abrir la app se retoma el contexto.
- [I] Perfil (memoria núcleo) editable, siempre en contexto.
- [I] Recuerdos explícitos: "recuerda que…", "olvida que…", "¿qué sabes de…?".
- [I] Búsqueda de texto completo (FTS5) sobre recuerdos y conversaciones; herramienta `memoria.buscar`.
- [I] **Panel de memoria:** ver, buscar, editar, fijar, borrar; procedencia de cada recuerdo.
- [I] Consolidación en reposo: extrae candidatos, los deja **propuestos** para aprobar.
- [I] Corrección con validez temporal (reemplazar, no borrar) y resumen de conversación.
- [M] Límites y decaimiento: tope por categoría, archivado por desuso, deduplicación.
- [M] Planificador horario mínimo (necesario para la consolidación).
- [M] Proyectos (`proyectos.json`) a la base de datos, con exportación.
- [M] Exportación legible de toda la memoria (Markdown/JSON).
- [O] Embeddings y búsqueda híbrida — **solo si** la evaluación muestra fallos por paráfrasis.

**Requisitos previos.** Fase 1 (base de datos, herramientas, proveedor).

**Arquitectura involucrada.** `JarvisStore`, lógica de memoria y constructor de contexto en `JarvisCore`, panel nuevo.

**Tecnologías.** SQLite FTS5; para la etapa opcional, modelo de embeddings en Ollama y Accelerate.

**Costo.** 0. **Dificultad.** Media-alta (la dificultad está en la calidad de la extracción, no en el almacenamiento).

**Riesgos**

| Riesgo | Mitigación |
|---|---|
| Recuerdos falsos o triviales | Nada inferido se confirma solo; filtros; aprobación en el panel |
| Crecimiento sin control | Topes, decaimiento, deduplicación, métrica de tamaño |
| El contexto se llena de recuerdos irrelevantes | Máximo 5–8 por turno; presupuesto de tokens fijo |
| Datos sensibles guardados | Filtro por patrones; todo borrable; base fuera de git |

**Tiempo.** 4–6 semanas.

**Criterios de aceptación**

1. Tras cerrar y abrir, Jarvis responde correctamente a 20 preguntas sobre cosas dichas en días anteriores (conjunto de prueba fijo): ≥ 85 %.
2. Un recuerdo corregido no vuelve a aparecer en su versión antigua.
3. Borrar un recuerdo desde el panel lo elimina del contexto en el turno siguiente.
4. Ningún recuerdo inferido pasa a confirmado sin acción de Diego.
5. La recuperación añade ≤ 50 ms p90.
6. Tras 30 días de uso, ≥ 70 % de los recuerdos propuestos se aprueban (si no, la extracción es ruido).

**Pruebas.** Unitarias de ranking, deduplicación, validez temporal; migraciones; conjunto de preguntas de memoria; prueba de que ningún secreto de ejemplo llega a la tabla.

**Terminada cuando** los criterios 1–5 se cumplen; el 6 se revisa al mes.

---

## Fase 3 · Voz conversacional

**Objetivo.** Hablar con Jarvis mientras se trabaja: respuesta rápida, interrumpible, local.

**Funcionalidades**

- [I] Respuesta hablada por frases según llegan del modelo (depende del streaming de F1).
- [I] **Interrupción:** la voz de Diego corta la de Jarvis y cancela la generación (Voice Processing + reproducción por el mismo motor).
- [I] Voz local por defecto, elegida por prueba de escucha; la voz en línea queda como opción explícita.
- [I] Atajo global de teclado: pulsar para hablar.
- [I] VAD por modelo en lugar de umbral de energía.
- [I] Abstracciones `SpeechToText` y `SpeechSynthesizer`; retirada de XTTS del camino por defecto.
- [M] Fin de turno con clasificador (Smart Turn) además del silencio.
- [M] Corpus personal de 50 frases y medición de error de palabras; cambio de motor de dictado **solo si** mejora.
- [M] Indicadores visuales de cada estado; transcripción en vivo (ya parcial).
- [M] "Modo reunión": detecta llamada o evento y no habla.
- [O] Palabra de activación permanente con modelo dedicado.
- [O] Voz propia diseñada (Qwen3-TTS) para tener identidad sin clonar a terceros.

**Requisitos previos.** Fase 1. Resultados del *spike* de voz.

**Arquitectura involucrada.** Carpeta `Voz/` de la app; `Wake` y frases en `JarvisCore`.

**Tecnologías.** AVAudioEngine (Voice Processing), Speech o FluidAudio (Parakeet, Silero), TTS elegido (Phonon vía Ollama, Kokoro vía FluidAudio, Qwen3-TTS vía mlx-audio o voz del sistema), `RegisterEventHotKey`.

**Costo.** 0. **Dificultad.** Alta (audio en tiempo real, mucha prueba manual).

**Riesgos**

| Riesgo | Mitigación |
|---|---|
| La cancelación de eco atenúa Spotify o choca con Meet/Zoom | Configurar el *ducking*; desactivar el modo interrumpible cuando otra app usa el micrófono; con audífonos, sin problema |
| Ninguna voz local convence | La voz en línea sigue disponible como opción; la decisión es de Diego |
| El TTS de calidad no cabe en memoria junto al LLM | Presupuesto de memoria (Investigación §16): opción ligera por defecto |
| Activaciones falsas con el micrófono siempre abierto | El micrófono abierto solo dentro de una sesión iniciada por atajo u orbe |
| Motor de dictado nuevo peor con el acento de Diego | Se decide con su corpus, no con benchmarks ajenos |

**Tiempo.** 4–6 semanas.

**Criterios de aceptación**

1. Fin de frase → primer audio ≤ 1,5 s p50 y ≤ 2,5 s p90, medido en `latency.log`.
2. Interrumpir a Jarvis lo calla en ≤ 300 ms y la frase nueva se entiende, en 9 de 10 intentos con altavoces.
3. Con el modo local activo, **ningún** texto sale del Mac (verificable por registro de red del proceso).
4. Error de palabras en el corpus personal ≤ el del motor actual.
5. 30 minutos de sesión de voz sin cuelgues ni estados atascados.
6. Jarvis no habla durante un evento marcado como clase o reunión.

**Pruebas.** Unitarias de segmentación por frases, máquina de estados de voz y `Wake`; autoprueba `voz` ampliada con audio pregrabado; sesión manual guiada.

**Terminada cuando** los seis criterios se cumplen en uso real durante una semana.

---

## Fase 4 · Productividad y planificación

**Objetivo.** Que "organízame el día de mañana" produzca un plan real, y que Jarvis lleve el seguimiento de compromisos.

**Funcionalidades**

- [I] **Planificador del día:** asignación determinista de tareas a huecos libres con duraciones, prioridades y fechas límite; el modelo aporta estimaciones y redacción. Resultado como propuesta editable.
- [I] Escritura en el calendario con aprobación (bloques de trabajo) — *requiere decisión de Diego: hoy la regla es solo lectura*.
- [I] Modelo de **objetivos → proyectos → tareas** y de **compromisos** ("le dije a X que…") con fecha.
- [I] Resumen diario (mañana) y cierre del día (qué se hizo, qué se mueve).
- [I] Recordatorios contextuales por tiempo y por evento.
- [M] Seguimiento de hábitos (registro simple + racha).
- [M] Organización académica: materias, entregas, exámenes desde el calendario y la memoria.
- [M] Libreta ampliada: vehículo (SOAT, tecnomecánica, impuesto, aceite) y cobros — pendiente de datos de Diego.
- [M] GitHub de lectura: PR, incidencias y CI de los proyectos (`gh` o API).
- [M] Enfoque en proyectos: comprobación opcional "¿en qué vas?".
- [O] Integración con Moodle/Q10 más allá de abrir la web — **solo tras un *spike* que confirme una API utilizable**.
- [O] Importación manual de movimientos financieros (CSV).

**Requisitos previos.** Fases 1 y 2.

**Arquitectura involucrada.** Lógica de planificación en `JarvisCore` (extiende `FreeSlots`, `DayBrief`, `LifeBook`), tablas nuevas, panel de planificación.

**Tecnologías.** EventKit (escritura), UserNotifications, `gh`.

**Costo.** 0. **Dificultad.** Media.

**Riesgos.** Planes poco realistas por malas estimaciones de duración (mitigación: aprender de la duración real). Convertirse en "otra app de tareas" (mitigación: Recordatorios y Calendario siguen siendo la fuente de verdad; Jarvis planifica, no duplica).

**Tiempo.** 5–7 semanas.

**Criterios de aceptación**

1. "Organízame el día de mañana" devuelve en ≤ 10 s un plan que respeta el 100 % de los eventos del calendario y no asigna nada fuera de huecos libres (prueba automática sobre casos fijos).
2. Ningún bloque se escribe en el calendario sin aprobación.
3. El resumen de la mañana coincide con los datos reales (sin invenciones) en 10 días seguidos.
4. Los compromisos con fecha generan aviso el día correcto.
5. Diego usa el plan del día al menos 4 de cada 7 días durante dos semanas.

**Pruebas.** Unitarias del planificador (casos límite: día lleno, tareas sin duración, solapes, zona horaria); pruebas de extracción de compromisos; uso real.

**Terminada cuando** los criterios 1–4 se cumplen; el 5 se evalúa a las dos semanas.

---

## Fase 5 · Control de macOS

**Objetivo.** Operar el Mac con lenguaje natural dentro de límites claros.

**Funcionalidades**

- [I] Apps: abrir, activar, cerrar (con aprobación si hay documentos sin guardar), listar.
- [I] Archivos: buscar (Spotlight), abrir, mostrar en Finder, leer texto y PDF dentro de carpetas registradas.
- [I] Sistema: batería, disco, red, procesos, puertos en uso.
- [I] Servidores de desarrollo: listar, arrancar y detener los de un proyecto registrado.
- [I] Ejecutar **Atajos** por nombre (lista aprobada).
- [I] Música: pausa, siguiente, volumen (hoy solo "reproducir playlist").
- [M] Crear documentos y notas; organizar carpetas (mover = nivel 2, con deshacer).
- [M] Biblioteca de AppleScript de lista cerrada para apps concretas.
- [M] Ventanas: disposiciones guardadas. **En macOS 26.7.1 no hay acciones de ventana por Atajos (son de macOS 27):** por Accesibilidad [O] o se descarta; no se pide Accesibilidad si no se implementa.
- [O] Automatización de interfaz por Accesibilidad para una app concreta sin API.
- [O] Herramienta de shell genérica bajo sandbox y lista de binarios.

**Requisitos previos.** Fase 1.

**Arquitectura involucrada.** Adaptadores de sistema; cada capacidad es una herramienta con nivel.

**Tecnologías.** NSWorkspace, NSMetadataQuery, PDFKit, IOKit, `shortcuts`, AppleScript; Accesibilidad solo en lo opcional.

**Costo.** 0. **Dificultad.** Media.

**Riesgos.** Explosión del número de herramientas (mitigación: perfiles y tope de ~10 por turno). Permiso de Accesibilidad como puerta a acciones peligrosas (mitigación: opcional, nivel 2, aplicación por aplicación).

**Tiempo.** 3–5 semanas.

**Criterios de aceptación**

1. 30 órdenes representativas de control del Mac: ≥ 90 % correctas; 0 acciones de nivel 2 sin tarjeta.
2. Toda operación de archivos tiene deshacer verificado.
3. Jarvis no puede leer fuera de las carpetas registradas (prueba).
4. No se pide Accesibilidad si lo opcional no se implementa.

**Pruebas.** Unitarias de validación de rutas y argumentos; autoprueba en modo simulado (como `JARVIS_SIN_ABRIR`); manual.

**Terminada cuando** los cuatro criterios se cumplen.

---

## Fase 6 · Delegación avanzada e integraciones

**Objetivo.** Hacer de la delegación un flujo de trabajo completo y abrir Jarvis a herramientas externas.

**Funcionalidades**

- [I] Panel de trabajos con progreso en vivo (eventos de `stream-json`), costo/consumo y resultado.
- [I] Flujo **planear → aprobar → ejecutar** para encargos grandes (modo de planificación de Claude Code).
- [I] Cola de trabajos; varios proyectos; reanudar tras reinicio.
- [I] Resumen hablado y escrito de lo que cambió (a partir del diff, no de la palabra del agente).
- [M] Herramienta de investigación: buscar y resumir fuentes con citas (delegada).
- [M] Cliente MCP: consumir servidores de herramientas externos, cada herramienta con nivel asignado.
- [M] Confirmación de cambios en git como herramienta de nivel 3 **de Jarvis** (Touch ID).
- [O] Exponer las herramientas de Jarvis como servidor MCP para Claude Code.
- [O] Segundo agente de programación detrás de un protocolo común — **solo cuando exista un segundo real**.

**Requisitos previos.** Fase 1 (seguridad de la delegación ya resuelta).

**Tecnologías.** CLI de Claude Code, SDK de MCP en Swift.

**Costo.** 0 adicional (usa la suscripción de Claude existente). **Dificultad.** Media.

**Riesgos.** Cambios de comportamiento de Claude Code entre versiones (mitigación: canario en cada actualización). Dependencia de un producto de pago (mitigación: es una herramienta opcional; Jarvis funciona sin ella).

**Tiempo.** 3–5 semanas.

**Criterios de aceptación**

1. Un encargo real sobre Fingest se sigue paso a paso en el panel y termina con resumen verificable contra el diff.
2. Cerrar Jarvis a mitad de un encargo no pierde el seguimiento.
3. El canario sigue en verde.
4. Una herramienta MCP externa se puede añadir y queda sujeta al motor de políticas.

**Terminada cuando** los cuatro criterios se cumplen.

---

## Fase 7 · Proactividad y automatización

**Objetivo.** Que Jarvis ayude sin que se le pida, con límites y sin molestar.

**Funcionalidades**

- [I] Motor de automatizaciones: disparadores de tiempo, evento y condición; acciones = herramientas; techo de nivel 1 sin supervisión.
- [I] Panel de automatizaciones: crear, pausar, ver historial; crear por lenguaje natural con confirmación.
- [I] Niveles de proactividad y presupuesto diario de interrupciones.
- [I] Avisos proactivos: tareas atrasadas, compromisos, preparación antes de un evento.
- [M] Detección de problemas en proyectos (CI en rojo, servidor caído, rama sin subir).
- [M] Sugerencias de automatización a partir de acciones repetidas en la bitácora.
- [M] Aprendizaje de preferencias por retroalimentación (útil / no útil).
- [O] Revisión semanal generada.

**Requisitos previos.** Fases 2, 4 y 5.

**Tecnologías.** Planificador en proceso, NSWorkspace/EventKit/FSEvents como fuentes de eventos, UserNotifications.

**Costo.** 0. **Dificultad.** Media-alta (lo difícil es no ser molesto).

**Riesgos.** Fatiga de avisos → se apaga y se abandona (mitigación: por defecto "solo avisar", presupuesto bajo, métrica de avisos útiles). Acciones autónomas equivocadas (mitigación: techo de nivel 1, bitácora, deshacer).

**Tiempo.** 4–6 semanas.

**Criterios de aceptación**

1. Ninguna automatización ejecuta nivel ≥ 2 sin aprobación (consulta de control).
2. ≥ 60 % de los avisos proactivos marcados como útiles tras dos semanas.
3. Ningún aviso hablado durante clase o reunión.
4. "Detener todo" cancela todas las automatizaciones en curso.
5. Una automatización perdida por el Mac dormido se comporta según su política.

**Terminada cuando** los cinco criterios se cumplen durante dos semanas de uso.

---

## Fase 8 · Expansión (abierta, no comprometida)

Solo se inicia con una actualización formal del Plan Maestro.

| Candidato | Condición para considerarlo |
|---|---|
| Modelo local mayor / hardware nuevo | Ingresos o cambio de equipo |
| API de pago (LLM, voz) | Ingresos; el adaptador ya existe |
| Acompañante en iPhone / avisos remotos | Necesidad real fuera del Mac |
| Distribución a otras personas | Limpieza de licencias (voces), datos personales fuera del código, firma con Developer ID |
| Finanzas con importación automática | Fuente de datos fiable y legal |
| Domótica | Interés real y dispositivos |

---

## 4. Calendario orientativo

| Fase | Semanas | Acumulado (a 10–12 h/semana) | Compromiso (F1 +30 días) |
|---|---|---|---|
| F0 | 1–2 | 2 | 17-nov → 1-dic |
| F1 | 5–7 (a 3–4 sesiones/semana: 7–12) | 9 | 1-dic → 14-feb (H1a: 10-ene) |
| F2 | 4–6 | 15 | 14-feb → 21-mar |
| F3 | 4–6 (no se solapa con F2; solo se adelantan mediciones y spikes) | 21 | 21-mar → 25-abr |
| F4 | 5–7 | 28 | 25-abr → 9-jun |
| F5 | 3–5 | 33 | 9-jun → 7-jul |
| F6 | 3–5 | 38 | 7-jul → 4-ago |
| F7 | 4–6 | 44 | 4-ago → 8-sep |

**De 7 a 10 meses** hasta completar la Fase 7. Tras la Fase 2 (≈ 3–4 meses) Jarvis ya es cualitativamente otro producto: actúa con herramientas, es seguro y recuerda.

## 5. Las primeras cinco tareas

| # | Tarea | Resultado verificable | Bloqueada por |
|---|---|---|---|
| 1 | **Guardar el trabajo pendiente y sanear la documentación de estado** | `git status` limpio; `ESTADO.md` sin cifras contradictorias; `CLAUDE.md` apunta al Plan Maestro | Orden de Diego para confirmar en git |
| 2 | **Ejecutar la lista de verificación en vivo** (arranque automático, voz completa, permisos, Claude Code + Vite, apertura de clase) | Cada punto con resultado escrito | 30–45 min de Diego frente al Mac |
| 3 | **Desacoplar de OpenJarvis/Docker** | Pruebas y autoprueba `conversacion` pasan con Docker apagado; memoria liberada medida | — |
| 4 | **Cerrar las brechas de la delegación a Claude Code** (aprobación por tarjeta, sandbox, hook, instantánea, canario) | Prueba canario en verde | — |
| 5 | **Crear la suite de evaluación y elegir modelo con datos** (4B vs 9B vs Gemma 4) | Tabla de precisión, latencia y memoria por modelo; decisión registrada | Versión de macOS y RAM |

Las tareas 3–5 pueden avanzar en paralelo a la 2. La tarea 4 se adelanta a la Fase 1 porque es la exposición de mayor riesgo que hay hoy.

## 6. Lo que este roadmap deja fuera a propósito

Ver Plan Maestro §8. En resumen: varios agentes, visión de pantalla continua, modelos de voz a voz, escucha permanente (opcional), automatización por píxeles, envío autónomo de mensajes, integración bancaria, ajuste fino de modelos, multiplataforma, y cualquier servicio de pago como requisito.
