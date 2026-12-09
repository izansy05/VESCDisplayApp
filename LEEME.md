# App VESC Display (iPhone)

App nativa (SwiftUI + CoreBluetooth) para la pantalla VESC Display. Habla con el
servicio Bluetooth de ajustes del firmware (`VESC_Display.ino`, apartado "APP DEL IPHONE").

## Qué hace

- **En vivo**: velocidad, potencia, batería, autonomía, temperaturas, viaje, cuentakilómetros y cambio de modo.
- **Ajustes**: polos, rueda, celdas, Ah, UART/CAN, bloqueo, cambiar PIN y las dos redes Wi-Fi.
- **Modos**: límites de ECO / NORMAL / RACE y "Enviar los límites al VESC".
- **Historial**: récords, km por modo, viajes y fallos del VESC (con borrar).

Pide el PIN de la pantalla una vez y lo guarda en el llavero del iPhone.

## Cómo se compila

No hace falta Mac. GitHub compila la app en un Mac en la nube con
`.github/workflows/ios.yml` cada vez que se suben cambios:

1. Sube esta carpeta a un repositorio de GitHub (puede ser privado).
2. Cuando acaba (5-10 min), el .ipa aparece en **Releases** del repositorio:
   `https://github.com/izansy05/VESCDisplayApp/releases/latest`. Ábrelo desde el iPhone y descarga `VESCDisplay.ipa`.

El .ipa va sin firmar: lo firma AltStore o SideStore con tu Apple ID al instalarlo.

## Instalar en el iPhone sin App Store (AltStore, gratis)

1. En el PC instala iTunes e iCloud **descargados de la web de Apple** (no los de Microsoft Store) y AltServer (altstore.io).
2. Con el iPhone por cable, desde el icono de AltServer junto al reloj: **Install AltStore** > tu iPhone, con tu Apple ID.
3. En el iPhone: Ajustes > General > VPN y gestión de dispositivos > confía en tu Apple ID.
   En iOS 16 o más nuevo activa también Ajustes > Privacidad y seguridad > **Modo de desarrollador**.
4. Pasa `VESCDisplay.ipa` al iPhone (AirDrop, iCloud Drive o Archivos), ábrelo en AltStore > My Apps > **+**.

La firma gratuita dura **7 días**. AltStore la renueva solo si el PC con AltServer está
encendido en la misma Wi-Fi; si caduca, la app no abre hasta renovarla (no se pierde nada).

## Antes de usarla

- El iPhone tiene que estar **emparejado con la pantalla** (Ajustes > Bluetooth > VESC Display).
- La pantalla tiene que llevar el firmware **1.1 o más nuevo** (si no, la app dice "Actualiza la pantalla").
