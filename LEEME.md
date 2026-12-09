# VESC Display — app (Android y iPhone)

App en Flutter para la pantalla VESC Display. Necesita en la pantalla el firmware
`VESC_Display_App` (servicio Bluetooth de ajustes).

- **Android:** descarga `VESCDisplay.apk` de
  https://github.com/izansy05/VESCDisplayApp/releases/tag/app e instálalo
  (permite «Instalar apps desconocidas» la primera vez).
- **iPhone:** `VESCDisplay.ipa` del mismo enlace, con AltStore (o TestFlight con cuenta de Apple).

GitHub compila las dos en cada cambio (`.github/workflows/build.yml`).

Funciones: datos en vivo, cambio de modo, ajustes del patinete, PIN, Wi-Fi,
límites de los modos, viajes, récords y fallos del VESC.
