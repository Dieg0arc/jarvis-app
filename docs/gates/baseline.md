# Línea base (WP0.6) · 16-nov-2026

Generada con `python3 -I tools/latency-report.py --memoria 600` (se puede repetir en cualquier momento). Equipo: MacBook Air M4, 16 GB, macOS 26.7.1. Modelo: `qwen3.5:4b-q4_K_M`. Sirve de punto de comparación para H1 y las fases siguientes.

## Latencia por etapa

Generado: 2026-11-16T20:57:17-05:00 · Fuente: `latency.log` (1353 registros, 2026-11-14 → 2026-11-17 UTC). **Incluye las autopruebas** (usan el modelo real).

| Etapa | n | p50 | p90 | máx |
|---|---:|---:|---:|---:|
| `modelo` | 578 | 1.71 s | 3.44 s | 8.95 s |
| `voz-alvaro` | 350 | 1.62 s | 2.57 s | 6.90 s |
| `lectura-recordatorios` | 202 | 5.79 s | 14.05 s | 966.62 s |
| `respuesta-completa` | 159 | 2.79 s | 4.16 s | 7.60 s |
| `voz-xtts` | 51 | 2.49 s | 4.14 s | 11.81 s |
| `decidir-orden-o-charla` | 13 | 0.31 s | 0.80 s | 0.89 s |

La etapa `respuesta-completa` por ruta de decisión (`orden` = pasó por el modelo; el resto las decide el código):

| Ruta | n | p50 | p90 | máx |
|---|---:|---:|---:|---:|
| `charla` | 109 | 2.55 s | 3.93 s | 7.60 s |
| `?` | 28 | 3.31 s | 4.51 s | 4.95 s |
| `orden` | 22 | 3.09 s | 3.42 s | 3.66 s |

## Memoria

Muestreo de 600 s, 21 muestras (cada 30 s). Carga: la que había abierta en el Mac en ese momento.

| Medida | Inicio | Fin | Mín | Máx |
|---|---:|---:|---:|---:|
| Swap usado (MB) | 1321 | 1313 | 1313 | 1321 |
| Memoria libre del sistema (%) | 32 | 51 | 32 | 55 |
| Swapouts acumulados | 94268 | 94268 | 94268 | 94268 |

| Proceso(s) | RSS medio (MB) | RSS máx (MB) |
|---|---:|---:|
| brave | 1120 | 1157 |
| claude | 1640 | 1870 |
| docker | 228 | 259 |
| jarvis | 61 | 92 |
| node | 67 | 116 |
| ollama | 61 | 134 |
| warp | 148 | 172 |

Crecimiento de swap en la ventana: **-8 MB**; swapouts nuevos: **0**.

## Cómo leerla (y sus límites)
- **Incluye las autopruebas** (las del 14 al 16-nov usan el modelo real), así que mezcla uso de Diego con pruebas. Desde WP1.2 conviene marcar el origen.
- `respuesta-completa` p50 **2,79 s** y p90 4,16 s es el número a no empeorar (objetivo F1: p50 ≤ 2,7 s y primer fragmento ≤ 1 s, hoy sin streaming). La ruta `?` son registros anteriores a que se anotara la ruta.
- `lectura-recordatorios` p50 **5,79 s**, p90 14,05 s (AppleScript); objetivo F1 con EventKit: ≤ 1 s. El máximo de 966 s fue una espera sin tiempo límite (ya corregido el 15-nov).
- `voz-alvaro` p50 1,62 s: tiempo de la síntesis en línea por frase. Objetivo F3: fin de frase → primer audio ≤ 1,5 s p50.
- **Memoria:** durante la ventana de 10 min (Brave, Claude Code, Warp, Docker con la base de Fingest, procesos `node`, Spotify y Jarvis abiertos) no hubo presión (libre 32–55 %), el swap no creció y **no hubo swapouts nuevos**. **Límite:** en esa ventana Ollama tenía el modelo descargado de memoria (RSS 61 MB; con el modelo cargado ronda 1,1 GB de proceso + 3,15 GB del modelo) y no estaba corriendo el servidor de desarrollo de Fingest, así que **no es todavía la prueba H1-9 de 30 min con todo encendido**. El swap parte de ~1,3 GB de horas anteriores (el sistema solo lo devuelve al reiniciar).
- Presión de memoria con Phonon cargado junto al modelo: +0,2 GB (preflight 8).
