# Jarvis · hoja de estado

Última actualización: 15 de noviembre de 2026. Léela primero si abres un chat nuevo.

## Qué es
App nativa de Mac (SwiftUI) que hace de asistente personal: módulos Inicio, Tareas, Agenda y Charla, con voz.
Todo corre en tu Mac y es gratis. Las tareas viven en la app **Recordatorios**; el modelo de lenguaje es **Ollama** (`qwen3.5:4b-q4_K_M`).

## Cómo está armado
Piensa en una casa: cada cuarto tiene una función, y hay **una pared gruesa** que separa el cuarto de la lógica del resto.

```
Package.swift
├─ Sources/JarvisCore/      ← LA PARED: lógica pura, solo conoce Foundation (sin pantallas, voz ni Recordatorios)
│   ├─ Modelos/             tarea, propuesta, mensaje, evento
│   ├─ Ordenes/             entender órdenes: Intent, DayWords («el lunes»), ListChoice, ActionParser, Prompts, TaskParser
│   ├─ Resumen/             resumen del día y huecos libres
│   ├─ Charla/              instrucciones del modelo para la charla libre
│   └─ Texto/               fechas en español, mensajes de error claros
├─ Sources/Jarvis/          ← LA APP (usa el Core)
│   ├─ App/                 arranque, reloj de pruebas, capturas
│   ├─ Cerebro/             AppModel: lo que vive mientras la app está abierta (tareas, agenda, modelo, voz, conversación)
│   ├─ Datos/               Recordatorios (Writer, TaskStore), calendario, cliente del modelo, configuración
│   ├─ Voz/                 VoiceService repartido por función (escucha, Piper, XTTS, habla…)
│   ├─ Pantallas/           solo dibujan: ContentView, HomeView, Tareas/, Chat/, Agenda/, Modulos/, Orbe/, Estilo/
│   ├─ Pruebas/             SelfTest y ChatTest (necesitan Recordatorios / el modelo encendidos)
│   └─ Utilidades/
└─ Tests/JarvisCoreTests/   pruebas automáticas del Core (rápidas, no tocan nada de tu Mac)
```
Datos y voz viven aparte, en `~/Projects/openjarvis-local` (otro repositorio git): `reminders_write.py` (escribe), `export_reminders.sh` (lee), servidor de voz XTTS, `writable_lists.txt`.

## Cómo se usa
| Qué | Comando |
|---|---|
| Compilar la app | `./build.sh` (genera `Jarvis.app` aquí) |
| Instalarla | `./install.sh` (la copia a `~/Applications`) |
| Pruebas automáticas (44) | `./tools/test.sh` |
| Prueba de escritura | `JARVIS_SELFTEST=1 .build/debug/Jarvis` |
| Prueba de comprensión (20 frases, usa el modelo) | `JARVIS_SELFTEST=chat .build/debug/Jarvis` |

Las pruebas de escritura crean una tarea «ZZ…» en la lista **`Jarvis-pruebas`** y la deshacen. Esa lista **tiene que existir** en Recordatorios (hoy existe, vacía).

## Reglas que no se rompen
1. Nada se escribe sin que confirmes la tarjeta con un clic.
2. Solo se escribe en las listas de `writable_lists.txt`. Borrar nunca; solo completar y editar.
3. Las tareas nuevas van a tu lista real (hoy `Personal`), **no** a una de pruebas. Las autopruebas solo usan `Jarvis-pruebas`.
4. `JarvisCore` solo importa Foundation. Una prueba (`Arquitectura`) falla si alguien le mete SwiftUI, voz, calendario…
5. Los días con nombre («el lunes», «mañana») y los tiempos relativos los calcula el **código**, no el modelo (un modelo de 4B se equivoca contando días).

## Arreglado el 15-nov-2026
- **Las tareas nuevas por chat iban a la lista de pruebas** (la elegía el orden alfabético), y esa lista ni existía → crear tareas por chat fallaba con un error críptico. Ahora va a la lista real y el error se explica en claro.
- **«El lunes» salía martes.** Ahora el código corrige el día. Prueba de comprensión: de 19/20 a 20/20.
- **Si Recordatorios no respondía, la app quedaba esperando para siempre** (no volvía a leer ni a escribir hasta reiniciar). Ahora corta a los 45 s (escribir) y 90 s (leer) y avisa.
- Posibles cierres inesperados: escribirle a un proceso ya muerto (SIGPIPE) y esperar a un proceso que no arrancó.
- Si el modelo no está instalado en Ollama, el mensaje ahora lo dice (antes: «el modelo respondió con un error»).
- Código muerto eliminado (`NeuralLinks`, `markVoice`). La prueba de comprensión ya no compara un modelo (`9b`) que no está instalado.

## Pendiente (por orden de importancia)
1. ~~Memoria~~ **Resuelto el 15-nov-2026:** el modelo ahora es `qwen3.5:4b-q4_K_M` (3,2 GB cargado; el anterior `qwen3.5:4b` ocupaba 12,6 GB). Misma comprensión (20/20); cada petición tarda ~2,5 s en vez de ~0,7 s. Swap: de 14,2 GB a 4,3 GB. El modelo anterior sigue instalado: para volver, cambiar `default_model` en `~/Projects/openjarvis-local/data/config.toml`, `Config.defaultModel` y reiniciar el contenedor (`docker restart jarvis-local-jarvis-1`). **Docker NO era el problema:** el contenedor de Jarvis usa 126 MiB y la VM de Docker ~400 MB reales.
2. **Verificar visualmente** Inicio/Tareas/Charla con la app nueva (la pantalla estaba bloqueada al probar). Instalar con `./install.sh` y abrir.
3. Probar tú la voz de Fish (cómo suena) y que te escuche con tu micrófono.
4. Licencias antes de cobrar: motor de voz XTTS (CPML, solo no comercial) y términos de Fish Audio.
5. Aún grandes: `OrbView` (200), `AgendaPanel` (242), `ChatTest` (396), `JarvisClient` (192). Ninguno urgente.
