# JARVIS · Plan Maestro

**Versión 1.1 — 16 de noviembre de 2026** (delta v1.1: datos confirmados; ver [`JARVIS_EXECUTION_PLAN.md`](JARVIS_EXECUTION_PLAN.md) §2)
**Estado:** referencia obligatoria para todo el desarrollo. Cambiarlo exige el procedimiento de [`JARVIS_DECISION_LOG.md`](JARVIS_DECISION_LOG.md) §3.

Documentos complementarios (profundizan; no repiten):

| Documento | Contenido |
|---|---|
| [`JARVIS_ARCHITECTURE.md`](JARVIS_ARCHITECTURE.md) | Arquitectura actual y objetivo, diagramas, modelo de datos, mapa de migración |
| [`JARVIS_TECHNOLOGY_RESEARCH.md`](JARVIS_TECHNOLOGY_RESEARCH.md) | Evidencia: tecnologías, licencias, costos, límites, fuentes |
| [`JARVIS_SECURITY_MODEL.md`](JARVIS_SECURITY_MODEL.md) | Amenazas, niveles, motor de políticas, endurecimiento de Claude Code |
| [`JARVIS_ROADMAP.md`](JARVIS_ROADMAP.md) | Fases con criterios, pruebas, riesgos y tiempos |
| [`JARVIS_DECISION_LOG.md`](JARVIS_DECISION_LOG.md) | Decisiones (ADR), pendientes, control de cambios |
| [`JARVIS_EXECUTION_PLAN.md`](JARVIS_EXECUTION_PLAN.md) | Cómo se ejecuta: paquetes de trabajo, compuertas, contrato de sesión, calendario |

**Alcance de la auditoría que sustenta este plan.** Se leyó el repositorio `~/Projects/jarvis-app` (código, pruebas, guiones, `CLAUDE.md`, `ESTADO.md`, historial de git) y la parte técnica de `~/Projects/openjarvis-local` (guiones, Docker, servidor de voz, registro de latencias). **No** se abrieron `vida.json`, `.env`, `data/` ni `vault/`. **No** se pudo leer la memoria de Claude Code (`~/.claude/projects/-Users-diego/memory/`): es una ubicación protegida. **No** se ejecutó la suite de pruebas: el recuento (192) es de declaraciones `@Test` en el código.

---

## 1. Resumen ejecutivo

**Qué hay.** Una app nativa de macOS (SwiftUI, 11.673 líneas, sin dependencias externas) con una separación limpia entre lógica pura y sistema, 192 pruebas, y capacidades reales: tareas con confirmación, agenda, charla con un modelo local, voz, libreta personal, gestor de proyectos y delegación de trabajo a Claude Code. La ingeniería de base es buena.

**Qué falta para ser "Jarvis".** Tres cosas estructurales, no cosméticas:

1. **No recuerda nada.** La conversación vive en memoria y se pierde al cerrar.
2. **No puede crecer.** Cada capacidad nueva exige ampliar un enrutador de palabras clave y una cadena de condiciones. Así no se llega a "controlar el Mac".
3. **La seguridad de lo más potente que hace** (dejar que otro agente edite código y ejecute comandos) descansa en listas de palabras que su propia documentación declara insuficientes, y en un "sí" dicho en voz alta.

**Qué se propone.** Conservar el lenguaje, la estructura y casi todo el código. Añadir un **núcleo** que hoy no existe: herramientas declaradas, un motor de permisos en código, una base de datos y un modelo que **usa** herramientas en vez de solo conversar. Sobre ese núcleo se construyen memoria, voz interrumpible, planificación, control del Mac y proactividad, en ese orden.

**Cuánto cuesta.** Cero en gastos recurrentes para todo lo imprescindible. La única dependencia de pago es Claude Code, que ya se usa y queda como herramienta opcional.

**Cuánto tarda.** De 7 a 10 meses a 10–12 horas por semana hasta la última fase comprometida. A los 3–4 meses Jarvis ya actúa con herramientas, es seguro y recuerda.

**Decisiones que este plan toma contra la propuesta inicial:**

- No habrá varios agentes; habrá un agente con herramientas.
- La seguridad no es una fase tardía; es lo segundo que se construye.
- La memoria va antes que la voz avanzada.
- La voz por defecto debe ser local; la actual en línea pasa a opción.
- OpenJarvis y Docker salen del camino de ejecución.
- La escucha permanente con palabra clave no es prioritaria; un atajo de teclado sí.

---

## 2. Visión del producto

### 2.1 Enunciado

> **Jarvis es el asistente personal de Diego en su Mac: conoce su contexto, lo recuerda entre días, entiende lo que le pide por voz o texto, y ejecuta acciones reales en su entorno digital bajo permisos que Diego controla y puede auditar. Funciona en su equipo, sin costos recurrentes.**

### 2.2 Qué es Jarvis

- Un **centro de control personal** de un solo usuario, en un solo Mac.
- Un sistema que **actúa** mediante herramientas con efectos reales, no solo conversa.
- Un sistema con **memoria** visible y corregible.
- Un **coordinador**: delega el trabajo pesado (código, investigación) y rinde cuentas del resultado.
- **Local primero**: los datos personales no salen del Mac salvo decisión explícita.
- Un mayordomo: breve, preciso, proactivo con mesura. Trata de "señor".

### 2.3 Qué no es Jarvis

- No es un chatbot generalista ni compite con modelos en la nube en conocimiento.
- No es un sustituto de Recordatorios, Calendario o GitHub: los **usa** como fuente de verdad.
- No es un agente autónomo sin supervisión: lo que tiene impacto requiere aprobación.
- No es un producto multiusuario, multiplataforma ni en la nube (hoy).
- No es una recreación visual o sonora de una película.
- No es un banco de pruebas para cada tecnología nueva.

### 2.4 Prueba de pertenencia

Una funcionalidad pertenece a Jarvis si cumple las cuatro:

1. Sirve a **Diego en su Mac** de forma recurrente (al menos semanal).
2. Se puede expresar como **herramienta con nivel de permiso**.
3. Funciona **sin costo recurrente**.
4. No obliga a mover datos personales fuera del equipo.

Si falla una, va al registro de ideas o se descarta.

---

## 3. Objetivos

| # | Objetivo | Medida (detalle en §31) |
|---|---|---|
| O1 | **Actuar con fiabilidad**: lo que Jarvis dice que hizo, lo hizo | 0 afirmaciones de acción sin respaldo; ≥ 90 % de elección correcta de herramienta |
| O2 | **Recordar**: continuidad entre sesiones | ≥ 85 % en el conjunto de preguntas de memoria |
| O3 | **Conversar por voz mientras se trabaja** | Primer audio ≤ 1,5 s; interrumpible |
| O4 | **Organizar**: plan del día realista con datos reales | Plan usado 4 de cada 7 días |
| O5 | **Controlar el entorno**: Mac, proyectos, agentes de programación | ≥ 90 % en la batería de órdenes |
| O6 | **Ser seguro por construcción** | 0 acciones de nivel ≥ 2 sin aprobación registrada |
| O7 | **Costo recurrente cero** | Factura mensual atribuible a Jarvis = 0 |
| O8 | **Mantenible por una persona** | Añadir una capacidad = añadir una herramienta, sin tocar el núcleo |

---

## 4. Problemas que resuelve

| Problema de Diego | Cómo lo resuelve Jarvis | Fase |
|---|---|---|
| "A veces me pierdo" entre proyectos, clases y pendientes | Plan del día, compromisos con seguimiento, resumen y cierre | 4 |
| Repite el mismo ritual para empezar a trabajar | "Voy a trabajar en Fingest" abre todo (ya existe) | Hecho |
| Tiene que escribir para todo | Voz rápida e interrumpible, atajo global | 3 |
| El asistente olvida lo que se le dijo ayer | Memoria persistente, visible y corregible | 2 |
| Cambiar de contexto para pedirle algo a Claude Code | Delegar desde Jarvis y recibir el resultado (ya existe; se hace seguro) | 1, 6 |
| Olvida cobros, entregas, vencimientos | Libreta y avisos (parcial hoy) | 4, 7 |
| Tareas repetitivas en el Mac | Herramientas del sistema y automatizaciones | 5, 7 |
| Miedo a que un agente rompa algo | Permisos por niveles, instantáneas, bitácora | 1 |

---

## 5. Perfil de usuario

- **Diego**, 20 años, estudiante de Ingeniería de Software y desarrollador. Único usuario.
- **Equipo:** MacBook Air con Apple Silicon M4, **16 GB de RAM, macOS 26.7.1 (25G241)**. Confirmado el 16-nov-2026. Uso personal y privado; sin comercialización prevista (ADR-018).
- **Entorno de trabajo:** Warp, Brave, Claude Code, proyectos web (front y back, servidores de desarrollo, Docker en algunos), Spotify.
- **Contexto vital:** universidad (Moodle, Q10, materias con horario), gimnasio, suscripciones, vehículo.
- **Momentos de uso:** al empezar el día, durante el trabajo (Jarvis abierto de fondo), a veces de noche.
- **Restricción:** sin gastos recurrentes; el proyecto aún no genera ingresos.
- **Preferencia de trato:** español, breve, directo; Jarvis le dice "señor".
- **Patrón a corregir** (declarado por él): cambiar la dirección del proyecto con cada idea nueva.

---

## 6. Principios fundamentales

Ordenados. Ante un conflicto, gana el de arriba.

1. **La seguridad vive en el código, no en el modelo.** Ninguna frase autoriza una acción.
2. **No inventar.** Lo que el código puede calcular, lo calcula el código. Lo que no se ejecutó, no se afirma.
3. **Local y privado por defecto.** Sacar datos del Mac es una capacidad explícita y visible.
4. **Costo recurrente cero.** Lo de pago es opcional y reemplazable.
5. **Determinista primero, modelo después.** Reglas para lo conocido; modelo para lo abierto.
6. **Una sola vía de ejecución.** Voz, chat, interfaz y automatizaciones pasan por el mismo control.
7. **Reversible o aprobado.** Todo efecto tiene deshacer o exige aprobación de mayor nivel.
8. **Visible.** Lo que Jarvis hace en segundo plano se ve y queda registrado.
9. **Independencia de proveedor.** Modelo, voz y delegación se cambian sin tocar el núcleo.
10. **Simplicidad medible.** Un proceso, un archivo de datos. Se añade complejidad cuando una medición la pide.
11. **Evolución sin reescritura.** Cada paso deja el sistema funcionando y probado.
12. **Decidir con datos propios.** Modelos y motores se eligen midiendo en el Mac de Diego, no por rankings.

---

## 7. Funcionalidades finales

Alcance completo del producto. **[I]** imprescindible · **[M]** importante · **[O]** opcional. La fase está en el Roadmap.

### A. Inteligencia central
- [I] Comprensión de órdenes en lenguaje natural con herramientas.
- [I] Camino rápido determinista para lo frecuente (instantáneo, sin modelo).
- [I] Conversación con contexto de sesiones anteriores.
- [I] División de tareas en pasos, con límite por turno.
- [I] Pedir aclaración cuando falta un dato; decir "no puedo" cuando no hay herramienta.
- [I] No afirmar acciones no ejecutadas.
- [M] Selección de modelo por tipo de tarea.
- [M] Planes de varios pasos aprobados antes de ejecutarse.

### B. Voz
- [I] Dictado local; respuesta hablada local; interrupción; atajo global.
- [I] Detección de fin de frase sin esperas largas.
- [M] Voz propia de calidad; modo reunión.
- [O] Palabra de activación permanente.

### C. Memoria
- [I] Historial persistente; perfil; recuerdos explícitos; búsqueda.
- [I] Panel para ver, corregir y borrar; procedencia.
- [I] Consolidación con aprobación; validez temporal.
- [M] Límites, decaimiento, exportación.
- [O] Búsqueda semántica con embeddings.

### D. Control de macOS
- [I] Apps, archivos (buscar, abrir, leer), sistema, servidores de desarrollo, Atajos, música.
- [M] Crear documentos, organizar carpetas, disposiciones de ventanas.
- [O] Control de interfaz por Accesibilidad; shell genérico aislado.

### E. Herramientas y delegación
- [I] Registro de herramientas con niveles; perfiles.
- [I] Delegación a Claude Code segura, con progreso y resultado verificable.
- [M] Investigación delegada; cliente MCP.
- [O] Servidor MCP propio; segundo agente de programación.

### F. Productividad
- [I] Tareas, agenda, plan del día, resumen y cierre, compromisos, recordatorios contextuales.
- [I] Objetivos → proyectos → tareas.
- [M] Hábitos, organización académica, libreta (cobros, vehículo), GitHub de lectura.
- [O] Moodle/Q10 con API; finanzas por importación.

### G. Automatización y autonomía
- [I] Automatizaciones por tiempo, evento y condición, con techo de nivel 1.
- [I] Avisos proactivos con presupuesto; interruptor general.
- [M] Detección de problemas en proyectos; sugerencia de automatizaciones.

### H. Interfaz
- [I] Ventana principal, conversación, orbe con estados, tarjetas de aprobación.
- [I] Paneles: memoria, actividad, trabajos, proyectos, automatizaciones, ajustes.
- [I] Acceso desde la barra de menú y por atajo.
- [M] Notificaciones con acciones.

---

## 8. Funcionalidades descartadas

No se construyen. Reabrir cualquiera exige una ADR.

| Descartada | Por qué suena bien | Por qué no |
|---|---|---|
| **Varios agentes especializados que colaboran** | Parece "más inteligente" | Con modelos locales pequeños multiplica latencia y errores; un agente con perfiles de herramientas logra lo mismo |
| **Escucha permanente con palabra clave** (por ahora) | Es lo más "Jarvis" | Dependencia nativa, consumo continuo y activaciones falsas; el atajo de teclado es más fiable. Opcional en Fase 3 |
| **Modelo de voz a voz (full-duplex nativo)** | Conversación más natural | Memoria, español limitado, y no deja interponer permisos entre entender y actuar |
| **Ver la pantalla de forma continua** | "Jarvis sabe lo que hago" | Privacidad, memoria y un modelo multimodal que no cabe |
| **Controlar apps por capturas y clics** | Sirve para cualquier app | Lento, frágil y la vía más peligrosa |
| **Enviar mensajes o correos de forma autónoma** | Ahorra tiempo | Irreversible y en nombre de Diego; como mucho, borradores |
| **Integración bancaria** | "Gestionar finanzas" | Sin API accesible y con riesgo alto |
| **Ajuste fino de un modelo propio** | Personalización | La personalización se logra con memoria y contexto |
| **Base vectorial o de grafos** | Arquitectura "moderna" de memoria | Escala personal no la necesita |
| **Microservicios, demonio aparte, Docker** | Modularidad | Complejidad operativa para un usuario |
| **Multiplataforma (Windows, Linux, iOS) ahora** | Alcance | Todo el valor depende de API de macOS |
| **Clonar voces de personas o personajes para distribuir** | Fidelidad a la película | Derechos de terceros |
| **Interfaz que imite la de la película** | Estética | La visión pide inspiración, no un clon; penaliza la usabilidad |
| **Que Jarvis se modifique a sí mismo sin supervisión** | Automejora | Riesgo sin control; el desarrollo sigue el flujo normal |
| **Commit, push o despliegue hechos por un agente** | Flujo completo | Irreversibles; como mucho, herramienta de nivel 3 de Jarvis con Touch ID (Fase 6) |
| **Scraping de Moodle/Q10 con credenciales guardadas** | Automatizar la universidad | Antes hay que comprobar si existe una API legítima |
| **Mercado de complementos** | Extensibilidad | MCP ya cubre la extensión cuando haga falta |
| **Domótica** | Jarvis controla la casa | Fuera del problema actual |

---

## 9. Arquitectura actual

Detalle y diagrama en `JARVIS_ARCHITECTURE.md` §1.

```
Jarvis.app  (SwiftUI · SwiftPM · macOS 14+ · Swift 6.2 · sin dependencias)
├─ JarvisCore        lógica pura (solo Foundation; una prueba lo exige)
│   Router · Intent · QuickAnswers · SmallTalk · ChatPrompt · ActionParser
│   LifeBook · Proyectos · ClaudeCode · Wake · MorningRoutine · News · DayBrief
├─ Jarvis (app)
│   Cerebro/   AppModel + 7 extensiones (estado y decisiones)
│   Datos/     JarvisClient · TaskStore · Writer · CalendarStore · ClaudeRunner · ProjectLauncher
│   Voz/       VoiceService (dictado del sistema; 4 motores de síntesis encadenados)
│   Pantallas/ Inicio · Tareas · Agenda · Charla · Orbe
│   Pruebas/   autopruebas de punta a punta (dentro del ejecutable)
└─ Tests/JarvisCoreTests   192 pruebas (Swift Testing)

Dependencias en ejecución, fuera del repositorio:
  Ollama :11434                       modelo qwen3.5:4b-q4_K_M
  ~/Projects/openjarvis-local         datos (vida.json, routine.json, proyectos.json),
                                      guiones de Recordatorios (AppleScript + Python),
                                      servidor de voz XTTS :5005, Docker con OpenJarvis :8000
  edge-tts → Microsoft                voz por defecto (en línea)
  claude -p                           delegación de código
  Warp · Brave · Spotify              destinos de lista cerrada
```

**Cómo decide hoy:** rutina en marcha → respuestas pendientes (proyecto, seguimiento, noticias) → borrar (se rechaza) → resumen → libreta → respuestas directas → respuesta a Claude → `Router` (17 rutas) → modelo solo para charla libre y para traducir órdenes de tareas a JSON.

---

## 10. Diagnóstico del estado actual

### 10.1 Lo declarado frente a lo verificado

| Funcionalidad declarada | Verificación en el código | Estado |
|---|---|---|
| Saludo según la hora | `TextoUtil` (0:00–4:59 "Buenas noches") + prueba | **Implementado y probado** |
| Comprensión de órdenes en lenguaje natural | `Router` con reglas + pruebas; el modelo solo en charla y tareas | **Implementado**, con el límite de que es léxico |
| Rutas pegadas en una línea | `ProjectTalk.hasGluedPaths`, ruta `.gluedPaths` + prueba | **Implementado y probado** |
| Texto con negritas | Limpieza en `ProjectTalk.teach` + prueba | **Implementado y probado** |
| Reconocer proyecto desconocido y ofrecer aprenderlo | Ruta `.askProject` + pruebas | **Implementado y probado** |
| Enviar instrucciones a Claude Code y recibir resultado | `ClaudeCode`, `ClaudeRunner`, `AppModel+Claude` | **Implementado. Sin confirmar en git.** Corrida real anotada una vez |
| Claude Code en segundo plano | `Process` + tarea separada + tope de 25 min | **Implementado** |
| Autorización explícita | "sí, autorizo" → `approved: true` | **Implementado, con diseño débil** (§20) |
| Servidores y Docker con autorización | `Bash` abierto tras autorizar | **Implementado, sin probar en vivo** con procesos que no terminan |
| Bloqueo de `rm`, `sudo`, git, publicación | Listas `--disallowedTools` | **Implementado como lista de texto: evasible** |
| Arranque automático | `install.sh --login-item` crea un LaunchAgent | **Implementado. Sin verificar tras reinicio** |
| "192 pruebas" | 192 declaraciones `@Test` en 10 archivos | **Coincide.** No ejecutadas en esta auditoría |

### 10.2 Fortalezas

1. **Frontera de lógica pura exigida por una prueba.** Es la decisión de arquitectura más valiosa del repositorio.
2. **Cultura de "el código calcula, el modelo traduce".** Evita la clase de errores más común en asistentes con modelos pequeños.
3. **Confirmación con clic, listas cerradas, procesos sin shell, tiempos límite.** Buen instinto de seguridad en lo local.
4. **Autopruebas de punta a punta con modo simulado** y **registro de latencias sin contenido.**
5. **Cero dependencias externas.**
6. **Decisiones documentadas con su porqué** en el código y en `ESTADO.md`.

### 10.3 Debilidades

Lista completa con evidencia en `JARVIS_ARCHITECTURE.md` §1.3. Las que condicionan el plan:

| Debilidad | Impacto |
|---|---|
| Sin persistencia de conversación ni memoria | Brecha principal frente a la visión |
| `Router` léxico + `sendMessage` con orden implícito | No escala; cada capacidad encarece la siguiente |
| Estado conversacional en seis banderas | Errores de precedencia |
| El modelo no usa herramientas y no hay streaming | Techo de inteligencia y de latencia de voz |
| Dependencia de OpenJarvis/Docker que ya no aporta | Punto de fallo y memoria |
| Recordatorios por AppleScript + Markdown + Python | Lento (mediana 5,7 s) y frágil |
| Voz semidúplex y en línea por defecto | No interrumpible; datos personales a un tercero por un canal no oficial |
| Seguridad de la delegación basada en texto y en un "sí" | El riesgo más alto que existe hoy |
| Sin bitácora de acciones | No auditable |
| 12 archivos modificados y 3 nuevos sin confirmar | Riesgo de pérdida |
| `ESTADO.md` con cifras contradictorias; textos de permisos que ya no son ciertos | La documentación deja de ser fiable |

### 10.4 Datos reales de rendimiento

De `latency.log`, 14–17 de noviembre de 2026:

| Etapa | Muestras | Mediana | p90 | Máximo |
|---|---|---|---|---|
| Modelo (respuesta corta) | 563 | 1,65 s | 3,43 s | 8,95 s |
| Respuesta completa | 144 | 2,74 s | 4,23 s | 7,60 s |
| Voz en línea (por fragmento) | 341 | 1,64 s | 2,59 s | 6,90 s |
| Voz local XTTS (por fragmento) | 51 | 2,49 s | 4,14 s | 11,81 s |
| Lectura de Recordatorios | 183 | 5,66 s | 13,93 s | 966,62 s |

El modelo recibe ~580–860 tokens de entrada y produce 19–50 de salida por turno de charla.

### 10.5 Veredicto

**Conservar:** lenguaje, estructura de dos capas, pruebas, reglas deterministas, patrón de confirmación, autopruebas, instrumentación.
**Mejorar:** enrutado (a herramientas), estado conversacional, delegación, voz, Recordatorios.
**Sustituir:** dependencia de OpenJarvis/Docker, voz en línea como predeterminada, autorización por frase.
**Añadir:** motor de políticas, base de datos, bitácora, memoria, proveedor de modelo con herramientas y streaming.

---

## 11. Arquitectura objetivo

Detalle en `JARVIS_ARCHITECTURE.md` §2–§14.

**Idea central:** todo lo que Jarvis hace es una **herramienta** con esquema y nivel de permiso. Las entradas (voz, chat, interfaz, automatizaciones) producen **solicitudes de herramienta**; un **motor de políticas** en código decide; un **despachador único** ejecuta; una **bitácora** registra. El modelo es un componente que propone herramientas, no el que manda.

| Componente | Responsabilidad | Dónde |
|---|---|---|
| Motor de conversación | Una interacción pendiente con caducidad; sustituye las banderas | `JarvisCore` |
| Camino rápido | Las reglas actuales del `Router`, convertidas en atajos a herramientas | `JarvisCore` |
| Bucle del agente | Modelo + herramientas, pasos acotados | `JarvisCore` |
| Constructor de contexto | Presupuesto de tokens; perfil, recuerdos, día, historial | `JarvisCore` |
| Registro de herramientas | Declaración, esquema, nivel, perfiles | `JarvisCore` |
| Motor de políticas | Niveles, validación, fichas de aprobación | `JarvisCore` |
| Lógica de memoria | Extracción, deduplicación, ranking, validez | `JarvisCore` |
| Persistencia | SQLite: mensajes, recuerdos, trabajos, bitácora, automatizaciones | `JarvisStore` |
| Proveedores de modelo | Ollama; HTTP compatible con OpenAI | App |
| Voz | Dictado, síntesis, cancelación de eco, estados | App |
| Ejecutores de sistema | EventKit, NSWorkspace, AppleScript, Atajos | App |
| Delegación | Claude Code con sandbox, hook, instantánea | App |
| Automatización | Disparadores → mismas herramientas | Núcleo + App |
| Bus de eventos | Interfaz, bitácora y automatizaciones se suscriben | Núcleo |
| Interfaz | Paneles, tarjetas de aprobación, barra de menú | App |

**Comunicación:** llamadas asíncronas por protocolos dentro de un proceso; bus de eventos en proceso; HTTP local solo hacia Ollama y, si se elige, un servicio de voz.

**Gestión de errores:** errores tipados por capa; una frase clara al usuario; el motivo al modelo; degradación a reglas deterministas si falla el modelo.

**Swift y SwiftUI se mantienen** (ADR-001).

---

## 12. Diagramas

### 12.1 Arquitectura objetivo (resumen)

```mermaid
flowchart LR
  IN["Voz / Chat / Interfaz / Automatizaciones"] --> CE["Motor de conversacion"]
  CE --> FP["Camino rapido (reglas)"]
  CE --> AG["Bucle del agente"]
  AG <--> LLM["Modelo local (Ollama)"]
  AG --> CTX["Contexto: perfil + recuerdos + dia"]
  CTX --> DB[("SQLite")]
  FP --> POL["Motor de politicas"]
  AG --> POL
  POL -->|"nivel 0-1"| EX["Ejecutores"]
  POL -->|"nivel 2-3"| CARD["Tarjeta de aprobacion"]
  CARD -->|"ficha"| POL
  EX --> SYS["macOS"]
  EX --> DEL["Claude Code (aislado)"]
  POL --> LOG[("Bitacora")]
  EX --> LOG
```

### 12.2 Flujo de permisos

```mermaid
flowchart TD
  S["Solicitud de herramienta"] --> V{"Argumentos validos?"}
  V -- no --> D["Denegar y explicar"]
  V -- si --> N{"Nivel"}
  N -- "0" --> E["Ejecutar"]
  N -- "1" --> E
  N -- "2" --> T["Tarjeta: accion exacta"]
  N -- "3" --> T3["Tarjeta + Touch ID"]
  T --> C{"Clic dentro del plazo?"}
  T3 --> C
  C -- no --> D
  C -- si --> F["Ficha ligada a la accion, un solo uso"]
  F --> E
  E --> B["Bitacora: antes y despues"]
  D --> B
```

### 12.3 Otros diagramas

| Diagrama | Ubicación |
|---|---|
| Componentes actuales | `JARVIS_ARCHITECTURE.md` §1.1 |
| Capas objetivo | `JARVIS_ARCHITECTURE.md` §3.1 |
| Secuencia de un turno | `JARVIS_ARCHITECTURE.md` §4 |
| Estados del motor de conversación | `JARVIS_ARCHITECTURE.md` §5 |
| Escritura de un recuerdo | `JARVIS_ARCHITECTURE.md` §9.3 |
| Pipeline de voz | `JARVIS_ARCHITECTURE.md` §10 |
| Automatización | `JARVIS_ARCHITECTURE.md` §11 |
| Dependencias entre fases | `JARVIS_ROADMAP.md` §2 |

---

## 13. Investigación tecnológica

Completa en `JARVIS_TECHNOLOGY_RESEARCH.md`, con licencia, costo, límites, requisitos, madurez y fuente por tecnología. Hallazgos que cambian decisiones:

1. **Sin Xcode no se puede compilar MLX dentro de la app.** El proyecto compila solo con Command Line Tools; eso favorece a Ollama (fuera de proceso) y a bibliotecas basadas en CoreML.
2. **La familia pequeña de Qwen 3.5 declara herramientas nativas en Ollama**, con licencia Apache 2.0. El modelo actual sirve para un agente con herramientas; hubo errores de herramientas en versiones tempranas, así que hace falta prueba de regresión.
3. **Las comparativas discrepan sobre el mejor modelo para 16 GB** (Qwen 3.5 9B frente a Gemma 4 12B) y ninguna mide español ni este caso. Hay que medir.
4. **La voz en línea actual es frágil.** El endpoint no está publicado para terceros y en octubre de 2026 Microsoft cambió la validación, dejando sin servicio a versiones antiguas del cliente.
5. **XTTS v2 no tiene salida comercial**: licencia no comercial y la empresa que vendía licencias cerró en 2024.
6. **Hay voz local viable y gratuita**: Phonon en Ollama (el modelo en español es no comercial), Qwen3-TTS (Apache 2.0, permite diseñar una voz propia), Kokoro (ligero, integrable en Swift).
7. **El motor de palabra clave más conocido dejó de ser gratuito** a mediados de 2026.
8. **Las reglas de permisos por texto de Claude Code no son una frontera de seguridad** según su propia documentación; el sandbox del sistema operativo y los hooks sí lo son.
9. **Claude Code no está en el plan gratuito.** Es una dependencia de pago que debe ser opcional.
10. **Los niveles gratuitos de la nube cambian**: un proveedor relevante retiró el suyo en 2026.
11. **Apple ofrece dictado local nuevo (macOS 26+) y un modelo del sistema con herramientas, y ambos están disponibles en el equipo (macOS 26.7.1).** SpeechAnalyzer no incluye `es-CO` (sí `es-MX`/`es-US`, instalados); Foundation Models tiene un contexto de ~4K, solo sirve para tareas pequeñas. **No** están disponibles el protocolo `LanguageModel` ni las acciones de ventana de Atajos (macOS 27).
12. **La escala personal no justifica bases vectoriales**: texto completo de SQLite primero.

---

## 14. Comparativas de alternativas

Resumen de las decisiones con alternativas reales. Tablas completas en la Investigación.

| Decisión | Alternativas | Elegida | Criterio decisivo |
|---|---|---|---|
| Lenguaje y plataforma | Swift nativo · Electron/Tauri · núcleo Python | **Swift nativo** | API del sistema; código existente |
| Motor LLM | Ollama · llama.cpp · MLX en proceso · modelo de Apple | **Ollama** | Ya integrado; no exige Xcode |
| Modelo | Qwen 3.5 4B · 9B · Gemma 4 E4B · 12B · gpt-oss 20B | **Por evaluación; 4B por defecto** | Memoria |
| Agentes | Un agente · varios · framework externo | **Un agente, bucle propio** | Latencia y errores |
| Abstracción de modelo | Protocolo propio · protocolo de Apple | **Propio** | Compatibilidad con macOS 14 |
| Persistencia | SQLite+GRDB · SQLite a mano · SwiftData · JSON | **SQLite + GRDB** | Migraciones y FTS5 |
| Memoria | Propia · Mem0 · Letta · Graphiti | **Propia** | Sin infraestructura extra |
| Búsqueda | FTS5 · vectores en SQLite · base vectorial | **FTS5; vectores después** | Suficiente a esta escala |
| Dictado | Sistema (actual) · SpeechAnalyzer (disponible en 26.7.1; sin `es-CO`) · Parakeet · Whisper | **Actual; cambiar con corpus** | Medición propia |
| Síntesis | En línea (actual) · XTTS · Phonon · Qwen3-TTS · Kokoro · sistema | **Local; elegir por escucha** | Privacidad, licencia, memoria |
| Activación | Transcripción · atajo · modelo de palabra clave | **Transcripción + atajo** | Fiabilidad y costo |
| Fin de turno | Silencio fijo · clasificador | **Clasificador + silencio de respaldo** | Latencia |
| Recordatorios | AppleScript · EventKit | **EventKit** | Velocidad y robustez |
| Seguridad de delegación | Listas de texto · sandbox + hook | **Sandbox + hook + instantánea** | Frontera real |
| Aprobación | Frase · tarjeta · tarjeta + Touch ID | **Tarjeta; Touch ID en nivel 3** | Intención verificable |
| Automatización | En proceso · demonio · cron · Atajos | **En proceso** | Un solo estado |
| Control de interfaz | API nativa · Atajos · AppleScript · Accesibilidad · visión | **En ese orden; visión nunca** | Riesgo y fiabilidad |

---

## 15. Stack tecnológico recomendado

| Capa | Tecnología | Clase de costo | Estado |
|---|---|---|---|
| Lenguaje e interfaz | Swift 6.x, SwiftUI, SwiftPM | Sistema | Actual |
| Motor LLM | Ollama (versión mínima fijada) | OSS-local | Actual |
| Modelo rápido | `qwen3.5:4b` (o el que gane la evaluación) | OSS-local, Apache 2.0 | Actual |
| Modelo capaz (opcional, bajo demanda) | `qwen3.5:9b` o `gemma4:12b` | OSS-local, Apache 2.0 | A evaluar |
| Base de datos | SQLite + GRDB.swift | OSS | Nuevo (Fase 1) |
| Búsqueda | FTS5; embeddings por Ollama después | OSS-local | Fase 2 |
| Dictado | `SFSpeechRecognizer` local → SpeechAnalyzer o Parakeet según medición | Sistema / OSS-local | Actual / Fase 3 |
| VAD y fin de turno | Silero VAD; Smart Turn | OSS-local | Fase 3 |
| Cancelación de eco | Voice Processing de AVAudioEngine | Sistema | Fase 3 |
| Síntesis | Local por escucha: Phonon (Ollama) · Qwen3-TTS · Kokoro · voz del sistema | OSS-local / Sistema | Fase 3 |
| Tareas y agenda | EventKit | Sistema | Calendario actual; Recordatorios Fase 1 |
| Control del Mac | NSWorkspace, Spotlight, PDFKit, Atajos, AppleScript | Sistema | Parcial / Fase 5 |
| Delegación de código | Claude Code (CLI) con sandbox y hooks | **Suscripción existente; opcional** | Actual / endurecer |
| Secretos | Llavero | Sistema | Fase 1 |
| Aprobación crítica | LocalAuthentication (Touch ID) | Sistema | Fase 1 |
| Avisos | UserNotifications | Sistema | Fase 1–4 |
| Arranque | LaunchAgent | Sistema | Actual |
| Herramientas externas | MCP (SDK oficial de Swift) | OSS | Fase 6 |
| Nube | Ninguna por defecto; adaptador compatible con OpenAI | Gratis-límites / Consumo | Opcional |

**Dependencias externas previstas en el código:** GRDB (Fase 1). FluidAudio (Fase 3, solo si la medición elige Parakeet, Silero o Kokoro). SDK de MCP (Fase 6). Nada más.

---

## 16. Diseño del sistema de memoria

Modelo de datos y flujos en `JARVIS_ARCHITECTURE.md` §9.

### 16.1 Tipos

| Tipo | Qué guarda | Ejemplo |
|---|---|---|
| De trabajo | El turno actual | La frase y los resultados de herramientas |
| Corto plazo | La conversación en curso y su resumen | "Hace cinco minutos hablábamos de Fingest" |
| Episódica | Lo que pasó y cuándo | "El martes le pedí a Claude revisar el módulo CDT" |
| Semántica | Hechos y preferencias | "El gimnasio es lunes y miércoles" |
| Procedimental | Cómo se hace algo | "Trabajar en Fingest = abrir estos repos y servidores" |
| Núcleo (perfil) | Lo que siempre debe saber | Nombre, trato, proyectos activos, preferencias fuertes |

### 16.2 Reglas de escritura

1. **Explícito = confirmado.** "Recuerda que…" guarda de inmediato y lo confirma en pantalla.
2. **Inferido = propuesto.** La consolidación en reposo extrae candidatos; no entran al contexto como hechos hasta que Diego los aprueba.
3. **Un hecho, una frase.** Atómico, en tercera persona, con procedencia.
4. **Corregir es reemplazar.** El hecho antiguo queda con fecha de fin y enlace al nuevo.
5. **Nunca secretos.** Filtro por patrones al escribir.
6. **Nada de lo leído de fuentes externas** se convierte en recuerdo sin aprobación.

### 16.3 Control del crecimiento y de la calidad

| Riesgo | Control |
|---|---|
| Crecimiento sin límite | Tope por categoría; archivado de lo no usado en N meses salvo lo fijado |
| Duplicados | Comparación al escribir (texto; similitud cuando haya embeddings) y fusión |
| Información obsoleta | Validez temporal; revisión periódica de lo antiguo ("¿sigue siendo cierto?") |
| Información falsa | Aprobación de lo inferido; procedencia visible; tasa de aprobación como métrica |
| Contexto saturado | 5–8 recuerdos por turno; presupuesto fijo de tokens |

### 16.4 Consulta y corrección por el usuario

- **Panel de memoria:** lista por categoría, búsqueda, edición, fijar, borrar, ver de qué conversación salió.
- **Por lenguaje natural:** "¿qué sabes de…?", "olvida que…", "corrige: ahora es…".
- **Exportación** completa y legible.
- Borrar es **borrar**: sale de la tabla y del índice.

### 16.5 Recuperación

Perfil siempre; búsqueda por texto completo sobre la frase y el proyecto activo; reordenado por confirmación, fijado y recencia; herramienta de búsqueda para el modelo. Los embeddings se añaden **solo** si el conjunto de preguntas de memoria baja del 85 % (ADR-007).

---

## 17. Diseño del sistema de voz

Pipeline y presupuesto de latencia en `JARVIS_ARCHITECTURE.md` §10. Evidencia en la Investigación §7–§10.

**Objetivo de experiencia:** hablarle mientras se trabaja; responde en menos de 1,5 s; si se le interrumpe, calla y escucha.

| Elemento | Diseño |
|---|---|
| Activación | Orbe o **atajo global** (pulsar para hablar). Dentro de la sesión, "Jarvis" al inicio o al final y ventana de conversación (ya existe) |
| Captura | Un motor de audio con Voice Processing (cancelación de eco, supresión de ruido) |
| Detección de voz | VAD por modelo |
| Dictado | Local siempre. Motor detrás de un protocolo; vocabulario propio |
| Fin de turno | Pausa corta + clasificador; silencio fijo como respaldo |
| Pensamiento | Modelo en streaming; frases de relleno pregrabadas mientras tanto (ya existe) |
| Síntesis | Por frases, local, por el mismo motor de audio |
| Interrupción | Voz detectada durante la reproducción → cortar audio, cancelar generación, pasar a transcribir |
| Voz | Masculina, natural, en español. Elegida por escucha. Idealmente **propia** (diseñada), no clonada |
| Silencio | No habla en clase o reunión; "cállate" y "apaga el micrófono" (ya existen) |

**Lo que se retira del camino por defecto:** la voz en línea (pasa a opción explícita con indicador) y XTTS (por memoria; con uso personal exclusivo la licencia ya no es el motivo, ADR-018). Phonon 40M-es es elegible sin penalización de licencia.

**Lo que no se construye:** modelo de voz a voz; escucha permanente (opcional).

**Decisiones por medición, no por opinión:**
- Motor de dictado: error de palabras sobre 50 frases de Diego.
- Voz: escucha a ciegas de cuatro candidatos + tiempo hasta el primer audio + memoria.

---

## 18. Diseño del sistema de agentes

Detalle en `JARVIS_ARCHITECTURE.md` §6.

**Decisión:** un agente central con herramientas. Sin orquestación de agentes.

| Concepto | En Jarvis |
|---|---|
| Agente | El bucle modelo ↔ herramientas, uno solo |
| Especialización | **Perfiles**: subconjunto de herramientas + instrucciones (`general`, `productividad`, `proyectos`, `estudio`, `sistema`) |
| Agente de programación | **Claude Code**, invocado como herramienta de delegación |
| Agente de investigación | Herramienta delegada (Fase 6) |
| Agente financiero, académico, de archivos | Perfiles |
| Planificación | Pasos acotados por turno; planes largos aprobados antes de ejecutarse |
| Evaluación de resultados | Cada resultado de herramienta vuelve al modelo; el resumen final se deriva de resultados, no de intenciones |

**Por qué no varios agentes:** la guía pública de Anthropic recomienda empezar por un agente y reporta un consumo de 3 a 10 veces mayor en diseños multiagente; con un modelo local, eso es latencia y errores. Lo que parece necesitar "otro agente" suele resolverse con un perfil o con una herramienta de más alto nivel.

**Integración con Claude Code (ya existente):**
- Se conserva: ejecución sin shell, validaciones, continuidad de la conversación, cancelación, resumen hablado.
- Se corrige en Fase 1: aislamiento, compuerta, instantánea, aprobación por tarjeta, prueba canario (§20).
- Se amplía en Fase 6: progreso en vivo, planear → aprobar → ejecutar, cola, verificación contra el diff.
- **No se abstrae** a "cualquier agente de programación" hasta que exista un segundo.

---

## 19. Diseño del sistema de automatización

Detalle en `JARVIS_ARCHITECTURE.md` §11.

- **Una automatización es un dato:** disparador + condición + acción (una herramienta) + nivel máximo + política si el Mac estaba dormido.
- **Disparadores:** horario; evento (calendario, fin de un trabajo, app abierta, archivo cambiado, arranque); condición sobre el estado.
- **Ejecución:** dentro de la app, por el mismo despachador y motor de políticas. Sin demonio.
- **Techo sin supervisión: nivel 1.** Lo demás se convierte en una solicitud de aprobación.
- **Proactividad en cuatro niveles:** apagado · solo avisar (por defecto) · preparar · actuar.
- **Presupuestos:** interrupciones por día; trabajos delegados por día.
- **Contexto:** no interrumpe en clase o reunión; respeta "no molestar".
- **Visibilidad:** panel con cada automatización, su historial y un interruptor.
- **Lo existente** (aviso de clase y apertura de Moodle/Q10/GitHub, cobros a 2 días, día contado al abrir) se reexpresa como automatizaciones predefinidas.

**Ejemplos objetivo:** tareas atrasadas a media mañana; preparar enlaces y documentos 10 min antes de un evento; avisar si el servidor de un proyecto abierto cayó; sugerir automatizar algo repetido tres veces.

---

## 20. Diseño del sistema de seguridad

Completo en `JARVIS_SECURITY_MODEL.md`.

### 20.1 Niveles

| Nivel | Qué | Aprobación |
|---|---|---|
| 0 Consulta | Leer datos permitidos | Ninguna |
| 1 Segura | Efecto reversible, local, sin costo | Ninguna; se registra. Admite voz |
| 2 Con autorización | Modifica datos, arranca procesos, gasta cuota, saca datos | **Clic en tarjeta** con la acción exacta |
| 3 Crítica | Irreversible, privilegios, efecto externo | **Clic + Touch ID**; nunca desatendida |

### 20.2 Mecanismos

- **Motor de políticas en `JarvisCore`**, puro y probado; denegación por defecto.
- **Nivel fijado por la herramienta**; los argumentos solo pueden subirlo.
- **Ficha de aprobación**: emitida solo por la interfaz, ligada a la acción exacta, caduca, un solo uso.
- **Voz y chat no aprueban nivel 2 o superior.**
- **Validación de argumentos** centralizada (rutas, URL, comandos de lista cerrada).
- **Contenido externo = dato**; no puede emitir fichas; marca de contaminación por turno.
- **Bitácora** de solo inserción, encadenada por hash, con panel.
- **Secretos en el Llavero**; redacción en registros.
- **Interruptor general** y presupuestos.
- **Deshacer** para lo reversible; **instantánea** antes de trabajos delegados.

### 20.3 Brecha principal actual

La delegación a Claude Code: listas de bloqueo por prefijo (evasibles con `/bin/rm`, `bash -c`, `git -C`), edición de archivos preaprobada sobre código sin confirmar en git, y autorización mediante una palabra por voz o chat. Corrección en la Fase 1, adelantada como tarea nº 4: sandbox del sistema operativo, hook de compuerta, instantánea previa, aprobación por tarjeta y prueba canario.

### 20.4 Principio que no se negocia

> Un modelo no puede saltarse los controles porque interprete que una instrucción lo autoriza. Los controles no leen el lenguaje: leen fichas.

---

## 21. Diseño de la interfaz

**Dirección estética (se conserva, de `.impeccable.md`):** sereno, preciso, futurista. Tema oscuro; azul marino casi negro; cian como único acento fuerte; violeta para eventos, ámbar para hoy, rojo para vencido. El orbe es el centro vivo. Contraste ≥ 4,5:1; el color nunca es el único indicador; respeto a "reducir movimiento".

**Principio añadido:** *todo lo que Jarvis hace en segundo plano se ve*.

| Superficie | Contenido | Fase |
|---|---|---|
| Ventana principal | Orbe, conversación, tareas, agenda (existe) | — |
| Orbe | Estados: reposo, escuchando, pensando, hablando, interrumpido, esperando aprobación, desconectado | 1–3 |
| **Tarjeta de aprobación** | Acción exacta, nivel, alcance, Aprobar / Rechazar (generaliza `ProposalCard`) | 1 |
| **Fichas de acción** | Lo ejecutado en el turno, generado por resultados de herramientas | 1 |
| Panel de actividad | Bitácora filtrable | 1 |
| Panel de trabajos | Delegaciones en curso: progreso, tiempo, consumo, detener | 1 (básico) / 6 |
| Panel de memoria | Recuerdos, propuestos por aprobar, perfil, búsqueda | 2 |
| Panel de proyectos | Proyectos, recursos, estado (servidores, rama, CI) | 2 / 4 |
| Panel de planificación | Plan del día editable, compromisos, hábitos | 4 |
| Panel de automatizaciones | Lista, historial, interruptores | 7 |
| Ajustes | Modelo, voz, permisos de macOS, privacidad, proactividad, salud del sistema | 1 → |
| Barra de menú | Estado, entrada rápida, trabajos, "detener todo" | 1–3 |
| Entrada rápida flotante | Atajo global; escribir o hablar sin abrir la ventana | 3 |
| Notificaciones | Avisos y aprobaciones con acciones | 1–4 |

**Reglas de diseño:** una línea por dato; nada crítico oculto en ventanas pequeñas; animación solo con significado; el estado de privacidad (qué sale del Mac) siempre visible.

**No se hace:** paneles recargados, texto gris ilegible, brillos decorativos, imitación de la interfaz de la película.

---

## 22. Integraciones

| Integración | Vía | Estado | Fase |
|---|---|---|---|
| Recordatorios | AppleScript + Python → **EventKit** | Funciona, lento | 1 |
| Calendario | EventKit (lectura; escritura por decidir) | Funciona | 4 |
| Ollama | HTTP local | Funciona | 1 (herramientas, streaming) |
| Claude Code | CLI | Funciona; endurecer | 1, 6 |
| Warp | Tab Configs + `warp://` | Funciona | — |
| Navegador | `open` | Funciona | — |
| Spotify | AppleScript | Solo reproducir | 5 |
| Noticias | RSS/Atom de lista cerrada | Funciona | — |
| GitHub | Web hoy; `gh`/API después | Solo abrir | 4 |
| Moodle, Q10 | Web hoy | Solo abrir | 4 (previo *spike*) |
| Atajos de Apple | `shortcuts run` | No | 5 |
| Herramientas externas | MCP | No | 6 |
| OpenJarvis (Docker) | HTTP local | **Se retira** | 0 |
| Voz en línea | edge-tts | **Pasa a opcional** | 3 |

---

## 23. Modelo de costos

### 23.1 Recurrentes

| Concepto | Hoy | Objetivo | Clase |
|---|---|---|---|
| Modelo de lenguaje | 0 | 0 | OSS-local |
| Voz | 0 (servicio no oficial) | 0 | OSS-local / Sistema |
| Dictado | 0 | 0 | Sistema |
| Base de datos, memoria | — | 0 | OSS |
| Automatización del Mac | 0 | 0 | Sistema |
| **Claude Code** | Plan de pago existente (desde 20 USD/mes) | Igual, **opcional** | Suscripción |
| Nube LLM | 0 | 0 (apagada) | Gratis-límites |
| **Total atribuible a Jarvis** | **0** (+ suscripción ya existente) | **0** | |

### 23.2 No monetarios

| Recurso | Nota |
|---|---|
| Memoria | El recurso escaso. Presupuesto en la Investigación §16 |
| Disco | Modelos: 3–8 GB (LLM) + voz |
| Energía y batería | Inferencia local; evitar escucha permanente |
| Tiempo de desarrollo | 7–10 meses a 10–12 h/semana |
| Cuota de Claude | Cada encargo consume del plan; tope diario |

### 23.3 Costos futuros opcionales (solo con ingresos)

| Opción | Para qué | Orden de magnitud |
|---|---|---|
| API de un modelo comercial | Planificación y razonamiento superiores | Consumo |
| Voz comercial | Mayor naturalidad | Suscripción o consumo |
| Más memoria / equipo nuevo | Modelos mayores en local | Único |
| Programa de desarrolladores de Apple | Firmar para distribuir a terceros | Anual **[no verificado]** |

Ninguna exige cambiar la arquitectura: entran por adaptadores existentes.

---

## 24. Restricciones económicas

1. **Nada imprescindible puede requerir un pago recurrente.**
2. **"Gratis con límites" no es "gratis".** Los servicios con cuota son opcionales y deben poder apagarse sin perder funciones imprescindibles.
3. **"Gratis no oficial" es deuda.** No puede ser la opción por defecto (caso de la voz actual).
4. **"Open source no comercial" sirve hoy y bloquea mañana.** ADR-018: con uso personal exclusivo se admite, con etiqueta `NC` y detrás de un protocolo (revertir cuesta un adaptador). "No prevista" no es "nunca": se revisa si aparece un plan de distribución o de ingresos.
5. **Lo que Diego ya paga** (Claude) se puede usar, pero como herramienta opcional.
6. **Toda tecnología lleva su clase de costo** en la Investigación. No se presenta como gratuita una que no lo es para su función principal.
7. **La arquitectura no depende de proveedores**: cuando haya ingresos, se cambia configuración, no código.

Inventario de licencias que condicionan una eventual monetización (hoy admitidas con etiqueta `NC`, ADR-018):

| Componente | Restricción |
|---|---|
| XTTS v2 | No comercial, sin vía de licencia |
| Phonon en español | No comercial |
| Modelos preentrenados de openWakeWord | No comercial |
| Voz "Álvaro" (servicio y clon) | Propiedad de Microsoft; servicio no oficial |
| Referencias de voz "Ultron"/"Jarvis" de película | Propiedad de terceros |
| Kokoro vía eSpeak-NG | GPL en el fonemizador: obliga si se distribuye |
| Pesos de Parakeet | CC-BY: atribución |

---

## 25. Riesgos

| # | Riesgo | Prob. | Impacto | Mitigación |
|---|---|---|---|---|
| R1 | Un agente delegado daña código o datos | Media | Alto | Sandbox, hook, instantánea, tarjeta, canario (Fase 1, tarea 4) |
| R2 | Regresiones al migrar el enrutado a herramientas | Alta | Medio | Migración ruta a ruta; autoprueba de conversación tras cada paso |
| R3 | El modelo local elige mal las herramientas | Media | Alto | Camino rápido delante; pocas herramientas por turno; evaluación; modelo mayor bajo demanda |
| R4 | La memoria guarda cosas falsas y Diego deja de confiar | Media | Alto | Lo inferido se aprueba; procedencia; panel |
| R5 | Presión de memoria en 16 GB | Alta | Medio | Presupuesto; retirar Docker y XTTS; opción ligera por defecto |
| R6 | Ninguna voz local satisface | Media | Medio | La voz en línea sigue como opción; decisión por escucha |
| R7 | Cancelación de eco con efectos indeseados (música, llamadas) | Media | Medio | Configuración; desactivar interrupción si otra app usa el micrófono; audífonos |
| R8 | La voz en línea deja de funcionar de un día para otro | Media | Medio (hoy) | Respaldo local ya existe; migrar el valor por defecto |
| R9 | Cambios en Claude Code rompen la integración o su seguridad | Media | Alto | Canario en cada actualización; versión anotada |
| R10 | Ollama regresiona en herramientas | Baja-media | Alto | Versión mínima; prueba de regresión; llama.cpp como respaldo |
| R11 | Deriva de alcance: nuevas ideas cambian la dirección | **Alta** | Alto | Control de cambios (Registro §3); alcance de fase cerrado |
| R12 | Desarrollo en solitario: bloqueo o abandono | Media | Alto | Fases con valor propio; tras la Fase 2 ya hay un producto útil |
| R13 | La verificación en vivo se acumula sin hacer | Alta | Medio | Fase 0 la exige; cada fase incluye una sesión con Diego |
| R14 | Proactividad molesta → se apaga | Media | Medio | "Solo avisar" por defecto; presupuesto; métrica de utilidad |
| R15 | Pérdida de la base de datos | Baja | Alto | Copias antes de migrar; exportación; copia cifrada (P-9) |
| R16 | Fuga de datos personales por el repositorio | Baja | Alto | Repositorio privado; datos fuera de git; limpiar pruebas antes de publicar |
| R17 | Trabajo sin confirmar se pierde | Media | Medio | Tarea nº 1 |
| R18 | Licencias bloquean monetizar | **Baja** (uso personal exclusivo, ADR-018) | Medio | Inventario (§24); preferir licencias limpias |
| R19 | Actualización de macOS rompe permisos o API antiguas | Baja-media | Medio | Certificado fijo; protocolos por motor; `SFSpeechRecognizer` y `sandbox-exec` son API antiguas |
| R20 | Sobrediseño: construir el núcleo y no llegar a funciones | Media | Medio | Fase 1 migra lo existente; no añade abstracciones sin uso |

---

## 26. Plan de desarrollo por fases

Detalle completo (funcionalidades, requisitos, riesgos, pruebas, definición de terminado) en `JARVIS_ROADMAP.md`.

| Fase | Objetivo | Dificultad | Tiempo | Costo |
|---|---|---|---|---|
| **0 · Estabilización y verdad** | Guardar, verificar en vivo, documentar con veracidad, retirar OpenJarvis/Docker | Baja | 1–2 sem | 0 |
| **1 · Núcleo** | Herramientas, permisos, base de datos, bitácora, modelo con herramientas y streaming, delegación segura | Alta | 5–7 sem | 0 |
| **2 · Memoria** | Recordar entre sesiones, de forma visible y corregible | Media-alta | 4–6 sem | 0 |
| **3 · Voz conversacional** | Rápida, interrumpible, local | Alta | 4–6 sem | 0 |
| **4 · Productividad** | Plan del día real, compromisos, objetivos, hábitos | Media | 5–7 sem | 0 |
| **5 · Control de macOS** | Apps, archivos, sistema, servidores, Atajos | Media | 3–5 sem | 0 |
| **6 · Delegación avanzada** | Flujo completo con Claude Code, investigación, MCP | Media | 3–5 sem | 0 adicional |
| **7 · Proactividad** | Automatizaciones y avisos con límites | Media-alta | 4–6 sem | 0 |
| **8 · Expansión** | Abierta; exige revisión del plan | — | — | Según ingresos |

**Diferencias con la división propuesta y su justificación técnica:**

- La **Fase 1 es nueva**: todo lo demás depende de herramientas, permisos y persistencia.
- "Asistente conversacional inteligente" **no es una fase**: es la consecuencia de la Fase 1 más la 2.
- **Memoria antes que voz**: menos incertidumbre y mayor brecha. La voz se reduce de riesgo con mediciones tempranas.
- **Productividad antes que control amplio del Mac**: es el deseo más concreto y depende de la memoria.
- "Agentes especializados" **se disuelve** en perfiles (Fase 1) y delegación (Fase 6).
- La **seguridad se adelanta** a la Fase 1.

---

## 27. Roadmap

```mermaid
gantt
  title Jarvis - hoja de ruta orientativa (10-12 h/semana)
  dateFormat YYYY-MM-DD
  axisFormat %b %Y
  section Base
  F0 Estabilizacion           :f0, 2026-11-17, 14d
  F1 Nucleo                   :f1, after f0, 45d
  section Capacidades
  F2 Memoria                  :f2, after f1, 35d
  F3 Voz conversacional       :f3, after f2, 35d
  F4 Productividad            :f4, after f3, 45d
  F5 Control de macOS         :f5, after f4, 28d
  F6 Delegacion avanzada      :f6, after f5, 28d
  F7 Proactividad             :f7, after f6, 35d
```

Las fechas son orientativas; mandan los criterios de terminado de cada fase.

**Hitos con valor propio:**

| Hito | Al terminar | Compromiso | Qué cambia para Diego |
|---|---|---|---|
| H0 | Fase 0 | 1-dic-2026 | Sistema guardado, verificado, sin Docker |
| H1 | Fase 1 | 14-feb-2027 (H1a: 10-ene) | Jarvis actúa con herramientas; delegar a Claude es seguro; hay historial de todo |
| H2 | Fase 2 | 21-mar-2027 | Jarvis recuerda |
| H3 | Fase 3 | 25-abr-2027 | Se le habla y se le interrumpe con naturalidad |
| H4 | Fase 4 | 9-jun-2027 | "Organízame el día" funciona |
| H5 | Fases 5–6 | 4-ago-2027 | Controla el Mac y coordina trabajo delegado |
| H6 | Fase 7 | 8-sep-2027 | Avisa y prepara sin que se le pida |

**Las primeras cinco tareas** (detalle en `JARVIS_ROADMAP.md` §5):

1. Guardar el trabajo pendiente y sanear la documentación de estado.
2. Ejecutar la lista de verificación en vivo.
3. Desacoplar de OpenJarvis/Docker.
4. Cerrar las brechas de la delegación a Claude Code.
5. Crear la suite de evaluación y elegir modelo con datos.

---

## 28. Criterios de aceptación

Los de cada fase están en el Roadmap. Los **globales**, que deben cumplirse siempre a partir de la fase indicada:

| # | Criterio | Desde |
|---|---|---|
| G1 | La suite de pruebas y las autopruebas pasan antes de cada confirmación en git | F0 |
| G2 | Ninguna acción de nivel ≥ 2 sin ficha registrada | F1 |
| G3 | Cero afirmaciones de acción sin resultado de herramienta que las respalde | F1 |
| G4 | Con el modelo apagado, las respuestas deterministas siguen funcionando | F0 |
| G5 | Con la configuración por defecto, ningún dato personal sale del Mac | F3 |
| G6 | Añadir una capacidad no requiere modificar el camino rápido ni el motor de conversación | F1 |
| G7 | `JarvisCore` solo importa Foundation | F0 (ya) |
| G8 | Todo proceso externo tiene tiempo límite | F0 (ya) |
| G9 | Todo recuerdo es visible, editable y borrable | F2 |
| G10 | Costo recurrente atribuible a Jarvis = 0 | Siempre |
| G11 | Los textos de permisos y privacidad describen el comportamiento real | F0 |
| G12 | "Detener todo" detiene todo en menos de 5 s | F1 |
| G13 | Con Brave, Warp, un servidor de desarrollo y Claude Code abiertos, 30 min de uso: presión de memoria en verde, sin crecimiento sostenido de swap, latencia p50 dentro de objetivo | F1 (H1-9) |

---

## 29. Estrategia de pruebas

| Nivel | Qué cubre | Cómo | Estado |
|---|---|---|---|
| **Unitarias de lógica pura** | Reglas, fechas, análisis, políticas, memoria, planificador, contexto | Swift Testing sobre `JarvisCore` | Existe (193); crece con cada fase |
| **De arquitectura** | Fronteras entre módulos; ningún ejecutor fuera del despachador | Pruebas que inspeccionan el código | Existe una; añadir |
| **De persistencia** | Migraciones, consultas, FTS5 | Base de datos temporal | Fase 1 |
| **De adaptadores** | Ollama, EventKit, voz | Respuestas grabadas; dobles de prueba | Fase 1 |
| **Autopruebas de punta a punta** | Flujos completos en modo simulado | `JARVIS_SELFTEST=…` con `JARVIS_SIN_ABRIR` | Existe; ampliar |
| **Evaluación del modelo** | Elección de herramienta, argumentos, honestidad | Suite fija de ≥ 100 frases en español (30 retenidas, que no se usan para ajustar prompts), con modelo real | **Nueva (tarea 5)** |
| **Evaluación de memoria** | Recuperación y actualización | 20 preguntas sobre días anteriores | Fase 2 |
| **Evaluación de voz** | Error de palabras, latencia, interrupción | Corpus de 50 frases; audio pregrabado | Fase 3 |
| **Seguridad** | Tabla de decisión, propiedades, canario de Claude Code | Automática; en cada actualización de Claude Code | Fase 1 |
| **Rendimiento** | Latencia por etapa, memoria | `latency.log` + informe | Existe; ampliar |
| **En vivo con Diego** | Micrófono, permisos, experiencia | Lista de verificación por fase | Pendiente desde antes |

**La suite de evaluación del modelo** es la pieza nueva más importante. Cada caso: frase → herramienta esperada (o "ninguna") → argumentos esperados → nivel. Mide precisión de herramienta, validez de argumentos, tasa de "no puedo" correcta y afirmaciones falsas. Se corre contra cada modelo candidato y tras cada cambio de prompt o de versión de Ollama. Se construye a partir de la autoprueba de 20 frases que ya existe.

**Reglas:** un error corregido deja una prueba; lo que necesita a Diego se agrupa en sesiones cortas; ninguna prueba toca datos reales (ya se respeta con la lista `Jarvis-pruebas` y las carpetas temporales).

---

## 30. Mantenimiento y escalabilidad

**Mantenimiento**

| Tema | Regla |
|---|---|
| Documentación | Este plan es la fuente. `ESTADO.md` describe solo el presente. `CLAUDE.md` obliga a leer el plan |
| Decisiones | Toda decisión de arquitectura queda como ADR |
| Dependencias | Mínimas, con versión fijada y motivo |
| Versiones externas | Ollama y Claude Code con versión mínima anotada; pruebas de regresión al actualizar |
| Esquema | Migraciones numeradas; copia antes de migrar |
| Código muerto | Se elimina al detectarlo |
| Archivos grandes | Dividir al superar ~250 líneas con más de una responsabilidad |
| Git | Confirmar con frecuencia; nada valioso sin respaldo |
| Salud | Panel en Ajustes: Ollama, modelo, permisos, base de datos, voz, última copia |

**Escalabilidad** (en las dimensiones que aplican a un producto personal)

| Dimensión | Cómo escala |
|---|---|
| Capacidades | Herramientas nuevas sin tocar el núcleo; perfiles; MCP |
| Modelos | Cambio por configuración; local ↔ nube por adaptador |
| Datos | SQLite soporta órdenes de magnitud más de lo previsto; embeddings y `vec1` como vía futura |
| Hardware | Más memoria → modelo y voz mejores sin cambios de código |
| Voz | Motores intercambiables |
| Otros dispositivos | El núcleo es puro: reutilizable en otra plataforma de Apple si algún día se decide |
| Otros usuarios | **No previsto.** Requeriría separar datos personales del código y limpiar licencias |

**Lo que no escala y se acepta:** un solo usuario, un solo Mac, la app debe estar abierta.

---

## 31. Indicadores para medir el éxito

### Técnicos

| Indicador | Línea base (nov 2026) | Objetivo |
|---|---|---|
| Latencia de respuesta de texto (p50) | 2,74 s | ≤ 2,7 s; primer fragmento ≤ 1 s |
| Fin de frase → primer audio (p50) | ~5 s estimado | ≤ 1,5 s |
| Lectura de tareas (p50) | 5,66 s | ≤ 1 s |
| Precisión de elección de herramienta | Sin medir | ≥ 90 % |
| Afirmaciones de acción sin respaldo | Sin medir | 0 |
| Acciones de nivel ≥ 2 sin ficha | No aplica | 0 |
| Acierto en preguntas de memoria | 0 % (no hay memoria) | ≥ 85 % |
| Recuerdos propuestos aprobados | — | ≥ 70 % |
| Error de palabras en corpus personal | Sin medir | ≤ el actual |
| Memoria total de Jarvis | 4,5–9,6 GB estimado | ≤ 5 GB en configuración por defecto |
| Pruebas | 192 | Crece con cada fase; siempre en verde |
| Costo recurrente | 0 | 0 |

### De producto

| Indicador | Objetivo |
|---|---|
| Días por semana con uso real | ≥ 5 |
| Proporción de interacciones por voz | En aumento tras la Fase 3 |
| Plan del día usado | ≥ 4 de 7 días |
| Avisos proactivos útiles | ≥ 60 % |
| Encargos delegados completados sin intervención manual | En aumento |
| Veces que Jarvis responde "no puedo" a algo dentro del alcance | En descenso |

### De proceso

| Indicador | Objetivo |
|---|---|
| Fases cerradas con todos sus criterios | 100 % |
| Cambios de alcance dentro de una fase | 0 (salvo seguridad) |
| Ideas nuevas evaluadas con ficha antes de construirse | 100 % |
| Puntos "sin verificar con Diego" abiertos | ≤ 3 |

---

## 32. Visión de largo plazo

**A un año:** Jarvis es la primera ventana del día y la manera habitual de arrancar y coordinar el trabajo. Conoce los proyectos, los plazos y las preferencias; propone el plan; delega y verifica; avisa de lo que importa. Todo en el Mac, sin factura.

**A dos o tres años, si el proyecto genera ingresos o cambia el equipo:**

- **Modelos mejores sin cambiar nada:** más memoria permite modelos mayores en local; con ingresos, un proveedor de pago entra por el adaptador existente para las tareas que lo justifiquen.
- **Voz con identidad propia**, diseñada y de licencia limpia.
- **Presencia fuera del Mac:** un acompañante móvil para avisos y órdenes simples, con el Mac como cerebro.
- **Ecosistema:** herramientas externas por MCP; Jarvis como servidor de herramientas para otros agentes.
- **Producto para terceros**, solo tras separar datos personales, limpiar licencias y firmar para distribución.

**Lo que no cambia, pase lo que pase:**

1. Los permisos viven en el código y son auditables.
2. Los datos personales son de Diego y están en su equipo.
3. Jarvis no afirma lo que no hizo.
4. Lo imprescindible funciona sin pagar.
5. El plan cambia por decisión registrada, no por impulso.

---

## Anexo A · Glosario

| Término | Significado en este proyecto |
|---|---|
| Herramienta | Acción declarada con nombre, esquema de argumentos y nivel de permiso |
| Camino rápido | Reglas deterministas que resuelven una frase sin consultar al modelo |
| Bucle del agente | Ciclo modelo → herramienta → resultado → modelo, con pasos acotados |
| Perfil | Subconjunto de herramientas e instrucciones para un tipo de tarea |
| Motor de políticas | Código que decide si una herramienta se ejecuta |
| Ficha de aprobación | Objeto de un solo uso, ligado a una acción, emitido por la interfaz tras un clic |
| Delegación | Encargar un trabajo a un agente externo (hoy, Claude Code) |
| Bitácora | Registro de solo inserción de todas las acciones |
| Consolidación | Proceso en reposo que propone recuerdos a partir de conversaciones |
| Canario | Prueba que intenta acciones prohibidas y exige que no tengan efecto |
| Interacción pendiente | Pregunta abierta de Jarvis que condiciona cómo se interpreta la frase siguiente |

## Anexo B · Cómo usar este plan en una sesión de desarrollo

1. Leer §1, §2, §6, la fase en curso en el Roadmap y `JARVIS_EXECUTION_PLAN.md` (contrato de sesión §3 y el paquete de trabajo asignado).
2. Comprobar las ADR relacionadas con lo que se va a tocar.
3. Si la petición es una **idea nueva**: rellenar la ficha del Registro §3.2 y dar un veredicto. No construir.
4. Si la petición está **dentro de la fase**: construir, con pruebas, sin ampliar el alcance.
5. Al cerrar una fase: verificar criterios, actualizar `ESTADO.md`, revisar el registro de ideas, subir la versión del plan si algo cambió.
