# Cambios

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
