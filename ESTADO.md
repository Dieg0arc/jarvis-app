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
| Pruebas automáticas (108) | `./tools/test.sh` |
| Prueba de escritura | `JARVIS_SELFTEST=1 .build/debug/Jarvis` |
| Prueba de comprensión (20 frases, usa el modelo) | `JARVIS_SELFTEST=chat .build/debug/Jarvis` |
| Generar/revisar el audio de las frases de Ultron (única vez que usa internet) | `JARVIS_SELFTEST=frases .build/debug/Jarvis` |
| Dibujar las pantallas a PNG sin ventana (sirve con la pantalla bloqueada) | `JARVIS_SELFTEST=ui JARVIS_UI_OUT=/carpeta .build/debug/Jarvis` |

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

## Voz y lógica de Ultron (rama `ultron-voz`, sin fusionar a `main` todavía)
**Decisión de Diego (15-nov-2026):** Jarvis habla con la voz REAL de Ultron (Álvaro, `es-ES-AlvaroNeural`) para TODO, incluido lo que
lleva sus tareas y su agenda. Eso significa que ese **texto viaja a Microsoft** (`edge-tts`, servicio no oficial). El clon local
sonaba «feo» y distinto. Se le advirtió dos veces y lo pidió sin reservas.
- **Interruptor de privacidad:** escribir `local` en `~/Projects/openjarvis-local/voice/voz.txt` → todo se queda en el Mac (voz
  clon de Álvaro, XTTS). Sin internet o si el servicio falla, cae solo a la voz local ~90 s (aviso en pantalla) y reintenta.
- Las 19 frases fijas son el audio real de Álvaro guardado (`voice/ultron/`): suenan sin internet. Si se cambia un texto de
  `Sources/JarvisCore/Voz/Phrases.swift`: `JARVIS_SELFTEST=frases` genera solo lo que falte (`voice/frases.txt`: `original`|`clon`).
- La voz local (XTTS, ~3,4 GB) ya NO arranca al abrir la app: solo de respaldo. Con `local` sí.
- Piper (voz aguda) solo si XTTS no está instalado; queda anotado como `voz-piper-RESPALDO` en `latency.log`.

**Lógica (era «muy boba»: no contaba el día ni preguntaba qué hacer) — todo calculado por código con datos reales, probado:**
- **Al abrir la app por primera vez en el día, Jarvis te habla solo:** saludo + el día contado (tareas vencidas y de hoy con
  horas, agenda restante, mayor hueco libre; `DayBrief.spoken`) + «¿quiere su playlist?» + «**¿Con qué comenzamos hoy? Le sugiero X:
  motivo…**; también puedo abrir su trabajo o sus páginas, o dígame qué quiere hacer». Responde en voz (micrófono encendido) o escribiendo.
- Qué contesta: «sí/esa» → empieza con la sugerida y queda como «la tarea de ahora» (a ella se refiere «ya terminé»); «trabajo» →
  Meet; «páginas» → Webture + GitHub; una frase libre («quiero avanzar el proyecto de inglés») → la entiende el chat normal
  (órdenes con tarjeta y clic, o charla); «no/nada» → se queda a la orden. «No más por hoy» corta en cualquier paso.
- **«Jarvis, ¿estás ahí?»** abre la misma rutina con el estilo de Ultron («¿Comenzamos?»).
- **Preguntas directas sin modelo** (`QuickAnswers`): hora, día, tarea más urgente / con qué empiezo, vencidas, cuántas tareas,
  reuniones, cuándo está libre. Contestan al instante y sin inventar; funcionan aunque el modelo esté apagado.
- El modelo recibe carácter de mayordomo proactivo («señor», cierra con una pregunta corta) y más contexto (resumen y huecos).
- Bug encontrado con datos reales: las tareas con fecha futura se ignoraban («tiene el día libre» con 6 pendientes). Arreglado.
- Por voz, contesta al instante con una frase guardada mientras el modelo piensa. Orbe: azul/ámbar al pensar/late con el volumen.
- Ultron (`~/jarvis`) NO corre ni se enciende solo. No correr los dos a la vez: se pelearían por el micrófono.

## Cómo decide Jarvis qué hacer con lo que dices (16-nov-2026)
Antes decidía el modelo y casi todo salía «orden»; como solo conocía crear/completar/editar tareas, «reproduce mi playlist» acababa como
«Crear tarea: Reproducir playlist» y se inventaba fechas. Ahora decide el **`Router`** (reglas en código, `Sources/JarvisCore/Ordenes/Router.swift`):
rutina en marcha → borrar (se rechaza) → resumen → respuestas directas (`QuickAnswers`) → Router:
- **«Ya lo hago»** (`ultron`): «reproduce/pon mi playlist», «pon música» → Spotify; «ejecuta universidad» → Moodle + Q10 + GitHub (`RoutineLink.university`); «abre moodle / q10 / github» por separado. **«Trabajo» (Meet) y «páginas» (Webture) se QUITARON el 16-nov a pedido de Diego.** Sin tarjeta, solo destinos de `routine.json`.
- **«No puedo hacer eso»** (`cantDo`): abrir otras apps, enviar correos, buscar, pausar música, subir volumen… Lo dice claro y recuerda qué sí puede.
- **Crear tarea SOLO si lo pides explícito:** «crea/anota/apunta/agrega/registra…», «recuérdame…», «tengo esto pendiente: …». Sin nombre → pregunta «¿Cómo se llama la tarea?». «Tengo que llamar al banco» → pregunta «¿Lo anoto como tarea?». Siempre con tarjeta y clic. La fecha/prioridad/notas solo si las dijiste (el modelo las inventaba).
- **Completar/editar** («ya terminé…», «marca…», «cambia…»): tarjeta con clic; una orden de editar nunca acaba creando.
- **Cortesía** (`SmallTalk`): hola, cómo estás, gracias, adiós, quién eres, qué puedes hacer: las contesta el código al instante; si hay algo vencido o para hoy, lo dice en UNA línea («Por cierto, tiene una tarea vencida…»). No vuelca tus tareas.
- **Control:** «cállate/silencio» (deja de hablar), «apaga el micrófono / deja de escucharme».
- **Todo lo demás:** conversación con el modelo (chistes, explicaciones, consejos). Solo se le cuentan tus tareas si la frase habla de tu día. Nunca JSON crudo.
Pendiente de que Diego confirme (se aplicó la recomendación): «campañas web» = páginas; «tengo que…» pregunta; música solo reproducir la playlist (sin pausar/siguiente/volumen); control de voz incluido.
Herramientas: `JARVIS_SELFTEST=sonda` (por qué camino decide cada frase; solo lectura), `JARVIS_SIN_ABRIR=1 JARVIS_SELFTEST=conversacion` (la conversación completa por el mismo `sendMessage` de la ventana, sin abrir nada ni escribir).
Código muerto por limpiar: `RouterPrompt` (el modelo ya no clasifica), `Intent.isCommand` solo lo usan `QuickAnswers` y pruebas.

**Pruebas:** `./tools/test.sh` (128), `JARVIS_SELFTEST=voz` (AUDIO REAL: frases, Álvaro, respaldo sin internet con `JARVIS_SIN_INTERNET=1`,
la rutina completa con tus datos), `JARVIS_SELFTEST=dia` (muestra lo que te diría ahora, solo lectura), `frases`, `ui`.
**Sin verificar (necesita a Diego):** (1) **permiso de dictado pendiente** (estado 0): concederlo con la pantalla desbloqueada,
`JARVIS_VOZ_PEDIR_PERMISO=1 JARVIS_SELFTEST=voz` abriendo la app con `open -n` (desde la terminal macOS la cierra); (2) que le
entienda por micrófono; (3) permiso de Automatización de Spotify y que Brave abra los enlaces; (4) la lista de Tareas dibujada;
(5) cómo suena de verdad. Ojo: la app va firmada «ad-hoc»: cada reinstalación puede volver a pedir permisos.
**Para probarla:** `git switch ultron-voz && ./build.sh && ./install.sh` (reemplaza la app instalada; cerrarla antes).

## Libreta personal: cobros, universidad y gimnasio (16-nov-2026)
Datos en **`~/Projects/openjarvis-local/vida.json`** (chmod 600, ignorado por git; solo se LEE). Lógica pura en `Sources/JarvisCore/Vida/LifeBook.swift`
y respuestas en `Charla/LifeAnswers.swift`; lado app en `Datos/VidaConfig.swift` y `Cerebro/AppModel+Vida.swift`. Todo va por CHAT, nunca en voz.
- **Cobros:** la primera vez que abres Jarvis cada día avisa de lo que se cobra **hoy** y **dentro de 2 días** («Deje saldo en la tarjeta»). «¿Qué suscripciones tengo / cuándo las pago?» → lista con total. Las suscripciones ya NO cuentan como tareas (`TaskStore` las descarta por nombre: «Crunchy» = Crunchyroll); en Recordatorios no se toca nada. «Compras» es una ETIQUETA dentro de Personal, no una lista.
- **Universidad:** «jarvis ejecuta universidad» (también «abre la universidad / moodle / q10», «empecé mi clase de…») abre Moodle, Q10 y GitHub (`routine.json`: claves `moodle`, `q10`, `github`). Además, cada minuto Jarvis mira si estás en clase (desde 10 min antes): lo dice por chat y abre Moodle, Q10 y GitHub UNA vez por clase. Se apaga con `"universidad_automatica": false`.
- **Preguntas:** «qué materias tengo hoy/mañana/el miércoles/esta semana», «qué me toca en el gym».
- Al abrir (1 vez al día) también escribe en el chat tus clases y gimnasio de hoy.
- Prueba: `JARVIS_FAKE_NOW="17:45" JARVIS_SIN_ABRIR=1 JARVIS_SELFTEST=conversacion` (un lunes) → pasó TODO BIEN.
- Pendiente: saludo diario con algo de IA/gimnasio, recordatorios del carro (Tracker 2014), enfoque en proyectos. La rutina de voz ahora pregunta «¿con qué comenzamos hoy?» y ofrece la universidad (ya no «trabajo o páginas»). Instalada en ~/Applications (16-nov, rama ultron-voz, sin commit).

### El calendario manda para clases y gimnasio (16-nov-2026)
Decisión de Diego: **solo las materias que él nombró son clases** (lista `materias` en vida.json: Gestión de Proyectos de Software, Inglés, Electiva I, Electiva II, Ética, Investigación disciplinar); lo demás del calendario (Gym…, Desconexión) son actividades. `LifeBook.withCalendar` reemplaza clases/gimnasio de vida.json por los eventos de los próximos 7 días del Calendario del Mac (`CalendarStore.week`); si el calendario no trae nada o no hay permiso, se usa vida.json. «Gym…» = gimnasio. Cada minuto recarga el calendario para ver enseguida una clase nueva o movida. Prueba: `JARVIS_FAKE_NOW="12:45" JARVIS_SIN_ABRIR=1 JARVIS_SELFTEST=conversacion`. 134 pruebas.

### Permisos que no se vuelven a pedir: firma fija (16-nov-2026)
Causa: la app iba firmada «ad-hoc», cuya identidad es el hash del binario (`cdhash`) y cambia en CADA compilación; macOS la tomaba por otra app y repetía todos los permisos (calendario, recordatorios, micrófono, dictado, automatización).
Arreglo: certificado local **«Jarvis Local»** en el llavero de inicio de sesión (creado con `tools/crear-firma.sh`, solo vale en este Mac). `build.sh` e `install.sh` firman con él si existe (si no, caen a ad-hoc). Ahora la identidad es `identifier "local.jarvis.app" and certificate leaf = H"af7e1096…"`, estable entre compilaciones.
La PRIMERA instalación con este certificado pide los permisos una última vez; las siguientes no. Si se pierde el certificado (llavero borrado), correr `./tools/crear-firma.sh` y conceder permisos una vez más.

### Novedades de IA y de gym (16-nov-2026)
Pedido de Diego: que NO sea automático; después del saludo Jarvis pregunta «Señor, ¿quiere que le diga las novedades de IA o del gym?» y él responde IA / gym / no. En la rutina de voz va entre la playlist y «¿con qué comenzamos hoy?» (paso `askNews`). También por chat o voz: «novedades de IA», «noticias del gym», «qué hay de nuevo en IA» (Route `.news`).
Núcleo: `JarvisCore/Charla/News.swift` (entender, leer RSS/Atom, elegir los 3 más recientes de 7 días, texto). App: `Datos/NewsService.swift` (descarga, lista cerrada https, caché 30 min) y `Cerebro/AppModel+Novedades.swift`.
Se leen TITULARES tal cual (sin pedirle al modelo que resuma: se inventaría cosas). Fuentes en español: IA = Xataka y Genbeta; gym = Vitónica (prefiere «entrenamiento») y Mundo Entrenamiento. Solo se piden las páginas (GET, sin datos tuyos). Sin internet dice que no pudo. `JARVIS_SIN_INTERNET=1` lo simula. 149 pruebas; la conversación real con internet pasó TODO BIEN.
Pendiente: carro y enfoque en proyectos (faltan datos de Diego).
Ajuste (16-nov): «ella», «eia» e «i a» se entienden como IA (así se dicta); «dime una noticia del día» sin tema → Jarvis pregunta «¿IA o del gym?» (`Route.newsAsk`, `awaitingNewsKind`) y toma la siguiente respuesta. 150 pruebas.
Ajuste (16-nov): Jarvis PREGUNTA SOLO «¿quiere las novedades de IA o del gym?» cada vez que abres la app (por chat; `offerNews`, `awaitingNewsKind`); la primera vez del día con voz lo hace la rutina hablada. Responde «IA», «gym», «no» (→ «Entendido, señor.») o «sí» (→ «¿de IA o del gym?»).

### Orden de la rutina hablada (16-nov-2026, a pedido de Diego)
Al abrir Jarvis NO habla solo (puede estar en una reunión): solo escribe tu día y tareas en el chat (+ clases/gimnasio/cobros). La rutina hablada arranca cuando TÚ tocas el cerebro (primera vez desde que abriste la app; `startSpokenDayWhenListening`, `spokenDayDone`): saludo → tu día y tareas → playlist → «¿con qué comenzamos? Le sugiero X» (sí → te ayuda con eso y termina). Solo si dices «no» o no contestas: «¿quiere las novedades de IA o del gym?» (IA / gym / no). Se quitó la pregunta de novedades del chat al abrir. «Dime una noticia…» por chat sigue funcionando. 151 pruebas.
