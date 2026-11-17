# WP0.8 · Spikes de endurecimiento (16-nov-2026)

Todo se midió en proyectos **señuelo** dentro de la carpeta temporal (nunca en Fingest ni en datos de Diego). Equipo: M4, 16 GB, macOS 26.7.1, Claude Code 2.1.326. Alimenta WP1.5a/1.5b.

## 1. Instantánea previa — decisión: **Método A (objeto de git sin referencia + copia de lo no seguido + copia del índice)**

Señuelo: 30.842 archivos (121 MB: 400 seguidos, 30.000 en `node_modules` ignorado), 20 archivos modificados, 10 sin seguir, 1 en el índice. Tras la instantánea se simuló a Claude: editar 5 archivos, borrar 1 seguido, crear 3 nuevos, tocar y borrar archivos sin seguir, hacer `git add` de uno nuevo.

| | A · `git stash create` + copia de no seguidos + `.git/index` | B · clon APFS (`cp -c -R`) + `rsync -a --delete` |
|---|---|---|
| Instantánea | **0,04 s** (76 KB) | 3,25 s (clon de todo, incluido `node_modules`) |
| Restaurar | **0,02 s** | 1,67 s |
| Byte a byte | Sí, todo lo no ignorado | Sí, también lo ignorado |
| Índice, HEAD, ramas, `status` | Iguales (el índice se compara por **contenido**: `git ls-files -s`; los bytes cambian porque `git status` refresca marcas de fecha) | Iguales |
| Límite | Lo **ignorado** (`node_modules`, `.env`) no se captura | `rsync --delete` borra: peligroso si falla |

**Cómo se restaura con A:** `git restore --source=<commit> --worktree -- .` (no toca índice ni ramas); borrar **solo** los archivos sin seguir que no estaban en la lista de la instantánea; recopiar los sin seguir que cambiaron; devolver el índice guardado. Notas: si el árbol está limpio, `git stash create` devuelve vacío → usar `HEAD`; poner un tope a lo sin seguir (propuesta: 200 MB; si lo supera, no se delega: falla cerrado). **Sin probar en Fingest real** (contiene trabajo de Diego): se hará con él mirando, en el canario de WP1.5a.

## 2. Sandbox que tolera Vite y Docker — decisión: **servidor sí; socket de Docker cerrado; Docker por tarjeta**

Configuración (`--settings`): `sandbox.enabled:true`, `allowUnsandboxedCommands:false`, `failIfUnavailable:true`, `filesystem.denyRead:[…]`, **`network.allowLocalBinding:true`**.

| Prueba | Resultado |
|---|---|
| Servidor de desarrollo (`node server.js`, `curl 127.0.0.1:5199`) | Sin `allowLocalBinding`: **no escucha**. Con él: **funciona** (aviso inofensivo `nice(5) failed`) |
| Escribir la caché de Vite (`node_modules/.vite`) dentro del proyecto | Funciona |
| `docker ps` | **Bloqueado** (no llega al socket). `excludedCommands:["docker"]` **no** lo arregló en esta versión |
| `docker ps` con `network.allowUnixSockets:["~/.docker/run/docker.sock"]` | Funciona. **Pero el socket de Docker equivale a administrador del Mac** (`docker run -v /:/host`): un filtro por texto en el hook no basta |
| `cat` de una ruta en `denyRead` | *Operation not permitted* |
| Hook `PreToolUse` que **bloquea** (`permissionDecision:"deny"`) | **Funciona**: el comando no se ejecuta y Claude ve el motivo. Cierra el punto abierto del preflight 4 |

**Decisión:** socket de Docker **cerrado** por defecto. Si Claude necesita Docker, aparece una tarjeta de nivel 2 con el comando exacto y **Jarvis** lo ejecuta fuera del sandbox tras el clic (WP1.5b). Alternativa solo para lectura (`docker ps/logs`) con el socket abierto y lista blanca en el hook: se descarta por defecto (evadible).
**Hallazgo de coste:** `--setting-sources project` **no** apaga los hooks que vienen de *plugins* (GateGuard siguió activo): 0,16 USD frente a 0,05–0,07 cuando no se activó. Opción a decidir con Diego en WP1.5a: pasar `ECC_GATEGUARD=off` en el entorno del proceso `claude` que lanza Jarvis (su propio motor de políticas lo sustituye).

## 3. Canal hook → app — decisión: **archivo JSONL de solo inserción + archivos de respuesta**

- Escritura concurrente (20 procesos × 300 líneas de ~400 B con `O_APPEND`): **6.000 de 6.000 líneas íntegras**, 0 corruptas, 0,02 s.
- Petición/respuesta (el hook escribe `{"req":…}` y espera `resp/<id>.json`; la app sondea cada 20 ms): **p50 25 ms · p90 30 ms · máx 31 ms** en 30 pruebas.
- Frente a un socket: el archivo **sigue registrando aunque la app esté cerrada**, no exige un oyente vivo y la bitácora nace gratis; el socket solo gana latencia. **Reglas:** el hook decide solo, leyendo una política (archivo escrito por Jarvis) y, si hace falta una tarjeta, espera la respuesta con **tiempo límite y deniega por defecto**; la app sondea o usa kqueue/FSEvents.

## Qué falta
Probar la instantánea en Fingest real y el canario completo (WP1.5a); decidir `ECC_GATEGUARD=off` con Diego; confirmar el nombre exacto de los ajustes en cada actualización de Claude Code (el canario corre en cada una).
