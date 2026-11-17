# JARVIS · Investigación tecnológica

> Documento complementario de [`JARVIS_MASTER_PLAN.md`](JARVIS_MASTER_PLAN.md). Aquí está la evidencia; las decisiones que salen de ella viven en [`JARVIS_DECISION_LOG.md`](JARVIS_DECISION_LOG.md).
>
> **Fecha de corte de la investigación:** 16 de noviembre de 2026.
> **Método:** búsqueda web de fuentes primarias (documentación oficial, repositorios, páginas de modelos, notas de versión) + inspección del repositorio y de los registros de latencia reales del Mac de Diego.

## 0. Cómo leer este documento

### 0.1 Clases de costo (se usan en todas las tablas)

| Clase | Significado |
|---|---|
| **OSS-local** | Código abierto y corre en el Mac. Costo recurrente: 0. Gratis para siempre mientras exista el binario/pesos descargados. |
| **OSS-local (NC)** | Igual, pero la licencia de los pesos es **no comercial**. Sirve para uso personal; bloquea monetizar. |
| **Sistema** | Viene con macOS. Gratis, sin límites publicados, atado a la versión del sistema operativo. |
| **Gratis-límites** | Servicio externo con cuota gratuita. Puede cambiar o desaparecer sin aviso. |
| **Gratis-no-oficial** | Funciona sin pagar pero usa un endpoint que el proveedor no publica para terceros. Riesgo de corte y de términos de uso. |
| **Suscripción** | Pago mensual fijo. |
| **Consumo** | Pago por uso (tokens, minutos). |

### 0.2 Nivel de verificación

- **[V]** verificado en fuente primaria durante esta investigación.
- **[S]** apoyado solo en fuentes secundarias (comparativas, blogs). Tratar como indicio.
- **[NV]** no verificado: dato de conocimiento previo o inferencia. Confirmar antes de depender de él.

### 0.3 Hechos del entorno que condicionan todo

| Hecho | Valor | Origen |
|---|---|---|
| Equipo | MacBook Air, Apple Silicon M4 | `.impeccable.md`; `get_device_info` (arm64) |
| RAM | **16 GB** (confirmado 16-nov-2026) | `sysctl hw.memsize` |
| Versión de macOS | **26.7.1 (25G241)** (confirmado 16-nov-2026). El paquete aún apunta a macOS 14 (ver ADR-019) | `sw_vers`; `Package.swift` |
| Cadena de compilación | Swift 6.3.3 (SDK 26.5; el plan decía 6.2), **solo Command Line Tools (sin Xcode)** | `.build/*.yaml`, `tools/test.sh` |
| Dependencias externas de la app | **Ninguna** (`Package.swift` sin dependencias) | Repositorio |
| Motor LLM actual | Ollama, `qwen3.5:4b-q4_K_M` | `Config.swift`, `data/config.toml` |

Dos de estos hechos son restricciones duras de selección tecnológica:

1. **Sin Xcode**, `swift build` no compila shaders de Metal. Eso descarta usar MLX *dentro del proceso* (mlx-swift) sin instalar Xcode. [V: README de mlx-swift]
2. **16 GB compartidos** entre macOS, navegador, Warp, servidores de desarrollo, Claude Code, el LLM y la voz. Cada componente necesita presupuesto de memoria explícito (ver §16).

---

## 1. Modelos LLM locales

### 1.1 Motor de inferencia

| Motor | Función | Licencia | Costo | macOS | Madurez | Veredicto |
|---|---|---|---|---|---|---|
| **Ollama** | Servidor local de modelos con API HTTP (propia y compatible con OpenAI), llamadas a herramientas, streaming | MIT [NV] | OSS-local | Nativo; desde 0.40 usa el runtime MLX por defecto en Mac para arquitecturas soportadas [S] | Alta (0.40.14, 3-nov-2026 [S]) | **Conservar.** Ya instalado, ya integrado, fuera de proceso (no exige Xcode). |
| llama.cpp (`llama-server`) | Igual, más bajo nivel | MIT [NV] | OSS-local | Nativo | Alta | Respaldo si Ollama regresiona. API compatible con OpenAI: el mismo adaptador sirve. |
| MLX / mlx-lm (Python) | Inferencia MLX | MIT [NV] | OSS-local | Solo Apple Silicon | Alta | No aporta sobre Ollama 0.40 (que ya usa MLX). |
| mlx-swift / mlx-swift-lm | MLX dentro del proceso Swift | MIT [NV] | OSS-local | Requiere **Xcode** para compilar shaders [V] | Media-alta | **Descartado** mientras el proyecto compile solo con Command Line Tools. |
| Apple Foundation Models | LLM del sistema (Apple Intelligence) con API Swift, salida estructurada y herramientas | Propietario | Sistema | macOS 26+; en macOS 27 añade protocolo `LanguageModel` y CLI `fm` [V] | Media | Opcional para tareas pequeñas. Ver §1.3. |

Notas sobre Ollama:

- Ventajas: un solo proceso sirve chat, herramientas, embeddings y (desde 0.40.11) voz; `keep_alive` evita recargas; ya hay instrumentación de latencia contra él.
- Desventajas: es otro proceso que mantener vivo; las plantillas de herramientas por modelo han tenido errores (ver §1.2).
- Problema conocido: el contexto por defecto es pequeño; hay que fijar `num_ctx` de forma explícita, y más contexto = más RAM. [S]
- Costos futuros: ninguno para uso local. Ollama ofrece modelos en la nube de pago; no se usan.
- Documentación: <https://ollama.com> · Repositorio: <https://github.com/ollama/ollama>

### 1.2 Modelos candidatos para 16 GB

| Modelo | Tamaño en Ollama | Herramientas | Licencia | Notas |
|---|---|---|---|---|
| **Qwen 3.5 4B** (actual) | 3,3–4,0 GB [V] | Sí (nativas) [V] | Apache 2.0 [V] | En uso. Latencia real medida: mediana 1,65 s, p90 3,43 s por respuesta corta (563 muestras). |
| **Qwen 3.5 9B** | 6,6 GB (GGUF) / 7,6 GB (build MLX en Mac) [V][S] | Sí [V] | Apache 2.0 [V] | Mejor candidato de calidad en 16 GB según varias comparativas [S]. Pico de memoria ~7,3 GiB con 8K de contexto [S]. |
| Gemma 4 E4B | ~4,5 GB [S] | Sí (función nativa) [S] | Apache 2.0 [V] | Alternativa al 4B. |
| Gemma 4 12B | ~6,7–7 GB a 4 bits [S] | Sí [S] | Apache 2.0 [V] | Alternativa al 9B; multimodal (imagen y audio). |
| gpt-oss 20B | ~13 GB mínimo [S] | Sí | Apache 2.0 [NV] | **Descartado en 16 GB**: no deja margen para nada más. |
| Modelos 27B+ | 15–18 GB | — | — | Fuera de alcance del hardware actual. |

Hallazgos relevantes:

- Toda la familia pequeña de Qwen 3.5 (0.8B, 2B, 4B, 9B) declara en Ollama herramientas nativas, modo de razonamiento y visión. [V: anuncio de Ollama, página del modelo]
- Hubo errores de llamadas a herramientas con Qwen 3.5 en versiones tempranas de Ollama (el modelo imprimía la llamada en vez de ejecutarla; incidencias #14745 y #14493). [V] **Consecuencia:** fijar versión mínima de Ollama y tener una prueba de regresión de herramientas.
- Las comparativas de "mejor modelo para 16 GB" discrepan entre Qwen 3.5 9B y Gemma 4 12B. [S] Ninguna mide español ni las herramientas de Jarvis. **Consecuencia:** la elección se hace con una suite propia (ver Plan Maestro §29), no por rankings.

**Limitación honesta de lo local frente a una API comercial:** un modelo de 4–12B se equivoca más en planificación de varios pasos, aritmética de fechas y seguimiento de instrucciones largas. El repositorio ya lo asume (las fechas las calcula el código, no el modelo). La arquitectura debe seguir ese patrón: el modelo **elige y rellena** herramientas; el código **calcula y ejecuta**. Con esa división, un modelo local es suficiente para las fases 1–5.

### 1.3 Apple Foundation Models (evaluación)

- Función: modelo de lenguaje del sistema accesible desde Swift (`LanguageModelSession`), con generación guiada y herramientas. [V: WWDC25]
- macOS 27 añade un protocolo público `LanguageModel` para enchufar otros modelos (locales o de servidor), un modelo en Private Cloud Compute con 32K de contexto, y la herramienta `fm` en la terminal. [V: WWDC26 sesión 241]
- Límite: la ventana del modelo local es de **4.096 tokens** (algunas fuentes citan 8.192 en ciertos equipos). [V/S]
- Requiere Apple Intelligence activado y hardware compatible. [S]
- Ventajas: 0 GB adicionales de RAM gestionados por Jarvis, sin instalación, gratis.
- Desventajas: contexto muy corto para un agente con herramientas y memoria; comportamiento cambia con cada versión del sistema; exige macOS 26/27; calidad de herramientas en español **[NV]**.
- **En el equipo (macOS 26.7.1):** Foundation Models **disponible**; el protocolo `LanguageModel`, Private Cloud Compute y `fm` (macOS 27) **no**.
- **Veredicto:** no es el motor principal. Candidato para tareas pequeñas y acotadas (clasificar, resumir una línea, extraer un dato) *si* el Mac está en macOS 26+ y una prueba lo justifica. No se adopta su protocolo como abstracción central (ver ADR-003).

---

## 2. LLM gratuitos mediante proveedores externos

Estado a noviembre de 2026. **Ninguno es "gratis para siempre"**: son cuotas promocionales que cambian.

| Proveedor | Cuota gratuita | Clase | Privacidad | Estado |
|---|---|---|---|---|
| Groq | ~30 peticiones/min y ~1.000/día por modelo, con topes de tokens [S] | Gratis-límites | Datos salen del Mac | Vigente [S] |
| Google Gemini API | Modelos Flash gratuitos; los límites ya no se publican como cifra fija, se ven por proyecto en AI Studio [S] | Gratis-límites | **El contenido del nivel gratuito puede usarse para mejorar productos de Google** [S] | Vigente, límites variables |
| OpenRouter (`:free`) | 20/min y **50/día**; 1.000/día tras haber comprado 10 USD de crédito alguna vez [S] | Gratis-límites | Depende del modelo servido | Vigente; el catálogo gratuito rota |
| Cerebras | **Ya no tiene nivel gratuito permanente** desde julio de 2026: crédito de prueba de 5 USD con tarjeta [S] | Gratuito temporal | — | Cambió en 2026 |
| Cloudflare Workers AI | 10.000 "neuronas"/día [S] | Gratis-límites | Datos salen | Vigente [S] |

Lecturas:

- El caso de Cerebras (gratis → de pago en meses) es exactamente el riesgo que la restricción económica quiere evitar. [S]
- Las fuentes discrepan entre sí en cifras concretas. **Antes de integrar cualquiera, leer la página oficial de límites ese día.**

**Veredicto:** la nube gratuita es un **acelerador opcional y apagado por defecto**. Regla: nunca recibe datos personales (tareas, agenda, memoria, archivos). Solo consultas de conocimiento general, y solo si Diego lo activa. La arquitectura lo soporta porque el adaptador "compatible con OpenAI" es el mismo que habla con Ollama.

Alternativas de pago, **solo como referencia futura** (no se adoptan): API de Anthropic, API de OpenAI, Gemini de pago. Entran por el mismo adaptador cuando haya ingresos.

---

## 3. Frameworks de agentes

| Framework | Lenguaje | Licencia | Encaje con Jarvis |
|---|---|---|---|
| LangGraph | Python / TS | MIT [S] | No: obliga a un proceso Python permanente junto a una app Swift. |
| OpenAI Agents SDK | Python / TS | MIT [S] | No, mismo motivo. |
| Claude Agent SDK | Python / TS (+ CLI `claude -p`) | OSS [S] | Solo como **herramienta de delegación** (ya se usa por CLI). Atado a Claude y a un plan de pago. |
| Pydantic AI, smolagents, CrewAI, Google ADK, Microsoft Agent Framework | Python (mayoría) | MIT / Apache [S] | No. |
| **OpenJarvis** (Stanford) | Python (+ Rust), servidor | Apache 2.0 [V] | Es lo que hay hoy detrás de `openjarvis-local`. Ver análisis abajo. |
| **Bucle propio en Swift** | Swift | — | **Elegido.** |

Sobre OpenJarvis en concreto:

- Es un framework local-first de agentes personales, publicado en marzo de 2026 por laboratorios de Stanford. [V]
- El repositorio lo compila en Docker y lo expone en `127.0.0.1:8000`.
- **La app ya no lo usa para conversar:** `JarvisClient` habla directo con Ollama porque el agente del servidor entraba en bucle ("Maximum turns reached", comentario en el código). Lo que queda es: comprobar `/health`, leer `/v1/info`, un plan B de chat y un método `research` sin llamadas.
- Costo de mantenerlo: Docker Desktop encendido, una imagen propia con un Dockerfile parcheado, y la app marcada como "desconectada" si ese contenedor no responde aunque Ollama sí.
- **Veredicto:** retirar la dependencia en tiempo de ejecución (ADR-002). Conserva valor como referencia de diseño (primitivas, memoria, trazas), no como componente.

Criterio de arquitectura (uno o varios agentes):

- La guía pública de Anthropic recomienda empezar con **un solo agente con herramientas** y reservar varios agentes para casos concretos (contaminación de contexto, trabajo paralelizable, especialización). Reporta que las implementaciones multiagente consumen del orden de 3 a 10 veces más tokens para tareas equivalentes. [V]
- Con un modelo local pequeño, multiplicar llamadas multiplica latencia y errores. No hay beneficio que lo pague.

**Veredicto:** un agente, un bucle, muchas herramientas. "Agente de programación", "agente académico", etc. son **perfiles de herramientas** (un subconjunto de herramientas + instrucciones), no procesos ni modelos distintos. Detalle en `JARVIS_ARCHITECTURE.md` §6.

### 3.1 MCP (Model Context Protocol)

- SDK oficial en Swift: `modelcontextprotocol/swift-sdk`, MIT, serie 0.12.x, clasificado "Tier 3" en la lista oficial; exige Swift 6.0+. [S]
- Utilidad para Jarvis: (a) **cliente** para consumir servidores de herramientas de terceros sin escribirlas; (b) **servidor** para exponer las herramientas de Jarvis a Claude Code.
- **Veredicto:** no es necesario para el núcleo. Entra en la Fase 6 como cliente. El formato interno de herramientas se diseña compatible (nombre + JSON Schema) para que el puente sea trivial.

---

## 4. Sistemas de memoria

| Sistema | Qué es | Licencia | Infraestructura | Veredicto |
|---|---|---|---|---|
| Mem0 | Capa de memoria "extraer y recuperar" | Apache 2.0 [S] | Python + vector DB (Qdrant) + SQLite | No: proceso y base adicionales. |
| Letta (MemGPT) | Runtime de agentes con memoria autoeditable | Apache 2.0 [S] | Servidor Python | No: sustituye al agente entero. |
| Zep / Graphiti | Grafo temporal de conocimiento | Apache 2.0 (Graphiti) [S] | Base de grafos | No: complejidad muy superior al beneficio a escala personal. |
| Cognee | Grafo + vectores, local (SQLite, LanceDB, Kuzu) | "Open core" [S] | Python | No. |
| **Diseño propio sobre SQLite** | Tablas + FTS5 + (después) vectores | — | Un archivo | **Elegido.** |

Ideas que sí se toman prestadas:

- De Mem0: separar **extracción** (convertir conversación en hechos atómicos) de **recuperación**.
- De Zep/Graphiti: **validez temporal**. Un hecho no se borra al cambiar; se marca como reemplazado con fechas.
- De Letta: un **bloque de perfil** pequeño siempre presente en el contexto y editable.

Lo que no se toma: grafos de conocimiento, extracción automática sin revisión, servidores dedicados.

---

## 5. Bases de datos

| Opción | Licencia | Dependencia | Ventajas | Desventajas | Veredicto |
|---|---|---|---|---|---|
| **SQLite (del sistema) + GRDB.swift** | Dominio público + MIT [NV] | 1 paquete Swift | Migraciones, concurrencia (WAL), observación de cambios, FTS5, un solo archivo inspeccionable con `sqlite3` | Primera dependencia externa del proyecto | **Elegido** |
| SQLite con la API C directa | Dominio público | Ninguna | Cero dependencias | Hay que escribir migraciones, enlaces y concurrencia a mano: errores sutiles | Alternativa si se quiere preservar "cero dependencias" |
| SwiftData | Sistema | Macros | Integración SwiftUI | Sin FTS5, migraciones opacas, esquema difícil de depurar, compilación de macros sin Xcode **[NV]** | Descartado |
| Core Data | Sistema | — | Maduro | Verboso, sin FTS5 directo | Descartado |
| Archivos JSON (actual) | — | — | Editables a mano, simples | Sin consultas, sin historial, estado disperso (otro repo + `UserDefaults`) | Conservar solo para configuración |
| Postgres / servidor | — | Proceso | — | Complejidad injustificada para un usuario | Descartado |

GRDB: versión y estado actual **[NV]** en esta investigación; es la biblioteca SQLite de referencia en Swift desde hace años. Verificar versión al añadirla. Repositorio: <https://github.com/groue/GRDB.swift>

---

## 6. Búsqueda semántica

### 6.1 Índice

| Opción | Estado | Veredicto |
|---|---|---|
| **FTS5** (texto completo, incluido en SQLite del sistema) | Estable | **Primera etapa.** Resuelve "¿qué te dije sobre X?" cuando se usan las mismas palabras. |
| **Vectores como BLOB + similitud en Swift (Accelerate)** | Trivial de implementar | **Segunda etapa.** A escala personal (decenas de miles de vectores) la búsqueda exhaustiva tarda milisegundos. Sin dependencia. |
| sqlite-vec | MIT/Apache, aún 0.1.x [S] | Aplazado. Antes de 1.0; innecesario a esta escala. |
| `vec1` en SQLite oficial | Entró al árbol de fuentes de SQLite el 30-sep-2026, sin versión ni API publicadas [S] | Vigilar. Si se publica, sería la opción natural a futuro. |
| Qdrant, Chroma, LanceDB, Milvus | Servidores o motores aparte | Descartados. |

Búsqueda híbrida: combinar FTS5 y vectores con *Reciprocal Rank Fusion* es el patrón documentado para SQLite. [V: ejemplo de A. García / S. Willison]

### 6.2 Modelos de embeddings

| Modelo | Licencia | Tamaño | Multilingüe | Vía | Veredicto |
|---|---|---|---|---|---|
| **Qwen3-Embedding-0.6B** | Apache 2.0 [S] | ~1,5 GB en memoria [S] | 100+ idiomas, español incluido [S] | Ollama | Candidato principal |
| EmbeddingGemma (300M) / EmbeddingGemma 2 | Licencia Gemma en la v1 según un listado [S]; v2 **[NV]** | ~0,3 GB | Sí | Ollama | Candidato ligero; verificar licencia |
| nomic-embed-text | Apache 2.0 [NV] | ~0,3 GB [S] | Limitado | Ollama | Respaldo |
| `NLContextualEmbedding` (Apple) | Sistema | 0 adicional | Sí (por familias de escritura) **[NV]** | Framework NaturalLanguage | Evaluar: costo cero de RAM; calidad en español sin medir |

**Veredicto:** los embeddings **no entran en la primera versión de la memoria**. Se añaden cuando una evaluación con preguntas reales muestre que FTS5 falla por paráfrasis. El proveedor queda detrás de un protocolo.

---

## 7. Reconocimiento de voz (STT)

| Motor | Licencia | Costo | Local | Español | Requisitos | Madurez | Veredicto |
|---|---|---|---|---|---|---|---|
| **`SFSpeechRecognizer`** (actual) | Sistema | Sistema | Sí (se exige modo local en el código) | Sí | macOS 14 | Alta, API antigua | **Conservar por ahora** |
| **SpeechAnalyzer / SpeechTranscriber** | Sistema | Sistema | Sí, sin llamadas de red [S] | Sí: Chile, México, España, EE. UU. [S]. **Colombia no aparece**: verificado en el equipo (16-nov-2026) sin `es-CO`; `es-CL`, `es-ES`, `es-MX` y `es-US` ya están instalados | **macOS 26+** [V] | Media (nueva) | **Migrar si el Mac está en macOS 26+** y la prueba lo confirma |
| **Parakeet TDT v3 vía FluidAudio** | SDK Apache 2.0; pesos CC-BY-4.0 [S] | OSS-local | Sí (CoreML / Neural Engine) | Sí (25 idiomas europeos) [S] | macOS 14+, Swift 6 [S] | Media-alta | **Candidato principal alternativo** |
| WhisperKit (Whisper) | MIT [S] | OSS-local | Sí | Sí (99 idiomas) | macOS 14+ | Alta | Respaldo; más lento que Parakeet en las mediciones publicadas [S] |
| whisper.cpp | MIT [NV] | OSS-local | Sí | Sí | — | Alta | Sin ventaja sobre los anteriores en Swift |
| Qwen3-ASR | [NV] | OSS-local | Sí | [NV] | — | Media | No evaluado |

Datos de calidad disponibles (todos [S], ninguno con la voz de Diego):

- Parakeet v3 reporta ~3,5 % de error de palabras en español (FLEURS), similar a Whisper large-v3 (~3,1 %).
- Una comparación de cuatro motores en Mac reporta a WhisperKit como el mejor en español limpio (4,5 %) y a SpeechAnalyzer ganando en la mayoría de los otros idiomas probados.
- El modelo de streaming con detección de fin de frase de FluidAudio (Parakeet EOU) es **solo inglés**. Para español en vivo hay que usar transcripción por ventana deslizante.

Problemas concretos del estado actual, independientes del motor:

- `contextualStrings` solo contiene `["Jarvis"]`. No se le dan los nombres propios del usuario ("Fingest", "Moodle", "Q10", "Claude"). Es una mejora de una línea con impacto directo en el error con nombres de proyecto.
- La palabra de activación se detecta **leyendo la transcripción**, así que el dictado corre de continuo mientras el modo voz está activo.

**Veredicto:** el motor se elige con un **corpus propio** (50 frases reales de Diego grabadas una vez): error de palabras y latencia por motor. Hasta entonces no se cambia. El motor queda detrás de un protocolo `SpeechToText`.

Documentación: <https://developer.apple.com/documentation/speech> · <https://github.com/FluidInference/FluidAudio> · <https://github.com/argmaxinc/WhisperKit>

---

## 8. Síntesis de voz (TTS)

### 8.1 Estado actual y sus problemas

Cadena actual: **edge-tts (Álvaro, en línea) → XTTS v2 (clon local) → Piper → voz del sistema.**

| Componente | Problema verificado |
|---|---|
| **edge-tts** | Usa el endpoint interno de "Leer en voz alta" de Edge; Microsoft no lo publica para terceros ni hay términos que lo autoricen. [V] En octubre de 2026 Microsoft endureció la validación del token y **versiones antiguas del paquete empezaron a recibir 403 en todas las síntesis**. [V] En el Mac de Diego funcionaba el 16-nov-2026 (341 síntesis registradas). Todo el texto hablado, incluidas tareas y agenda, **viaja a Microsoft**. |
| **XTTS v2** | Pesos bajo licencia CPML: **solo uso no comercial**. Coqui cerró en enero de 2024 y ya nadie puede vender una licencia comercial. [V] Ocupa ~3,4 GB y llegó a ~9 GB de memoria gráfica antes del parche del servidor. Arranque ~20 s. |
| Clon de "Álvaro" | Es el clon de una voz sintética propietaria de Microsoft. Riesgo legal si el producto se distribuye. **[NV — requiere criterio legal]** |
| Referencias "Ultron" / "timbre de la película" | Voces e identidad de personajes con propietario. Mismo riesgo. **[NV]** |

Latencia real medida (por fragmento): Álvaro mediana 1,64 s (p90 2,59 s); XTTS mediana 2,49 s (p90 4,14 s).

### 8.2 Candidatos locales

| Motor | Licencia | Costo | Español | Clona voz | Streaming | Cómo correría | Tamaño | Veredicto |
|---|---|---|---|---|---|---|---|---|
| **Phonon 40M-es** (Gradium) | **CC BY-NC 4.0** (el modelo en español); solo el 31M inglés es Apache 2.0 [V] | OSS-local (NC) | Sí (modelo dedicado) [V] | No | Sí; `/v1/audio/speech` compatible con OpenAI [V] | **Ollama 0.40.11+**, ya instalado | ~0,1–0,2 GB en memoria [S] | **Elegible sin penalización de licencia (ADR-018).** Tag verificado: `phonon:40m-es`, 123 MB, 0,2 GB cargado, `voice` obligatoria (ver `gates/preflight.md`); la calidad se juzga por escucha. **Candidato nº 1 para uso personal**: cero infraestructura nueva. Bloquea monetizar. |
| **Qwen3-TTS** 0.6B / 1.7B | Apache 2.0 [V] | OSS-local | Sí (10 idiomas) [V] | Sí (~3 s de muestra) y **diseño de voz por descripción** [S] | Sí [S] | mlx-audio (Python, MIT) como servicio local | 2,5 / 4,5 GB en disco [S] | **Candidato nº 1 con licencia limpia.** Permite una voz propia sin clonar a nadie. Costo: RAM y un proceso Python. |
| **Kokoro-82M** | Pesos Apache 2.0 [V]; el fonemizador eSpeak-NG es **GPL-3.0** [V] | OSS-local | Sí: 3 voces (`ef_dora`, `em_alex`, `em_santa`) [V] | No | Por frases | **FluidAudioTTS en Swift (CoreML), sin Python** [V] | ~80 MB | Respaldo 100 % Swift. Calidad en español modesta [S]. La GPL importa si se distribuye. |
| Chatterbox Multilingual v3 | MIT [S] | OSS-local | Sí (23 idiomas) [S] | Sí | Sí [S] | mlx-audio | ~0,5B | Alternativa a Qwen3-TTS |
| Piper | MIT el original [NV]; el desarrollo continuó en un fork GPL **[NV]** | OSS-local | Sí | No | No | Ya instalado | ~60 MB/voz | Mantener como último respaldo |
| **Voces del sistema** (`AVSpeechSynthesizer`) | Sistema | Sistema | Sí (calidad "mejorada/premium" descargable) | No | Sí | Ya implementado | 0 | Respaldo inmediato y sin RAM |
| XTTS v2 | CPML (NC) [V] | OSS-local (NC) | Sí | Sí | Sí | Ya instalado | 3,4 GB+ | **Retirar** del camino por defecto |
| F5-TTS | CC-BY-NC [S] | OSS-local (NC) | — | Sí | — | — | — | Descartado |

Alternativas de pago, **solo como referencia futura**: ElevenLabs, Azure Speech (la vía oficial para la voz "Álvaro"), OpenAI TTS.

**Veredicto:** la voz por defecto pasa a ser **local**. El motor se elige con una **prueba de escucha a ciegas** en el Mac de Diego (mismas 10 frases, cuatro candidatos, se mide además tiempo hasta el primer audio y RAM). La voz en línea actual queda como opción explícita hasta que una local la supere a su oído. Ver ADR-009 y la decisión pendiente P-2.

Documentación: <https://ollama.com/blog/speech-models> · <https://ollama.com/library/phonon> · <https://github.com/Blaizzy/mlx-audio> · <https://huggingface.co/hexgrad/Kokoro-82M> · <https://github.com/rany2/edge-tts>

### 8.3 Voz a voz en un solo modelo (full-duplex nativo)

Existen modelos que escuchan y hablan a la vez sin pasar por texto. **Descartados** para Jarvis: consumo de memoria alto, español limitado y, sobre todo, no permiten interponer el control de herramientas y permisos entre "entender" y "actuar". La conversación interrumpible se logra con el pipeline en cascada (§9–§10) y cancelación de eco.

---

## 9. Activación por voz (wake word)

| Opción | Licencia | Costo | Español / "Jarvis" | Veredicto |
|---|---|---|---|---|
| **Detección en la transcripción** (actual) | — | Sistema | Sí, con variantes ("Yarvis", "Harvis"…) | **Conservar** dentro de una sesión de voz activa |
| **Atajo global de teclado (pulsar para hablar)** | — | Sistema | — | **Añadir.** Más fiable que cualquier palabra clave mientras se trabaja. |
| Porcupine (Picovoice) | Propietario | **El nivel gratuito terminó el 30-jun-2026** [S] | Tenía "jarvis" integrado | **Descartado** |
| openWakeWord | Código Apache 2.0; **modelos preentrenados CC BY-NC-SA 4.0** [V] | OSS-local (NC) | Modelo `hey_jarvis` en inglés [V] | Opcional, solo personal |
| sherpa-onnx (KWS) | Apache 2.0 [NV] | OSS-local | Vocabulario abierto, sin entrenar [S] | Candidato si se quiere escucha permanente |
| microWakeWord | Apache 2.0 [S] | OSS-local | Para microcontroladores | No aplica |

**Veredicto:** la escucha permanente con modelo dedicado queda **fuera de las fases imprescindibles**. Añade una dependencia nativa (ONNX Runtime), consumo continuo y activaciones falsas, para resolver algo que un atajo de teclado resuelve mejor en un portátil. Se reevalúa en la Fase 3 como opcional.

---

## 10. VAD, fin de turno y cancelación de eco

| Pieza | Opción | Licencia | Estado | Veredicto |
|---|---|---|---|---|
| Detección de voz | Umbral de energía (actual, `AudioShared`) | — | Funciona en silencio; frágil con ruido | Sustituir |
| | **Silero VAD** | MIT [NV] | Estándar de facto; incluido en FluidAudio (CoreML) [V] | **Elegido** |
| Fin de turno | Silencio fijo de 1,5 s (actual, `Wake.endOfSpeechSilence`) | — | Añade 1,5 s a cada respuesta y corta frases con pausas | Mejorar |
| | **Smart Turn v3.2** (Pipecat) | BSD-2 [V] | 8 M de parámetros; ~12 ms en CPU; español soportado; se usa junto a Silero [V] | **Elegido como mejora importante** (no imprescindible) |
| Cancelación de eco | Silenciar el micrófono mientras Jarvis habla (actual) | — | Impide interrumpirlo | Sustituir |
| | **Voice Processing I/O** (`inputNode.setVoiceProcessingEnabled(true)`) | Sistema | API pública de Apple para AEC + supresión de ruido + ganancia [V] | **Elegido** |

Advertencias documentadas sobre Voice Processing en macOS:

- Debe activarse con el motor de audio detenido. [V: WWDC19]
- La cancelación necesita un breve periodo de convergencia; al principio puede dejar pasar eco. [V: respuesta de ingeniería de Apple en foros]
- Altera la ganancia y puede atenuar otro audio del sistema ("ducking"). En macOS 14+ hay una API para configurar ese comportamiento. [V/S] Relevante porque Jarvis convive con Spotify.
- Dos apps con Voice Processing a la vez pueden interferirse. [V: foros de Apple] Relevante con Meet/Zoom abiertos.
- Para que el sistema tenga la señal de referencia, **la voz de Jarvis debe reproducirse por el mismo motor de audio** (hoy se usa `AVAudioPlayer` aparte).

---

## 11. Automatización de macOS

Clasificación por mecanismo. "Permiso" se refiere a TCC (Privacidad y seguridad).

| Capacidad | Mecanismo recomendado | Permiso | Automatización de interfaz |
|---|---|---|---|
| Abrir / activar / cerrar apps | `NSWorkspace`, `NSRunningApplication` | Ninguno | No |
| Abrir archivos y URL | `NSWorkspace.open` (hoy se usa `/usr/bin/open`) | Ninguno | No |
| Calendario | EventKit (`EKEvent`) — ya en uso para lectura | Calendario | No |
| **Recordatorios** | **EventKit (`EKReminder`)** — hoy se hace por AppleScript + Python | Recordatorios | No |
| Buscar archivos | Spotlight: `NSMetadataQuery` | Ninguno para el índice; carpetas protegidas piden acceso | No |
| Leer documentos | PDFKit, texto plano, `NSAttributedString` para formatos de Office | Acceso a carpeta | No |
| Información del sistema, procesos | `ProcessInfo`, `NSRunningApplication`, IOKit (batería) | Ninguno | No |
| Notificaciones propias | UserNotifications (con acciones) | Notificaciones | No |
| Atajos de teclado globales | `RegisterEventHotKey` (Carbon) | Ninguno **[NV]** | No |
| Arranque al iniciar sesión | LaunchAgent (actual) o `SMAppService` | Ninguno | No |
| Atajos de Apple | `/usr/bin/shortcuts run <nombre>` | Según el atajo | No |
| Control de apps con diccionario (Spotify, Finder, Música…) | AppleScript / Apple Events (ya en uso con Spotify) | **Automatización**, por app | No |
| Terminales | Warp: "Tab Configs" + esquema `warp://` (ya en uso) | Ninguno | No |
| Ejecutar comandos | `Process` con lista de argumentos (ya en uso) | Ninguno | No |
| Ventanas (mover, redimensionar) | **Accesibilidad** (`AXUIElement`) | **Accesibilidad** | Sí, semántica |
| Pulsar botones o escribir en apps sin API | **Accesibilidad** | **Accesibilidad** | Sí |
| Ver la pantalla | ScreenCaptureKit | **Grabación de pantalla** | Sí, por visión |
| Leer notificaciones de otras apps | Sin API pública | — | Solo por accesibilidad, frágil |

Novedades de macOS 27 relevantes [S]: Atajos puede crear automatizaciones desde lenguaje natural, añade tres disparadores nuevos, acciones para **mover y redimensionar ventanas** y almacenamiento de datos. Si el Mac está en macOS 27, ejecutar atajos es una vía barata para capacidades que de otro modo exigirían Accesibilidad.

Sobre automatización de interfaz:

- Ya existen servidores MCP de código abierto que controlan apps por el árbol de accesibilidad (por ejemplo `mac-cua`, Apache 2.0; `macbeth`, MIT). [S] Si algún día hace falta, **consumir uno por MCP** cuesta menos que escribir y mantener una capa propia.
- **Veredicto:** orden de preferencia estricto: API nativa → Atajos → AppleScript → Accesibilidad. La automatización por visión (capturas + modelo) queda descartada: exige un modelo multimodal competente, es lenta y es la más peligrosa.

---

## 12. Integración con aplicaciones

| Aplicación | Vía disponible | Costo | Estado | Veredicto |
|---|---|---|---|---|
| Calendario, Recordatorios | EventKit | Sistema | Calendario ya integrado | Completar con Recordatorios nativo |
| Spotify | AppleScript (ya en uso); la Web API exige cuenta de desarrollador y Premium para controlar reproducción **[NV]** | Sistema | Solo "reproducir playlist" | Ampliar por AppleScript (pausa, siguiente, volumen) |
| GitHub | CLI `gh` o API REST con token personal | Gratis-límites (generosos) | Solo se abre la web | Herramientas de lectura (PR, issues, CI) en Fase 4 |
| Warp | Tab Configs + `warp://` | — | Integrado y verificado | Conservar |
| Claude Code | CLI `claude -p` | **Suscripción** (ver §12.1) | Integrado | Endurecer (ver Modelo de Seguridad) |
| Moodle | API de servicios web/token móvil **si la institución lo habilita** **[NV]** | — | Solo se abre la web | **Spike de descubrimiento** antes de prometer nada |
| Q10 | Sin API pública conocida **[NV]** | — | Solo se abre la web | Igual: spike. No se hace scraping con credenciales guardadas sin decisión explícita |
| Navegador | `open -a` (actual) | — | Integrado | Conservar |
| Noticias | RSS/Atom de lista cerrada (actual) | — | Integrado | Conservar |

### 12.1 Claude Code y la restricción económica

- Claude Code **no está en el plan gratuito**: viene con los planes de pago (Pro 20 USD/mes; Max 100; Ultra 200) o se factura por tokens con clave de API. [S, varias fuentes coincidentes a noviembre de 2026]
- Por tanto, la integración "Jarvis es el jefe de Claude Code" **depende de una suscripción**. Es compatible con la regla económica solo bajo la categoría "herramientas que ya tengo". **Jarvis debe funcionar sin ella**; si no hay Claude Code, esa herramienta simplemente no está disponible.
- El "tope de 3 USD" (`--max-budget-usd`) limita un costo **estimado en el cliente**; la documentación advierte que puede diferir de la factura. [V] Con suscripción no es dinero cobrado, es consumo de la cuota del plan.
- `--bare` (arranque limpio, sin hooks ni CLAUDE.md) **no usa el inicio de sesión de la suscripción**; exige clave de API. [V] Por eso no se puede usar hoy, tal como anota ESTADO.md.

Alternativas gratuitas de agente de programación:

- **Gemini CLI:** situación confusa. La documentación de cuotas lista 1.000 peticiones/día con cuenta de Google y 250/día (solo Flash) con clave gratuita; pero varias fuentes indican que el acceso con cuenta personal fue reemplazado por otro producto a mediados de 2026. [S, contradictorio] **No depender de él sin probarlo.**
- Agentes locales (modelo de código en Ollama): en 16 GB la calidad es insuficiente para trabajo real sobre Fingest. No recomendado.

---

## 13. Sistemas de planificación

No se adopta ningún planificador externo. Para un modelo local pequeño, el patrón fiable es:

1. **Herramientas de alto nivel** que ya encapsulan el plan ("abrir proyecto", "organizar día") en código probado.
2. **Bucle de herramientas corto** (máximo 4–6 pasos por turno) con el modelo eligiendo la siguiente herramienta.
3. **Planificación explícita solo para tareas largas:** el modelo escribe un plan como lista de pasos, el usuario lo aprueba, y el código lo ejecuta paso a paso verificando cada resultado.

"Organízame el día" no es un problema de LLM: es un problema de **asignación con restricciones** (huecos libres, duraciones, prioridades, fechas límite). Se resuelve con un algoritmo determinista en `JarvisCore` (ya existen `FreeSlots` y `DayBrief`), y el modelo solo aporta estimaciones de duración y la redacción. Así se cumple la regla existente de que el modelo no calcula.

---

## 14. Ejecución de tareas en segundo plano

| Mecanismo | Uso | Veredicto |
|---|---|---|
| **Tareas dentro de la app** (Swift Concurrency) + tabla `jobs` persistida | Trabajos largos (Claude Code, consolidación de memoria) con estado recuperable | **Elegido** |
| LaunchAgent (actual) | Abrir la app al iniciar sesión | Conservar |
| `SMAppService` | Forma moderna de registrar el elemento de inicio | Opcional, cuando se empaquete de forma estándar |
| `NSBackgroundActivityScheduler` | Trabajo periódico diferible con criterio energético | Para consolidación nocturna |
| Demonio aparte / XPC | Proceso residente separado | **Descartado**: la app ya es residente |
| `cron` | — | Descartado |

Hoy los trabajos viven en memoria (`ClaudeRunner.jobs`) y las sesiones en `UserDefaults`. Si la app se cierra, se pierde el seguimiento. La tabla `jobs` lo corrige.

---

## 15. Seguridad y sandboxing

| Mecanismo | Qué aísla | Estado | Veredicto |
|---|---|---|---|
| **Motor de políticas propio (en código)** | Qué herramienta puede ejecutarse y con qué aprobación | A construir | **Núcleo del modelo de seguridad** |
| **Sandbox de Claude Code** | Escrituras y red de los comandos de shell de Claude, a nivel de sistema operativo (Seatbelt en macOS) | Disponible; apagado por defecto; se activa con `sandbox.enabled` o por `--settings` [V] | **Activar** en la integración |
| **Hooks `PreToolUse` de Claude Code** | Decisión determinista antes de cada herramienta; una denegación se mantiene incluso sin permisos interactivos [S] | Disponible | **Usar** como compuerta y bitácora |
| Reglas de permisos de Claude Code (`--allowedTools` / `--disallowedTools`) | Coincidencia de **texto** del comando | En uso | **Insuficiente por sí solo**: la propia documentación dice que una regla de Bash no es una frontera de seguridad (`/bin/rm`, `bash -c 'rm …'`, `git -C . push` no coinciden con `rm *` / `git push *`). [V] |
| `sandbox-exec` (Seatbelt) directo | Proceso arbitrario con perfil de archivos y red | Marcado obsoleto por Apple desde hace años, funcional en macOS actual; lo usan Claude Code, Codex, Bazel, Chromium [S] | Para la futura herramienta de shell de Jarvis |
| `sandbox-runtime` de Anthropic | Envoltorio de lo anterior con proxy de red | OSS (npm) [S] | Alternativa a escribir perfiles a mano |
| App Sandbox | La app entera | — | **No viable**: Jarvis necesita Apple Events, procesos hijos y archivos arbitrarios |
| Contenedores (`container` de Apple, Docker) | Linux en VM | — | No sirve para aislar procesos de macOS; descartado para este fin |
| Llavero (Keychain) | Secretos | Sistema | **Usar** en vez de leer `.env` |
| LocalAuthentication (Touch ID) | Confirmación de identidad | Sistema | **Usar** para el nivel crítico |

Detalles del sandbox de Claude Code que afectan a Jarvis [V]:

- Por defecto las **escrituras** quedan limitadas al directorio de trabajo y a los añadidos con `--add-dir`; las **lecturas** siguen abiertas a casi todo el disco (incluido `~/.ssh`) salvo que se restrinjan.
- La **red** sale por un proxy con lista de dominios permitidos.
- **Docker es incompatible** con el sandbox; hay que excluir sus comandos, lo que los deja fuera de la protección.
- Los servidores locales exigen `network.allowLocalBinding`.
- `osascript` y `open` fallan salvo que se permita Apple Events.
- Existe una vía de escape (`dangerouslyDisableSandbox`) que se anula con `allowUnsandboxedCommands: false`.
- Las herramientas integradas (Read, Edit, Write) **no** pasan por el sandbox: siguen gobernadas por las reglas de permisos.

Aviso sobre modo no interactivo [V]: sin `--bare`, una ejecución `claude -p` carga los hooks de `.claude/settings.json` del proyecto y conecta los servidores de su `.mcp.json` **sin diálogo de confianza**. En repositorios propios es aceptable; en repositorios ajenos, no.

Documentación: <https://code.claude.com/docs/en/permissions> · <https://code.claude.com/docs/en/sandboxing> · <https://code.claude.com/docs/en/headless> · <https://github.com/anthropic-experimental/sandbox-runtime>

---

## 16. Presupuesto de memoria (16 GB)

Estimación para decidir, no medición. Las cifras de modelos vienen de las fuentes citadas arriba.

| Consumidor | Hoy | Objetivo A (ligero) | Objetivo B (calidad) |
|---|---|---|---|
| macOS + apps de trabajo (navegador, Warp, editor, servidores de desarrollo) | 6–8 GB | 6–8 GB | 6–8 GB |
| Docker Desktop + contenedor OpenJarvis | 1–2 GB **[NV]** | 0 | 0 |
| LLM | 3,3–4,0 GB (4B) | 3,3–4,0 GB (4B) | 6,6–7,6 GB (9B) |
| TTS local | 0 (en línea) o 3,4 GB+ (XTTS) | < 0,3 GB (Phonon o Kokoro) | 2,5–3 GB (Qwen3-TTS 0.6B) **[NV]** |
| STT | 0 (sistema) | 0 | ~0,5 GB (Parakeet) |
| Embeddings | 0 | 0 | 0,3–1,5 GB |
| App Jarvis | ~0,2 GB **[NV]** | ~0,3 GB | ~0,3 GB |
| **Total Jarvis** | 4,5–9,6 GB | **~4 GB** | **10–13 GB** |

Lectura: el **Objetivo B no cabe** junto al trabajo real en 16 GB. La configuración sostenible es la A, con el modelo 9B como opción que se carga bajo demanda cuando hay memoria libre. Retirar Docker es la liberación de memoria más barata disponible.

---

## 17. Interfaces nativas de macOS

| Tecnología | Uso | Veredicto |
|---|---|---|
| **SwiftUI** (actual) | Toda la interfaz | **Conservar** |
| `MenuBarExtra` (macOS 13+) | Acceso rápido desde la barra de menú | Añadir |
| `NSPanel` flotante | Ventana de entrada rápida tipo Spotlight | Añadir (vía AppKit puntual) |
| `Canvas` / `TimelineView` | Orbe animado (actual) | Conservar |
| Swift Charts | Hábitos, tiempos, latencias | Cuando haya datos que graficar |
| UserNotifications con acciones | Aprobaciones y avisos | Añadir |
| Liquid Glass (macOS 26+) | Material visual nuevo | No perseguir: exige fijar el SDK de macOS 26 y rompe la coherencia en macOS 14–15 |
| Electron / Tauri / web | — | **Descartado** (ver ADR-001) |

---

## 18. Resumen de lo descartado y por qué

| Tecnología | Motivo |
|---|---|
| Servidor OpenJarvis + Docker en ejecución | Ya no aporta al flujo real; cuesta RAM y un punto de fallo |
| Frameworks de agentes en Python/TS | Segundo runtime para lo que son ~300 líneas de Swift |
| Arquitectura multiagente | Multiplica latencia y errores con modelos pequeños |
| mlx-swift en proceso | Exige Xcode |
| gpt-oss 20B y modelos ≥ 27B | No caben |
| Bases vectoriales y de grafos dedicadas | Escala personal no las justifica |
| SwiftData / Core Data | Sin FTS5, migraciones opacas |
| Porcupine | Ya no es gratuito |
| XTTS v2 como voz por defecto | Licencia NC sin salida, RAM |
| edge-tts como voz por defecto | No oficial, frágil, envía datos personales |
| Modelos voz-a-voz | RAM, español, sin punto de control |
| Automatización por visión | Lenta, cara y la más peligrosa |
| App Sandbox | Incompatible con lo que Jarvis debe hacer |
| Nube gratuita como dependencia | Las cuotas desaparecen (caso Cerebras, 2026) |

---

## 19. Fuentes principales consultadas

Modelos y motor
- Página del modelo Qwen 3.5 en Ollama: <https://ollama.com/library/qwen3.5>
- Incidencia de herramientas con Qwen 3.5: <https://github.com/ollama/ollama/issues/14745>
- Gemma (licencia y versiones): <https://en.wikipedia.org/wiki/Gemma_(language_model)>
- Ollama, voz: <https://ollama.com/blog/speech-models> · <https://ollama.com/library/phonon>
- Phonon (Gradium): <https://gradium.ai/blog/release-phonon-open-weight>

Apple
- Foundation Models, novedades WWDC26: <https://developer.apple.com/videos/play/wwdc2026/241/>
- CLI `fm`: <https://developer.apple.com/videos/play/wwdc2026/334/>
- Voice Processing en AVAudioEngine (WWDC19): <https://developer.apple.com/videos/play/wwdc2019/510>
- Novedades de macOS: <https://developer.apple.com/macos/whats-new>

Voz
- FluidAudio: <https://github.com/FluidInference/FluidAudio> · <https://docs.fluidinference.com/installation>
- Smart Turn: <https://github.com/pipecat-ai/smart-turn>
- mlx-audio: <https://pypi.org/project/mlx-audio/>
- Kokoro (voces): <https://huggingface.co/hexgrad/Kokoro-82M/blob/main/VOICES.md>
- openWakeWord (licencia de modelos): <https://huggingface.co/davidscripka/openwakeword>
- edge-tts, fallos de octubre de 2026: <https://github.com/rany2/edge-tts/issues/490>
- XTTS y CPML: <https://huggingface.co/coqui/XTTS-v2>

Agentes, memoria, datos
- OpenJarvis: <https://github.com/open-jarvis/OpenJarvis> · <https://scalingintelligence.stanford.edu/blogs/openjarvis>
- Guía multiagente de Anthropic: <https://www.claude.com/blog/building-multi-agent-systems-when-and-how-to-use-them>
- Búsqueda híbrida en SQLite: <https://feeds.simonwillison.net/2024/Oct/4/hybrid-full-text-search-and-vector-search-with-sqlite>
- mlx-swift (requisito de Xcode): <https://github.com/ml-explore/mlx-swift>

Seguridad y Claude Code
- Permisos: <https://code.claude.com/docs/en/permissions>
- Sandbox: <https://code.claude.com/docs/en/sandboxing>
- Modo no interactivo: <https://code.claude.com/docs/en/headless>
- Cuotas de Gemini CLI: <https://geminicli.com/docs/resources/quota-and-pricing/>

Datos propios
- `~/Projects/openjarvis-local/latency.log` (14–17 nov 2026): 563 respuestas del modelo, 341 síntesis en línea, 51 síntesis XTTS, 183 lecturas de Recordatorios.
