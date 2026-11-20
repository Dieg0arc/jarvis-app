# Jarvis (app de Mac de Diego) — lee esto primero

1. **Lee `docs/JARVIS_MASTER_PLAN.md`** (§1, §2, §6) y **`docs/JARVIS_EXECUTION_PLAN.md`** (§3 y el WP que te toque). Son la fuente de verdad: visión, alcance, arquitectura y fases. **No propongas ni construyas funcionalidades fuera del WP.**
2. Lee **`ESTADO.md`** (qué funciona hoy y cómo se prueba) y la memoria: `~/.claude/projects/-Users-diego/memory/`.
3. Mira `git log --oneline | head` y `git status` antes de tocar nada. Rama base: **`main`**; cada WP en su rama `wp/<id>-<slug>`. Remoto: repo **privado** `Dieg0arc/jarvis-app` (datos y voz: `Dieg0arc/jarvis-local`). **Nunca lo hagas público sin limpiar antes** `ESTADO.md`, `.impeccable.md` y las pruebas (tienen datos personales de Diego).

## Quién es el usuario y cómo hablarle
Diego, 20 años, estudiante de Ingeniería de Software. **Español, de «tú», corto, sin tecnicismos; analogía simple primero, detalle después.**
Pidió: **«no seas técnico, no te extiendas, háblame de tú, hazme preguntas y te respondo, tranquilito»** y que **se le pregunte antes de construir algo nuevo** (una pregunta a la vez).

## Qué es el proyecto
App nativa de Mac (SwiftUI, SwiftPM): asistente personal **Jarvis** con tareas (Recordatorios), agenda, charla con un modelo local (Ollama, `qwen3.5:4b-q4_K_M`), voz, libreta personal, universidad (Moodle + Q10 + GitHub), novedades de IA/gym, gestor de proyectos y delegación a Claude Code.
- `Sources/JarvisCore/` = lógica pura, **solo Foundation** (una prueba lo exige). `Sources/Jarvis/` = la app. `Tests/JarvisCoreTests/` = pruebas.
- Datos y voz viven en **otro repo**: `~/Projects/openjarvis-local` (`vida.json`, `routine.json`, `proyectos.json`, `data/`, `vault/`, `voice/` están **fuera de git** y son privados; no los imprimas ni los subas).
- Equipo: MacBook Air M4, 16 GB, macOS 26.7.1 (uso personal; ADR-018). Compila solo con Command Line Tools (sin Xcode).

## Comandos
- Pruebas: `./tools/test.sh` (**256** deben pasar).
- Conversación real de punta a punta: `JARVIS_SELFTEST=conversacion JARVIS_SIN_ABRIR=1 .build/debug/Jarvis` (con `JARVIS_FAKE_NOW="17:45"` simula la hora). Proyectos y Claude: `JARVIS_SELFTEST=proyectos JARVIS_SIN_ABRIR=1 JARVIS_PROYECTOS_DIR=<carpeta vacía>`.
- Instalar: `./install.sh` (**cierra Jarvis y no siempre lo reabre**: después `open ~/Applications/Jarvis.app`; firma con «Jarvis Local»; si falta: `./tools/crear-firma.sh`).

## Reglas que no se rompen
- **Nada se escribe en Recordatorios sin el clic de Diego en la tarjeta.** Solo en las listas de `writable_lists.txt`. **Borrar nunca** (tareas). Una pregunta nunca crea una tarea.
- **Calendario (19-nov-2026, orden de Diego «si epa me gusta esa idea»):** Jarvis escribe en el Calendario SOLO dos cosas, siempre con tarjeta y el clic de Diego: **crear** un evento nuevo («crea un evento mañana de 9 a 10…») y **quitar UNA ocurrencia** de un evento («mañana no voy al gym» → `span: .thisEvent`: los demás días de una serie no se tocan). Nunca modifica otro evento, nunca borra una serie entera, nunca sin clic. Es la ÚNICA excepción a «borrar nunca».
- La rutina y la universidad solo abren destinos de la lista cerrada `RoutineLink` con enlaces de `routine.json` (https o `spotify:`).
- **Abrir apps y páginas web (19-nov-2026, orden de Diego «no me gusta que confirme»):** «abre <app>», una palabra suelta que es una app instalada («WhatsApp») y «abre Gmail / gmail.com en Brave» se hacen AL INSTANTE, sin preguntar (las páginas: solo https, en el navegador de `routine.json`). **Dar comandos (17-nov-2026):** «ejecuta el comando …» se MUESTRA exacto y se hace SOLO con el «sí» de Diego (dicho o escrito; vence a los 5 min; otra frase la cancela). Jamás se ejecuta un comando sin ese sí. Se vetan, ni con permiso, `sudo`, borrar disco/carpeta personal, formatear, escribir en discos, apagar y `curl|sh` (`ActionTalk.refusal`). Los servidores van a una pestaña de Warp; el resto corre en segundo plano con límite de 2 min y se cuenta el resultado.
- **Nunca `pkill -f` por nombre.** Cerrar el Jarvis de Diego solo por PID exacto (`pgrep -x Jarvis`) o con `./install.sh`. Probar copias con `open -n` desde otra ruta.
- Las pantallas suelen estar bloqueadas: no se puede ver la GUI ni pulsar permisos. Los permisos los concede Diego.
- Datos personales: privados. Lo único que sale a internet es la voz de Álvaro (edge-tts, autorizado por Diego) y la lectura de páginas públicas de noticias.
- **Dinero (20-nov-2026, orden de Diego «registrar lo que le dije»):** `gastos.json` y `dinero.json` (ahorro por cajita, deuda y cupo de la tarjeta) son PRIVADOS (permiso 600, fuera de git: verifica que estén en el `.gitignore` de openjarvis-local). Jarvis los escribe SOLO con el clic de Diego en una tarjeta, tras leer capturas con OCR local (nada sale a internet). **Excepción (órdenes habladas, 20-nov):** «mi tarjeta corta el 28, avísame dos días antes», «me pagan el 28» y «en la cajita de mes tengo 720 mil» se guardan AL DECIRLOS (son órdenes explícitas de Diego; lo que sale de capturas o listas pegadas SIGUE pidiendo clic). Las pruebas usan SIEMPRE rutas temporales (`JARVIS_GASTOS_FILE`, `JARVIS_DINERO_FILE`); jamás imprimas ni subas los montos reales de Diego ni los nombres de personas que salgan en una captura (no se guardan).
- **Proyectos** (`proyectos.json`): Jarvis solo lo escribe cuando Diego enseña un proyecto y contesta «sí» (o lo ordena explícito: «guarda esto como X»); solo crea o suma. Terminales de Warp con comandos de la lista cerrada `ProjectBook.allowedCommands`; lo dicho en voz o chat nunca se ejecuta como comando.
- **Jarvis delega en Claude Code** («dile a Claude que…»): `claude -p` en segundo plano, SIN shell, lista segura (leer, editar, correr pruebas) y `rm`, `sudo`, `git commit/push/reset/checkout/clean/rebase/stash` bloqueados SIEMPRE (ni con permiso); tope 3 USD y 25 min. **Nunca `--permission-mode acceptEdits` ni `Bash` abierto.** **Autorización (17-nov-2026, orden de Diego «dele permisos siempre y cuando YO autorice»):** si un encargo nuevo cae en un proyecto con cambios sin guardar, Jarvis pregunta UNA vez («¿lo autoriza igual?»); si a Claude se le niega un comando, Jarvis lo muestra EXACTO y, con el «sí» de Diego, ese comando exacto (y ningún otro) entra a esa ejecución. Los encargos que llegan mientras Claude trabaja quedan en fila, no se pierden.
- **Protocolo de inicio de un proyecto:** Jarvis (no Claude) corre `git fetch` y, solo con el árbol limpio y sin ramas separadas, `merge --ff-only`; nunca `reset/checkout/stash/push` ni un `pull` con fusión; ante cualquier riesgo se detiene y pregunta. Los comandos de Warp siguen siendo la lista cerrada.
- Ultron (`~/jarvis`) no se enciende solo. **No correr Ultron y Jarvis a la vez** (pelean por el micrófono).
- Un hook (GateGuard) pide exponer hechos antes de crear/editar archivos y antes de comandos destructivos (`rm -rf` vigilado; evítalo).

## Contrato de sesión (Plan de Ejecución §3) — obligatorio
1. **Leer antes de escribir:** Plan Maestro §1, §2, §6; la fase del Roadmap; las ADR que toque el WP; el WP asignado.
2. **Una sesión = un WP.** El alcance es la lista de «Entregables». Nada más.
3. **Idea nueva o cambio de rumbo = no construir.** Ficha de Registro §3.2 (`docs/JARVIS_DECISION_LOG.md`), veredicto, a la lista de ideas. Excepciones: fallo de seguridad, pérdida de datos, algo que impide usar Jarvis.
4. **No actuar contra una ADR aceptada.** Si cree que está mal: lo dice, explica y propone la ADR sustituta.
5. **Una rama por WP**, commits pequeños. Pruebas y autoprueba `conversacion` en verde antes de cada commit. **Commit en la rama del WP; push y merge solo por orden expresa de Diego.** Mensajes en español con el `Co-Authored-By` que indique el sistema.
6. **Prohibido tocar:** `vida.json`, `.env`, `data/`, `vault/`, `~/.claude/`. Ninguna prueba usa datos reales.
7. **No inventar APIs:** toda API o biblioteca sin verificar se prueba con un spike mínimo y se cita la versión antes de integrarla.
8. **Dependencias:** solo GRDB (F1), FluidAudio (F3, si la medición lo elige) y SDK de MCP (F6). Otra requiere ADR.
9. **Desde F1: una sola vía de ejecución.** Ningún ejecutor se invoca fuera del despachador.
10. **Detenerse y preguntar si:** el WP supera el doble de su tamaño; una prueba existente debe cambiar de significado; hay que tocar una ADR.
11. **Cierre de WP:** pruebas nuevas para la lógica pura; autopruebas en verde; `ESTADO.md` (≤ 10 líneas); reporte: hecho frente a entregables · no hecho y por qué · ideas aparcadas · qué necesita de Diego · qué quedó sin verificar en vivo.
Documentos nuevos permitidos: solo ADR, `ESTADO.md` y un reporte de una página por compuerta en `docs/gates/`.

## Dónde estamos
Fase 0 (estabilización) en curso; ver `docs/JARVIS_EXECUTION_PLAN.md` §6 y los reportes en `docs/gates/`. **Primero hazle las preguntas a Diego.**
