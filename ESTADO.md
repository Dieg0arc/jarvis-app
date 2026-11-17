# Jarvis · hoja de estado

Última actualización: 16 de noviembre de 2026 (mañana). **Léela primero si abres un chat nuevo.**

## Estado de un vistazo (16-nov-2026)
- **Dónde está todo:** app en `~/Projects/jarvis-app` (rama **`main`**, respaldada en el repo **privado** `Dieg0arc/jarvis-app` en GitHub; antes `ultron-voz`, ya fusionada). Datos y voz en `~/Projects/openjarvis-local` (otro repo, respaldado en el privado `Dieg0arc/jarvis-local`; lo privado de Diego —`vida.json`, `routine.json`, `data/`, `vault/`, `voice/`— sigue fuera de git y NO se sube). Instalada en `~/Applications/Jarvis.app`, firmada con el certificado local **«Jarvis Local»** (así macOS no repite permisos).
- **Qué hace hoy:** tareas con tarjeta de confirmación (Recordatorios), agenda/calendario, charla con modelo local (Ollama `qwen3.5:4b-q4_K_M`), voz de Ultron (Álvaro), rutina hablada, **libreta personal** (cobros de suscripciones con aviso hoy y 2 días antes, clases y gimnasio leídos del CALENDARIO, solo las materias de la lista cuentan como clase), **universidad** («ejecuta universidad» y apertura automática al detectar clase → Moodle + Q10 + GitHub), **novedades de IA y gym** (titulares reales de páginas públicas en español).
- **Cómo se comporta al abrir:** NO habla solo (Diego puede estar en reunión): escribe en el chat su día, tareas, cobros próximos, clases y gimnasio de hoy. La rutina hablada arranca cuando ÉL toca el cerebro: saludo → día y tareas → playlist → «¿con qué comenzamos? Le sugiero X» → si dice «no» o no contesta: «¿quiere las novedades de IA o del gym?».
- **Archivos privados (fuera de git, chmod 600):** `openjarvis-local/vida.json` (cobros, materias, clases, gimnasio), `routine.json` (enlaces: spotify, github, moodle, q10, browser), `data/`, `vault/`, `voice/`.
- **Pruebas:** `./tools/test.sh` (151 pasan) y `JARVIS_SELFTEST=conversacion JARVIS_SIN_ABRIR=1 .build/debug/Jarvis` (conversación real, con internet y el modelo; pasa TODO BIEN).
- **Cómo trabajar con Diego:** habla español, de «tú»; corto, sin tecnicismos, analogía simple primero; **hazle preguntas y espera su respuesta antes de construir algo nuevo**; no cerrar su Jarvis con `pkill -f` (solo por PID exacto o `./install.sh`); nunca borrar tareas; datos personales son privados; commit solo cuando él lo pide («guarda todo»). Un hook (GateGuard) exige exponer hechos antes de crear/editar archivos y antes de comandos destructivos.
- **Qué sigue:** ver la sección «Pendiente» más abajo.

## Qué es
App nativa de Mac (SwiftUI) que hace de asistente personal: módulos Inicio, Tareas, Agenda y Charla, con voz.
Todo corre en tu Mac y es gratis. Las tareas viven en la app **Recordatorios**; el modelo de lenguaje es **Ollama** (`qwen3.5:4b-q4_K_M`).

## Cómo está armado
Piensa en una casa: cada cuarto tiene una función, y hay **una pared gruesa** que separa el cuarto de la lógica del resto.

```
Package.swift
├─ Sources/JarvisCore/      ← LA PARED: lógica pura, solo conoce Foundation (sin pantallas, voz ni Recordatorios)
│   ├─ Modelos/             tarea, propuesta, mensaje, evento
│   ├─ Ordenes/             entender órdenes: Router (decide qué hacer), Intent, DayWords, ListChoice, ActionParser, Prompts, TaskParser
│   ├─ Resumen/             resumen del día y huecos libres
│   ├─ Charla/              ChatPrompt, QuickAnswers, SmallTalk, LifeAnswers (cobros/clases/gym), News (novedades IA/gym)
│   ├─ Vida/                LifeBook: cobros, clases, gimnasio, «el calendario manda»
│   ├─ Voz/                 MorningRoutine (guion de la rutina hablada) y Phrases (frases fijas)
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
| Instalarla | `./install.sh` (la copia a `~/Applications`, firma con «Jarvis Local», **cierra y reabre Jarvis**) |
| Crear el certificado de firma (una vez) | `./tools/crear-firma.sh` |
| Conversación real de punta a punta (sin abrir nada) | `JARVIS_SELFTEST=conversacion JARVIS_SIN_ABRIR=1 .build/debug/Jarvis` (con `JARVIS_FAKE_NOW="17:45"` simula la hora) |
| Pruebas automáticas (151) | `./tools/test.sh` |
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

## Pendiente (por orden de importancia) — actualizado 16-nov-2026
**A. Lo que solo Diego puede comprobar**
1. Que macOS ya NO pida permisos al reabrir (firma fija); la primera vez con el certificado nuevo los pide por última vez.
2. La apertura automática de clase EN VIVO: hoy lunes 16 tiene Electiva II a las 12:30 (debería avisar por chat y abrir Moodle, Q10 y GitHub desde las 12:20). Ojo: sus pruebas con eventos cayeron en otras semanas (30 y 23 de nov), no hoy.
3. La rutina hablada al tocar el cerebro (que le entienda por micrófono, cómo suena la voz de Ultron, el permiso de dictado = estado 0 pendiente), Spotify (permiso de Automatización) y que Brave abra los enlaces.
4. Ver la pantalla de Tareas dibujada con la app nueva.

**B. Lo que Diego pidió y falta construir (hacerle preguntas ANTES, una a la vez)**
1. **El carro** (Chevrolet Tracker LT 2014, ~160.000 km): recordar SOAT, tecnomecánica, impuesto, cambio de aceite. Faltan fechas de vencimiento, último cambio de aceite y kilometraje. Natural: otra sección de `vida.json` + `LifeBook` (como los cobros).
2. **Mantenerlo enfocado en sus proyectos** («a veces me pierdo»): faltan sus proyectos actuales y cómo quiere que lo ayude (¿pregunta a media mañana «¿en qué vas?»?).
3. Preguntas sueltas sin responder: ¿«Liderazgo Tecnológico» (lunes 12:30, en su calendario) es una materia? ¿El «16 de junio» es su cumpleaños o fin de semestre?

**C. Mejoras pequeñas posibles**
- Novedades de gym: Vitónica mezcla salud/alimentación; si molesta, filtrar solo «entrenamiento».
- A la 1 am saluda «Buenos días» (debería ser «Buenas noches» de 0:00 a 5:00).
- «¿Cuándo estoy libre?» solo busca entre 8:00 y 21:00 (a propósito).
- Si pasa mucho tiempo reabriendo Jarvis, la rutina hablada vuelve a preguntar por la playlist cada vez (una vez por apertura).

**D. Técnico**
- **Respaldo:** no hay remoto; proponer un repositorio PRIVADO en su GitHub (los commits son solo locales).
- Limpiar código muerto: `RouterPrompt`, uso de `Intent.isCommand`. (`ultron-voz` ya se pasó a `main` el 16-nov-2026.)
- Licencias antes de cobrar: XTTS (CPML, solo no comercial) y edge-tts (no oficial). Ultron (`~/jarvis`) no corre ni se enciende solo; NO correr ambos (pelean por el micrófono).
- Archivos aún grandes: `OrbView`, `AgendaPanel`, `ChatTest`, `JarvisClient`.
- Decisiones aplicadas por recomendación, sin confirmar: «tengo que…» pregunta si anotarlo; música solo reproducir la playlist; control de voz («cállate», «apaga el micrófono») incluido.

**Resuelto (referencia):** memoria del modelo (cambio a `qwen3.5:4b-q4_K_M`, 3,2 GB; el anterior sigue instalado; para volver: `default_model` en `openjarvis-local/data/config.toml`, `Config.defaultModel` y `docker restart jarvis-local-jarvis-1`). Docker NO era el problema.

## Voz y lógica de Ultron (hecha en la rama `ultron-voz`, ya fusionada a `main`)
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
**Para probarla:** `git switch main && ./build.sh && ./install.sh` (reemplaza la app instalada; cerrarla antes).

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

### Voz · Fase 1: conversación fluida (16-nov-2026)
Pedido de Diego: que no tenga que decir «Jarvis» en cada frase y que lo entienda mejor. Lógica pura en `JarvisCore/Voz/Wake.swift` (con `Tests/JarvisCoreTests/WakeTests.swift`, 158 pruebas en total); `VoiceService+PalabraJarvis.swift` solo reenvía.
- **Modo conversación:** después de una orden por voz Jarvis queda atento (`Wake.thinkingGrace` 30 s mientras piensa; al terminar de hablar se renueva `Wake.conversationWindow` 20 s). Dentro de esa ventana no hace falta decir «Jarvis». Se cierra sola por silencio o con «eso es todo», «nada más», «ya está»…
- **«Jarvis» al inicio O al final** de la frase («voy a trabajar en Fingest, Jarvis»). En medio de una frase no cuenta.
- **Menos espera:** termina tu frase con 1,5 s de silencio (antes 2,0) o 3,5 s sin palabras nuevas con ruido de fondo (antes 4,0).
- **Sin verificar con la voz real** (necesita a Diego y el micrófono): que la ventana de 20 s se sienta bien, que no cierre frases a medias con 1,5 s, y que un ruido suelto dentro de la ventana no mande órdenes raras.
- **Falta (Fase 1):** poder interrumpirlo mientras habla (cancelación de eco de macOS; toca la entrada de audio, hay que probarlo con Diego). **Fases siguientes:** vocabulario propio + medir el dictado con frases de Diego (2), arranque al iniciar sesión y modo reunión (3), y el gestor de proyectos que se enseña hablando.

### Gestor de proyectos que se enseña hablando · paso 1: enlaces (16-nov-2026)
Pedido de Diego: que NADIE edite una lista; él le cuenta a Jarvis «tengo este proyecto, estos son los links» y desde entonces «voy a trabajar en X» abre esos links. Sirve también para materias («Investigación» → su documento).
- **Cómo se le enseña (por CHAT, porque un enlace no se dicta):** «tengo un proyecto que se llama Fingest, estos son los links: https://… https://…» → Jarvis responde «¿Guardo el proyecto «Fingest» con 2 enlaces? Dígame sí o no» → «sí» lo guarda. También «agrega este link a Fingest https://…» y «en la materia Investigación abre este documento https://…». Nada se guarda sin tu «sí».
- **Cómo se usa:** «voy a trabajar en Fingest», «abre Fingest», «empecemos con Fingest» (también por voz, aunque el dictado escriba «fin gest» o «finguest») → abre los enlaces en el navegador de `routine.json` (Brave). Si no conoce el nombre, ofrece que se lo enseñes. «Anota hacer el documento de Fingest» sigue creando una TAREA (el Router mira primero «enseñar», luego «crear tarea», luego «abrir»).
- **Dónde vive:** `~/Projects/openjarvis-local/proyectos.json` (permiso 600, en `.gitignore`: NO sube a GitHub). Esquema: `{"proyectos":[{"nombre","alias","enlaces"}]}`. Máx. 50 proyectos y 12 enlaces por proyecto. Jarvis solo CREA proyectos o SUMA enlaces; nunca borra ni reemplaza (para quitar algo, se edita el archivo a mano). Si el archivo está mal escrito, NO lo sobrescribe y avisa.
- **Seguridad:** solo enlaces **https** (sin credenciales ni espacios); el nombre solo letras, números, espacios y `._-`; nada de lo dicho se ejecuta como comando.
- **Código:** `JarvisCore/Vida/Proyectos.swift` (`ProjectBook`, `ProjectTalk`; pruebas en `ProyectosTests.swift`, 174 en total), `Router` (rutas `.teachProject/.openProject/.askProject`), app: `Datos/ProyectosConfig.swift`, `Cerebro/AppModel+Proyectos.swift`, `RoutineConfig.openLinks`.
- **Sin verificar con Diego:** el flujo real de punta a punta (enseñar → «sí» → abrir) y que el dictado entienda los nombres; hasta ahora solo hay pruebas automáticas.

### Gestor de proyectos · paso 2: carpetas, Warp, archivos y servidor local (16-nov-2026)
Pedido de Diego (su proyecto real **Fingest**): «voy a trabajar en Fingest» debe abrir sus repos, Warp con Claude Code en el front, los servidores y su página local, el PDF de la guía, y después ofrecer la playlist y las novedades de IA (en clase, nada de música).
- **Cómo se le enseña (chat, pegando rutas):** un mensaje como «tengo un proyecto que se llama Fingest / mi front: /Users/…/frontend_fingest / mi back: /Users/…/softure_fingest / http://localhost:5173/ / este archivo es todo sobre el proyecto: /Users/…/guia.pdf». Una ruta por línea (valen los espacios del nombre); la palabra que la precede («mi front:», «mi back:») le da la etiqueta. Jarvis mira el disco: carpeta → terminal; PDF/documento → archivo; lo que no existe se avisa («No encontré: …») y NO se guarda. Pregunta «¿Guardo el proyecto «Fingest» con 3 terminales (front, front servidor, back servidor), 1 archivo y la dirección localhost:5173?» y guarda con «sí».
- **Qué abre «voy a trabajar en Fingest»:** (1) enlaces https en Brave; (2) **una pestaña de Warp por terminal** con su carpeta y comandos: en el **front** `claude` (Claude Code) + otra pestaña con `npm run dev`; en las demás carpetas `npm run dev` (si su `package.json` tiene script «dev»; si no, solo la carpeta); (3) los archivos con su app (PDF → Vista Previa); (4) la dirección local: **espera a que el servidor responda** (hasta 90 s) y entonces la abre en Brave, avisando por chat. (5) Al final pregunta «¿Quiere que ponga su playlist?» → sí/no → «¿novedades de IA?» → sí/no. **En clase no hace esas preguntas** (usa `currentClass`).
- **Cómo habla con Warp (verificado en el Mac de Diego, Warp 0.2026.11):** Jarvis escribe `~/.warp/tab_configs/jarvis_<proyecto>_<terminal>.toml` (mismo formato de sus «Tab Configs»: `name`, `[[panes]]` con `directory` y `commands`) y lanza `warp://tab_config/<nombre>`; Warp ejecuta los comandos. Los archivos `jarvis_*.toml` los crea Jarvis (se pueden borrar sin riesgo).
- **Seguridad:** comandos SOLO de la lista cerrada `ProjectBook.allowedCommands` (`claude`, `npm run dev`, `npm start`, `pnpm dev`, `yarn dev`, `bun dev`); carpetas y archivos tienen que existir DENTRO de la carpeta personal (se re-comprueba al abrir); archivos solo documentos/imágenes (nunca programas ni scripts); rutas sin `..`, comillas ni barras invertidas; la dirección local solo `localhost`/`127.0.0.1`; los `.env` de los proyectos NO se leen. Una respuesta «sí/no» cuenta solo si tiene ≤ 4 palabras (así «vamos a trabajar en X» no se confunde con un «sí»: bug que encontró la prueba de punta a punta).
- **proyectos.json** ahora puede traer `terminales` (`nombre`, `carpeta`, `comandos`), `archivos` y `local`; los archivos viejos (solo enlaces) siguen cargando.
- **Código:** `JarvisCore/Vida/Proyectos.swift` (+ `ProyectosTests.swift`, 182 pruebas en total, incluida la copia exacta del mensaje de Diego); app: `Datos/EntornoProyecto.swift` (`ProjectLauncher`: inspeccionar rutas, Tab Config de Warp, abrir archivos, esperar al servidor), `Cerebro/AppModel+Proyectos.swift` (enseñar, abrir, playlist/novedades). Autoprueba de punta a punta: `JARVIS_SELFTEST=proyectos JARVIS_SIN_ABRIR=1 JARVIS_PROYECTOS_DIR=<carpeta vacía> .build/debug/Jarvis` (carpetas de mentira dentro de ~, se borran; 23 comprobaciones, TODO BIEN).
- **Sin verificar con Diego en vivo:** que `claude`/`npm run dev` arranquen bien en SUS carpetas reales, que Brave abra `localhost:5173` tras esperar, y el flujo hablado (dictado de «Fingest», ventana de conversación). Tampoco la rama «en clase no pregunta» (se probó el cálculo de clase en pruebas anteriores, no esta frase).
- **Ideas pendientes:** que el back también abra Claude Code si él lo pide; cambiar de rama de git al abrir (hoy el back está en `feature/modulo-d-por-instrumento`); olvidar un proyecto o quitarle algo hablando (hoy se edita `proyectos.json`); pegar enlaces `http://` normales.

## Jarvis es el jefe de Claude Code (16-nov-2026, tarde)
Lo que Diego pidió: «si te pido edita tal cosa espero que lo edites, si te pido haz un testing espero que lo hagas»; él solo habla con Jarvis, Jarvis le encarga el trabajo a Claude Code, le cuenta el resultado y Diego aprueba o niega.
- **Cómo funciona:** «dile a Claude que haga un testeo del módulo CDT» (o «necesito que Claude revise…») → `Router` ruta `.tellClaude` → `AppModel+Claude.swift` → `ClaudeRunner` corre `claude -p --output-format json` en segundo plano **sin shell** (la instrucción es UN argumento tras `--`, entrada vacía) en la carpeta del front del proyecto (+ `--add-dir` de las demás carpetas del proyecto). Al terminar Jarvis cuenta el resultado en el chat (y por voz si el micrófono está encendido o se lo pidió hablando) y queda esperando: «sí/no» o cualquier frase de conversación se le pasa a la **misma conversación** (`--resume <uuid>`, se retoma si es de hace menos de 3 h). Una pregunta que Jarvis sabe contestar («qué hora es») NO se le manda a Claude. Extras: «¿cómo va Claude?», «cancela a Claude». Si no nombra proyecto usa el último abierto (`UserDefaults lastProject`) o el único que haya.
- **Seguridad (comprobada en vivo en el Mac de Diego):** `ClaudeCode.arguments` usa `--permission-mode default` con herramientas permitidas (`Read, Grep, Glob, Edit, Write` y `Bash(npm test|npm run test|npm run build|npm run lint|npx vitest|git status|git diff|git log)`) y **bloqueadas** (`rm, rmdir, sudo, git push|commit|reset|checkout|clean|rebase|stash`), tope `--max-budget-usd 3` y 25 min. **NO usar `acceptEdits`**: se probó y deja a Claude ejecutar `rm -rf` dentro de la carpeta (y Fingest tiene miles de líneas sin guardar en git). El UUID de sesión se valida; las carpetas deben existir dentro de ~. Lo que se le niega se cuenta en el chat («le negué usar: Bash»).
- **Contención interina (WP0.1b, 17-nov-2026):** la «autorización» fue ELIMINADA. Claude Code siempre corre con la lista segura (sin `Bash` libre; `ClaudeCode.arguments` ya no tiene `approved`). «Sí, autorizo» solo explica que ya no existe. Un encargo NUEVO se rechaza si alguna carpeta del proyecto tiene cambios sin guardar (`git status --porcelain` no vacío; no-repo = pasa; git que falla o tarda >10 s = rechaza). Las respuestas dentro de una conversación ya abierta no se revisan (los cambios son los de Claude). Pruebas: `nuncaBashAbierto`, `arbolSucio` y la autoprueba `proyectos`. Se retira cuando cierre WP1.5b (escalada por tarjeta + sandbox). Autoprueba `conversacion`: falla 1 comprobación («tarea más urgente», `tareas: 0` al arrancar) igual que antes del cambio; es del entorno (no lee Recordatorios en ese modo).
- **Arranque automático (16-nov, 18:55):** activado con `./install.sh --login-item` → `~/Library/LaunchAgents/local.jarvis.app.plist` (abre `~/Applications/Jarvis.app` al iniciar sesión; se quita con `./uninstall.sh`). Diego apagó el Mac justo después para comprobar que Jarvis abre solo al encender. Ojo: un `./install.sh` sin `--login-item` NO quita el plist, pero tampoco lo reescribe.
- **Hooks y costo:** los hooks globales de Diego (GateGuard) también se cargan en el `claude -p` de Jarvis: Claude gasta un par de turnos exponiendo hechos antes de editar. Cada encargo cuesta ~0,15–0,5 USD (el contexto base de Diego es grande); no se puede usar `--bare` porque no lee el login/llavero.
- **Código:** `JarvisCore/Vida/ClaudeCode.swift` (argumentos, prompts, lectura del JSON, textos; pura), `Jarvis/Datos/ClaudeRunner.swift` (Process, sesiones, parar), `Jarvis/Cerebro/AppModel+Claude.swift` (encargo, respuesta, estado, cancelar), `ProjectTalk.claudeOrder/asksClaudeStatus/wantsClaudeStopped` en `Proyectos.swift`. La versión anterior (abrir pestaña de Warp con Claude y la instrucción) se quitó.
- **Pruebas:** `ClaudeCodeTests` y la autoprueba `JARVIS_SELFTEST=proyectos` (simulada). **Corrida real una vez:** `JARVIS_CLAUDE_REAL=1 JARVIS_SELFTEST=proyectos JARVIS_SIN_ABRIR=1 JARVIS_PROYECTOS_DIR=<carpeta vacía> .build/debug/Jarvis` → Claude de verdad leyó un `package.json` de mentira y Jarvis lo contó (TODO BIEN); `--resume` confirmado (recuerda lo anterior, misma sesión).
- **Otras correcciones de ese día:** saludo «Buenas noches» de 0:00 a 4:59; el modelo ya no inventa que ejecuta cosas (límites en `ChatPrompt`; el Router contesta «eso no puedo» a «ejecuta/inicia/corre…» con algo que no conoce); «ejecuta/abre el proyecto X» con X desconocido ofrece aprenderlo; rutas pegadas en una línea → «mándemelas una por línea» (`.gluedPaths`); texto pegado con negritas markdown (`**Fingest**`) se entiende; las respuestas rápidas de agenda ya no interceptan órdenes de proyectos.
- **Sin verificar con Diego en vivo:** el flujo hablado completo (resultado leído en voz alta y «sí, haz eso» por micrófono), un encargo largo real sobre Fingest (CDT), y si macOS pide algún permiso para que Jarvis ejecute `claude`.
- **Ideas pendientes:** que Jarvis pueda pedirle a Claude que haga commit si Diego lo autoriza expresamente; mostrar el costo acumulado; elegir el modelo de Claude.

## WP0.2 · Preflight (16-nov-2026)
Resultado completo en `docs/gates/preflight.md`. Cumplen 1–5 y 8 (SDK 26.5, Swift 6.3.3, Ollama 0.40.16, `qwen3.5:4b` ejecuta herramientas 5/5, sandbox y hook de Claude Code funcionan en `-p`, GRDB 7.12.0 + FTS5, `phonon:40m-es` en Ollama). 6 cumple por análisis; 7 sin `es-CO` (sí `es-MX`/`es-US`); 9 parcial (40 s, sin presión de memoria; falta la prueba de 10 min con Fingest en WP0.7). Hallazgo: `--setting-sources project` baja el coste de un encargo a Claude a ≈ 0,07 USD.
