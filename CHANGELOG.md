# Cambios

## 1.2.1

- Diagnóstico de cortes de reproducción: el registro anota ahora cada petición que mpv hace al proxy local (rango, bytes, tiempo y cómo terminó), un resumen de tráfico cada 15 s (MB, procesos `curl`, reintentos), los saltos de posición y, en cada parada por falta de datos, la posición y hasta dónde había cargado. No se registran direcciones ni tokens.
- Sin cambios de comportamiento en la reproducción.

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
