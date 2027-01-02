# Cambios

## 2.0.1

- **Corregido (ticket #1):** si googlevideo rechazaba con 403 todas las peticiones de un vídeo (por ejemplo tras varias búsquedas en la barra), el vídeo se cortaba y se quedaba sin audio hasta reabrirlo. Ahora, tras varios 403 seguidos, la app pide a YouTube URLs nuevas del mismo vídeo y calidad y sigue reproduciendo sin que hagas nada. Límite de 6 renovaciones cada 10 minutos, una como mínimo cada 15 s.

## 2.0.0

Reúne todo lo hecho desde la 1.2.1.

### Reproducción y rendimiento

- **Baja de calidad automática:** si mpv se queda sin datos 3 veces en un minuto, la app baja un escalón (1080 → 720 → 480 → 360), lo avisa con un mensaje y lo anota en el log. Solo vale para esa sesión: no sustituye a la calidad que hayas elegido. No cuenta la carga inicial, los saltos de posición ni las pausas.
- **Ventana minimizada:** se detiene la descodificación del vídeo (el audio sigue) y se reactiva al restaurar, para gastar menos CPU escuchando música.
- **Menos carga al descargar:** los trozos de vídeo se piden con el cliente HTTP de la app, que reutiliza la conexión, en lugar de lanzar un `curl` por cada megabyte. Si YouTube no responde a un trozo, ese trozo se pide con `curl` como antes. Medido en un portátil de 4 GB: el sistema baja de ~50 % a ~43 % de CPU y desaparecen ~1 proceso por segundo que el antivirus tenía que escanear. Prueba de 6 minutos: 128 MB, un único respaldo, cero reintentos.
- **Calidad «Automática» en el selector:** vuelve a la recomendada para el equipo sin tocar archivos; muestra la calidad que está usando.

### Uso, registro y mantenimiento

- **Atajos de teclado en toda la ventana:** espacio, J/L (±10 s), flechas (±2 s y volumen), M (silenciar), F (pantalla completa), N/P (siguiente y anterior). Antes solo respondían con el foco en el vídeo. No actúan mientras escribes en el buscador.
- **Reanudar donde lo dejaste:** se guarda el minuto de cada vídeo (`resume.json`, en local, hasta 200 vídeos) y al volver continúa ahí, con un aviso para empezar desde el principio. No se guarda lo que acaba de empezar ni lo que está a punto de acabar.
- **Cola de reproducción:** al elegir un vídeo de una lista, esa lista es la cola; al terminar sigue con el siguiente (opción en Configuración), con botones de anterior y siguiente en la barra inferior.
- **Registro más limpio:** cuatro avisos de mpv que salen en cada arranque sin consecuencias dejan de aparecer como errores o avisos.
- El login avisa de que, si tienes canales de marca, se elige el que se quiere usar en la página de Google.
- **Integración continua en GitHub** (análisis y tests en cada cambio).
- Opciones de línea de comandos para pruebas: `--no-resume`, `--proxy-curl`.
- Descartado tras medirlo: la descodificación sin copia de fotogramas no es posible con la gráfica probada (cae a software y gasta más CPU); la configuración actual ya es la mejor de las probadas.
- **Registro de cambios** dentro de la app: botón en «Acerca de».

## 1.2.1

- Diagnóstico de cortes de reproducción: el registro anota ahora cada petición que mpv hace al proxy local (rango, bytes, tiempo y cómo terminó), un resumen de tráfico cada 15 s (MB, procesos `curl`, reintentos), los saltos de posición y, en cada parada por falta de datos, la posición y hasta dónde había cargado. No se registran direcciones ni tokens.
- Calidad por defecto según el equipo: con 4 GB de RAM o menos, o pantalla de menos de 1080 px de alto, arranca en 720p (480p con 2,5 GB o menos); en el resto, 1080p. Se mide con FFI (`GlobalMemoryStatusEx`) y el alto de la pantalla principal, y queda en el log. En un portátil de 4 GB, 1080p usaba ~120–145 % de un núcleo y 720p ~80 %, y con la memoria agotada Windows paginaba a disco y la reproducción se cortaba. Si ya eliges una calidad a mano, se respeta siempre; quien tenía guardado 1080 sin haberlo elegido pasa a la automática.
- Opciones de línea de comandos para pruebas: `--height=` y, con `--mpv-log`, el registro detallado de mpv vuelve al log.

## 1.2.0

- Nuevo logotipo (una «C» abierta hacia el play) y nuevo icono de la aplicación y del instalador.
- Intro al abrir la app: logo y una frase hablada («ClearTube. You really enjoy YouTube.»). Se cierra con un clic o una tecla y se puede desactivar en Configuración.
- La app abre en Inicio cuando hay sesión iniciada.
- Botón del bicho → «Informar de un problema…»: ventana que explica qué se envía (vídeo en reproducción, versión, sistema y últimas líneas del registro sin direcciones ni tokens), con contacto opcional y botones Enviar / Cancelar. Enviar abre en el navegador el formulario de nuevo issue ya relleno; el registro completo queda en el portapapeles.
- La app recuerda entre ejecuciones el volumen, la calidad de vídeo elegida y la ventana (tamaño, posición y si estaba maximizada; si un monitor ya no está conectado, se centra).
- La voz de la intro pasa a ser de software libre (Piper con la voz LJSpeech, de dominio público).
- Corregido: algunas búsquedas fallaban («noticias», «música»…) por un error de lectura en la librería que se usaba; ahora la búsqueda es propia y tolerante, y muestra visitas y antigüedad.
- La pantalla completa del vídeo no se guarda como tamaño de ventana: la app nunca abre a pantalla completa.
- El instalador se comprueba antes de empaquetar (el ejecutable lleva ahora su versión real en las propiedades del archivo).
- Corregido el abridor de enlaces de Windows con direcciones que contienen `&`.

## 1.1.1

- Corregido: en la 1.1.0 algunos vídeos se quedaban sin audio o se cortaban («Can not open external file»). El proxy local pedía trozos de 4 MB y con el curl empaquetado googlevideo respondía 403 a casi todos; se vuelve a trozos de 1 MB (medido: 0 errores 403 frente a decenas con 4 MB).

## 1.1.0

- Corregido: los avatares de los canales no se cargaban (URLs sin `https:`), lo que inundaba el log de errores y bloqueaba la interfaz y el proxy local, y la reproducción fallaba.
- El desarrollador en Acerca de pasa a ser Miguel González Oreiro.
- Los nombres de pestañas de canal sin título se toman de la etiqueta de accesibilidad.
- Menos CPU: se prefiere H.264 (con aceleración por hardware) antes que VP9/AV1, que se decodificaban por CPU.
- El proxy local pide trozos de 4 MB (antes 1 MB) para reducir cortes.
- Un doble clic ya no lanza dos cargas simultáneas del mismo vídeo.
- Las imágenes que no se pueden cargar ya no generan excepciones.

## 1.0.3 — 2026-12-31

- **Suscripciones como árbol:** cada canal es un nodo que se despliega y carga
  sus vídeos al abrirlo (con «Cargar más» y reintento si falla). Arriba, «Todas
  las suscripciones» con las novedades.
- **Biblioteca:** los accesos directos (Historial, Ver más tarde, Listas de
  reproducción, Música, Películas y series, Pódcasts, Mis vídeos) salían sin
  nombre; ahora se muestran con su nombre y icono de carpeta y se abren.

## 1.0.2 — 2026-12-31

- Interfaz: las secciones (Buscar, Inicio, Suscripciones, Historial, Biblioteca)
  son ahora pestañas con icono en una sola fila, con la pestaña activa marcada.
  Sin sesión iniciada se muestra un aviso para iniciarla.
- Los canales se muestran con avatar redondo; si un elemento llega sin título se
  usa el nombre del canal en su lugar.
- Diagnóstico: los elementos de la biblioteca que llegan sin título se anotan en
  el registro (para localizar por qué algunos canales salían en blanco).

## 1.0.1 — 2026-12-31

- **Actualizaciones:** al arrancar (y desde «Acerca de → Buscar actualizaciones»)
  la app consulta la última Release de GitHub y, si hay una versión nueva, ofrece
  descargarla e instalarla. Se verifica el SHA-256 publicado por GitHub antes de
  ejecutar nada, y solo se aceptan descargas de este repositorio. Se puede
  desactivar en Configuración u omitir una versión concreta.
- El instalador vuelve a abrir ClearTube al terminar una actualización.

## 1.0.0 — 2026-12-31

Primera versión publicada (Windows).

- Búsqueda y reproducción de vídeos sin anuncios, hasta 2160p, con selector de
  calidad y pista de audio original.
- SponsorBlock (salto automático de patrocinios).
- Inicio de sesión por código de dispositivo: Inicio, Suscripciones, Historial,
  Biblioteca, listas de reproducción y canales. Token cifrado con DPAPI.
- Configuración (cliente de YouTube), Ayuda y Acerca de con dependencias y
  licencias.
- Registro de actividad con datos sensibles ocultos; opciones de línea de
  comandos para diagnóstico.
- Proxy local con curl para la descarga y reintentos ante los 403 intermitentes
  de googlevideo (mitigado, no eliminado).
- Instalador de Windows (Inno Setup).
