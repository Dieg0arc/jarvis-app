# Jarvis · estado actual

Última actualización: 16-nov-2026 (noche, saludo corto). **Solo describe el presente**: qué funciona hoy y cómo se prueba. Visión, arquitectura, fases y decisiones viven en `docs/` (empieza por `docs/JARVIS_MASTER_PLAN.md`). La hoja de estado larga anterior (con la historia de cada decisión) está en el historial de git (`git show e61068e:ESTADO.md`).

## Dónde está todo
- App: `~/Projects/jarvis-app` (SwiftPM; `JarvisCore` = lógica pura solo Foundation, `Jarvis` = app). Instalada en `~/Applications/Jarvis.app`, firmada con el certificado local «Jarvis Local» (macOS no repite permisos).
- Datos y voz: `~/Projects/openjarvis-local` (otro repo). **Privados y fuera de git:** `vida.json`, `routine.json`, `proyectos.json`, `data/`, `vault/`, `voice/`.
- Modelo: Ollama `qwen3.5:4b-q4_K_M`. Voz: Álvaro (edge-tts) con interruptor `voice/voz.txt` = `local` (XTTS). Phonon `phonon:40m-es` está instalado en Ollama solo para pruebas.
- Respaldo: repo privado `Dieg0arc/jarvis-app`. Los WP viven en ramas `wp/*`; `main` se actualiza solo por orden de Diego.

## Qué funciona hoy
- **Tareas** con tarjeta de confirmación (Recordatorios; nunca borra), **agenda**, **charla** con el modelo, respuestas directas sin modelo (hora, tarea urgente, vencidas, reuniones, huecos).
- **Router en código**: decide qué hacer con cada frase; una tarea solo se crea si lo pides explícito. «Eso todavía no puedo» para lo que no existe.
- **Al tocar el cerebro** (micrófono): dice algo corto — «Ya estoy encendido, señor. ¿Qué quiere hacer?» — y espera tu orden (nada de resumen ni preguntas antes). La orden la hace el chat normal («voy a empezar con Fingest»…) y DESPUÉS pregunta, una a la vez y con sí/no: ¿su playlist? → ¿su agenda de hoy? → ¿sus tareas de hoy? (lo que ya pediste no lo pregunta; en clase no ofrece música). Al abrir la app NO habla solo. Las novedades de IA/gym siguen disponibles si las pides.
- **Proyectos, preguntas:** «¿qué proyectos tienes?» / «¿tienes uno llamado X?» lo contesta el código con lo guardado (antes el modelo se inventaba uno); «empieza con (el proyecto de) X», «empiezo con…» abren el proyecto o, si no lo conoce, ofrecen aprenderlo. Al modelo se le prohíbe hablar de qué proyectos hay.
- **Nombre explícito:** «guarda esto como Fingest», «llámalo Fingest», «ponle de nombre…», «el nombre es…» mandan sobre cualquier «proyecto» dentro de un texto pegado (el nombre de un PDF ya no cuenta). Con la pregunta «¿lo guardo?» abierta, «no, llámalo X» corrige el nombre y vuelve a preguntar.
- **Protocolo de inicio** (se activa al enseñar un proyecto con un texto que diga «PROTOCOLO… sincronizar… GitHub…»; queda `protocolo: true` en `proyectos.json`): «vamos a empezar con X» hace, en orden: Claude Code en cada carpeta (backend y frontend, pestañas de Warp independientes) → GitHub en cada repositorio → servidores → página local (solo si el servidor responde) → informe (rama y estado de cada repo, servidores, dirección abierta, avisos; nunca finge). **GitHub lo hace Jarvis con `git` (no Claude):** `fetch`, y solo un avance rápido (`merge --ff-only`) en árbol limpio; `dev`/`main` atrasadas se ponen al día solo con avance rápido. Si hay cambios locales + novedades, conflictos, ramas separadas o no hay internet, **se detiene y pregunta** («¿levanto igual?»). Nunca `reset`, `checkout`, `stash`, `pull` con fusión ni `push`. Si el backend no tiene script `dev`/`start`, lo dice («no sé cómo se inicia») en vez de inventarlo. «Corre Fingest» (solo servidores) no pasa por el protocolo. Probado con repositorios de git reales de mentira (`proyectos`).
- **Título como nombre:** si pegas un texto que empieza con un título («# FINGEST — Configuración…») y no dices el nombre aparte, el título es el nombre (antes Jarvis preguntaba «¿cómo se llama?» y no guardaba nada).
- **Enseñar un proyecto:** «ruta» ya no puede ser el nombre; si pegas rutas sin decir cómo se llama, Jarvis lo pregunta en vez de adivinar.
- **Libreta**: cobros (aviso hoy y 2 días antes), clases y gimnasio desde el calendario, universidad (Moodle + Q10 + GitHub, y apertura automática al detectar clase).
- **Novedades** de IA y gym (titulares reales, sin pedirle al modelo que resuma).
- **Voz fase 1**: modo conversación (20–30 s sin decir «Jarvis»), «Jarvis» al inicio o al final, 1,5 s de silencio.
- **Gestor de proyectos** (se enseña pegando rutas por chat → «sí»): «voy a trabajar en X» abre enlaces, pestañas de Warp (comandos de lista cerrada), archivos y el servidor local.
- **Jarvis jefe de Claude Code** («dile a Claude que…»): corre en segundo plano y cuenta el resultado; sesión retomable 3 h. **Contención interina (WP0.1b):** sin `Bash` libre, «sí, autorizo» no habilita nada, y se rechaza el encargo si el proyecto tiene cambios sin guardar (`git status --porcelain`).
- **Correr el proyecto** («corre / despliega / levanta el proyecto», «arranca el back», «despliega Fingest»): abre Warp con una pestaña por carpeta y escribe el comando que cada una necesita hoy (lee su `package.json` y su gestor: `npm run dev`, `pnpm dev`, `yarn dev`, `bun dev` o `npm start`); abre la página local cuando el servidor responde. **No** usa Claude, ni abre enlaces ni archivos; «corre las pruebas» no cuenta. Sin nombre usa el último proyecto. «Despliegue» es siempre local: nunca publica. No levanta Docker ni compose (fuera de la lista cerrada).
- **Correcciones del 16-nov (noche):** «trabajemos Fingest» (sin «en»), «a trabajar…», «sigamos con…», «retomemos…» abren el proyecto; una queja como «¿por qué no abres Fingest?» hace lo pedido en vez de preguntarle al modelo. Al modelo se le dice qué frases hace la app y que **nunca** mande a decirle a Claude que abra, corra o despliegue algo (antes lo sugería siempre). 202 pruebas.
- **Correcciones del 16-nov (noche, 2):** si un proyecto no tiene página local guardada, Jarvis la **deduce** por su servidor (Vite→5173, Next→3000, `--port N`…), espera a que responda, la abre y avisa «probé con…» (no la guarda sin tu «sí»). Una dirección `http://localhost:…` pegada sola se ofrece como página del último proyecto («¿le agrego la dirección…?»). Entiende «abra», «levántalo», «despliégalo», «localhost:5173» sin http. Un «sí/no» solo cuenta si la frase es SOLO eso («no abriste esto ?» ya no es un «no»). Quejas sin nombre («¿por qué no abres eso?») usan el último proyecto. Si pides lo mismo dos veces en 3 min no duplica las terminales. 227 pruebas.
- **Arranque automático**: `~/Library/LaunchAgents/local.jarvis.app.plist` (se activa con `./install.sh --login-item`; `./uninstall.sh` lo quita). `install.sh` sin esa opción dice «no activado» aunque el archivo exista: es solo el aviso.

## Cómo se prueba
| Qué | Comando |
|---|---|
| Pruebas unitarias (227) | `./tools/test.sh` |
| Compilar / instalar | `./build.sh` · `./install.sh` (cierra Jarvis; reabrir con `open ~/Applications/Jarvis.app`) |
| Conversación completa (internet y modelo reales) | `JARVIS_SELFTEST=conversacion JARVIS_SIN_ABRIR=1 .build/debug/Jarvis` |
| Proyectos y Claude (simulado) | `JARVIS_SELFTEST=proyectos JARVIS_SIN_ABRIR=1 JARVIS_PROYECTOS_DIR=<carpeta vacía> .build/debug/Jarvis` (con `JARVIS_CLAUDE_REAL=1` corre Claude de verdad) |
| Por qué decide cada frase (solo lectura) | `JARVIS_SELFTEST=sonda` · lo que diría al abrir el día: `JARVIS_SELFTEST=dia` |
| Escritura en Recordatorios / comprensión / voz / frases / pantallas | `JARVIS_SELFTEST=1` · `chat` · `voz` · `frases` · `ui` |
`JARVIS_FAKE_NOW="17:45"` simula la hora. Las pruebas de escritura usan la lista `Jarvis-pruebas` (debe existir).

**Estado de las pruebas (16-nov-2026):** 227 unitarias, `proyectos` y `conversacion` en verde. (Antes `conversacion` fallaba 1 comprobación: la prueba suponía que había tareas, pero tus 6 pendientes son suscripciones, que no cuentan como tareas; ahora acepta «No tiene tareas pendientes» cuando no hay.)

## Sin verificar en vivo (lo hace Diego en WP0.7)
Arranque tras reiniciar el Mac · voz completa por micrófono (y leer el resultado de Claude) · permisos (dictado, Automatización de Spotify, que no se repitan tras reinstalar) · apertura automática de clase (Electiva II, lunes 12:30) · Claude Code con un servidor persistente (queda para WP1.5b por la contención).

## Pendiente que no es del plan
Datos del carro (SOAT, tecnomecánica, impuesto, aceite, km) → F4. Dudas de Diego: si «Liderazgo Tecnológico» es materia; qué es el «16 de junio».

## Trabajo en curso (Plan de Ejecución, Fase 0)
- WP0.1a guardar ✔ · WP0.1b contención ✔ · WP0.2 preflight ✔ (`docs/gates/preflight.md`) · WP0.3 documentos v1.1 ✔ · WP0.4 desacople ✔.
- **WP0.4:** «en línea» = Ollama responde (`/api/version`). Eliminados `chatViaServer`, `research`, `loadModel`, el arranque de Docker (`start_jarvis.sh`) y la lectura de `.env` (`Config.apiKey`, `baseURL`, `startScript`). `JarvisClient.start()` solo abre la app de Ollama. Con el contenedor `jarvis-local-jarvis-1` detenido (puerto 8000 cerrado), `conversacion` da el mismo resultado que antes (30 ok, 1 falla conocida). **Docker Desktop sigue encendido a propósito: aloja `softure_fingest-db-1` (Fingest).** El contenedor viejo ocupa ~156 MiB y ya no hace falta: se puede apagar con `docker stop jarvis-local-jarvis-1`.
- **WP0.5 textos veraces ✔:** `Info.plist` ya no dice «solo lectura» para Recordatorios/Automatización (escribe tras tu clic; controla Spotify) ni que el audio sea «solo al pulsar»; la barra ya no dice «100 % local» (la voz de Álvaro sí envía texto a Microsoft; `voz.txt`=`local` lo evita); comentarios de `VoiceService` y de `docker-compose.yml` (repo `openjarvis-local`, rama `wp/0.5-textos`) corregidos. `CalendarStore` sí es solo lectura (cierto).
- **WP0.8 spikes ✔** (`docs/gates/spikes-0.8.md`): instantánea con objeto de git sin referencia (0,04 s / 0,02 s, byte a byte); el sandbox deja correr servidores solo con `allowLocalBinding`; el socket de Docker queda cerrado (Docker por tarjeta); el hook `PreToolUse` **sí bloquea**; canal hook→app = JSONL + archivos de respuesta (p50 25 ms). Hallazgo: los hooks de *plugins* (GateGuard) siguen activos en `claude -p` aunque se use `--setting-sources project`.
- **WP0.9 ✔:** el dictado recibe vocabulario propio (`DictationVocabulary`: «Jarvis», proyectos y alias, materias y apps; ≤ 100 frases) por `contextualStrings`; se eliminó el código muerto `RouterPrompt` (y su prueba y el bloque de la autoprueba `chat` que clasificaba con el modelo). `Intent.isCommand` se conserva: `QuickAnswers` aún lo usa. 194 pruebas. **Sin verificar con la voz real** que mejore el reconocimiento (se mide en el bake-off de WP3.7).
- **WP0.6 ✔** (`docs/gates/baseline.md`, `tools/latency-report.py`). **Reporte H0:** `docs/gates/H0.md` (no se cierra: faltan tu lista en vivo, el push y la falla de `conversacion`).
- Sigue: WP0.7 verificación en vivo (Diego) y cerrar H0.
