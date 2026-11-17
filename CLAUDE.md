# Jarvis (app de Mac de Diego) — lee esto primero

1. **Lee `ESTADO.md`** (en esta carpeta): es la hoja de estado completa (qué hace Jarvis, cómo está armado, reglas, qué sigue).
2. Lee también la memoria: `~/.claude/projects/-Users-diego/memory/` (MEMORY.md y los archivos que enlaza: quién es Diego, cómo explicarle, reglas).
3. Mira `git log --oneline | head` y `git status` antes de tocar nada. Rama de trabajo: **`main`**. Remoto: repo **privado** `Dieg0arc/jarvis-app` en GitHub (el de datos y voz es `Dieg0arc/jarvis-local`). Cada commit se sube con `git push`. **Nunca lo hagas público sin limpiar antes** `ESTADO.md`, `.impeccable.md` y las pruebas (tienen datos personales de Diego).

## Quién es el usuario y cómo hablarle
Diego, 20 años, estudiante de Ingeniería de Software. **Español, de «tú», corto, sin tecnicismos; analogía simple primero, detalle después.**
Pidió: **«no seas técnico, no te extiendas, háblame de tú, hazme preguntas y te respondo, tranquilito»** y que **se le pregunte antes de construir algo nuevo** (una pregunta a la vez).

## Qué es el proyecto
App nativa de Mac (SwiftUI, SwiftPM) que es su asistente personal **Jarvis**: tareas (app Recordatorios), agenda, charla con un modelo local (Ollama, `qwen3.5:4b-q4_K_M`), voz de Ultron, libreta personal (cobros, clases, gimnasio), universidad (Moodle + Q10 + GitHub) y novedades de IA/gym.
- `Sources/JarvisCore/` = lógica pura, **solo Foundation** (una prueba lo exige). `Sources/Jarvis/` = la app. `Tests/JarvisCoreTests/` = pruebas.
- Datos y voz viven en **otro repo**: `~/Projects/openjarvis-local` (`vida.json`, `routine.json`, `data/`, `vault/`, `voice/` están **fuera de git** y son privados; no los imprimas ni los subas).

## Comandos
- Pruebas: `./tools/test.sh` (190 deben pasar).
- Conversación real de punta a punta (sin abrir nada): `JARVIS_SELFTEST=conversacion JARVIS_SIN_ABRIR=1 .build/debug/Jarvis` (con `JARVIS_FAKE_NOW="17:45"` simula la hora).
- Instalar: `./install.sh` (**cierra y reabre el Jarvis de Diego**; firma con el certificado local «Jarvis Local» para que macOS no repita permisos; si falta: `./tools/crear-firma.sh`).

## Reglas que no se rompen
- **Nada se escribe en Recordatorios sin el clic de Diego en la tarjeta.** Solo en las listas de `writable_lists.txt`. **Borrar nunca.** Una pregunta nunca crea una tarea.
- Jarvis solo abre destinos de la lista cerrada `RoutineLink` (playlist, github, moodle, q10) con enlaces de `routine.json` (https o `spotify:`).
- **Nunca `pkill -f` por nombre.** Cerrar el Jarvis de Diego solo por PID exacto (`pgrep -x Jarvis`) o con `./install.sh`. Probar copias con `open -n` desde otra ruta.
- Las pantallas suelen estar bloqueadas: no se puede ver la GUI ni pulsar permisos. Los permisos (micrófono, dictado, calendario) los concede Diego.
- Datos personales: privados. Lo único que sale a internet es la voz de Álvaro (edge-tts, autorizado por Diego) y la lectura de páginas públicas de noticias (sin datos suyos).
- **Commit solo cuando Diego lo pida** («guarda todo»). Mensajes en español, con el `Co-Authored-By` que indique el sistema.
- Un hook (GateGuard) pide exponer hechos (quién lo llama, si ya existe algo igual, datos, instrucción textual de Diego) antes de crear o editar archivos y antes de comandos destructivos (`rm -rf` está vigilado; evítalo).
- **Proyectos** (`proyectos.json`, privado, permiso 600, NO va a git): Jarvis lo ESCRIBE, pero solo cuando Diego enseña un proyecto y contesta «sí». Solo crea o suma, nunca borra. Abre terminales de Warp con comandos de la lista cerrada `ProjectBook.allowedCommands`; lo dicho en voz o chat nunca se ejecuta como comando. Detalle en ESTADO.md → «Gestor de proyectos». Prueba de punta a punta: `JARVIS_SELFTEST=proyectos JARVIS_SIN_ABRIR=1 JARVIS_PROYECTOS_DIR=<carpeta vacía>`.
- **Jarvis es el jefe de Claude Code** («dile a Claude que haga un testeo…»): corre `claude -p` en segundo plano, SIN shell (la instrucción es un solo argumento), y cuenta el resultado. Claude puede leer, editar, crear y correr pruebas, pero `rm`, `sudo` y `git commit/push/reset/checkout/clean/rebase/stash` están **bloqueados** (tope de 3 USD y 25 min por encargo). **Nunca uses `--permission-mode acceptEdits`**: deja ejecutar `rm -rf` dentro de la carpeta (comprobado). **Desde el 17-nov-2026 no hay «sí, autorizo»**: Claude nunca lleva `Bash` libre, y no se delega si el proyecto tiene cambios sin guardar (contención interina, WP0.1b). Detalle en ESTADO.md → «Jarvis es el jefe de Claude Code».
- Ultron (`~/jarvis`) no se enciende solo. **No correr Ultron y Jarvis a la vez** (pelean por el micrófono).

## Qué sigue (detalle en ESTADO.md → «Pendiente»)
Carro (Tracker 2014: SOAT, tecnomecánica, impuesto, aceite, km), enfoque en proyectos, plan de voz (que entienda mejor y sin decir «Jarvis» primero), gestor de entornos («voy a trabajar en Fingest» abre sus repos, terminal y Claude Code), limpiar código muerto, licencias antes de cobrar. El respaldo en GitHub y el paso a `main` ya están hechos. **Primero hazle las preguntas a Diego.**
