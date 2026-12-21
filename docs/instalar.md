# Instalar la imagen

Esta guía es para quien tiene una Raspberry Pi 3 y una tele vieja y quiere ponerle Android, por ejemplo para usar una app de streaming. No hace falta compilar nada.

[English guide](install.md) · [Comparación con la versión de KonstaKANG](../README.es.md#comparación-con-la-171-de-konstakang)

## Qué necesitas

- Una Raspberry Pi 3 Model B. La imagen trae también el árbol de dispositivo de la 3 B+, pero solo se probó en una 3 B v1.2.
- Su fuente de poder (5 V, 2,5 A). Con una fuente débil la Pi se congela sin motivo aparente.
- Una tarjeta microSD de 8 GB o más. La imagen ocupa 7 GB y deja unos 5 GB para apps y datos; para usar el resto de una tarjeta más grande, ver [Usar toda la tarjeta](#usar-toda-la-tarjeta).
- Una tele o monitor con HDMI.
- Teclado y ratón USB. Sirve un combo inalámbrico con su propio receptor USB; se probó con un Logitech K400 Plus.
- Red: cable Ethernet o Wi‑Fi.

## 1. Descargar y comprobar

En la [página de Releases](https://github.com/Erica4fr/rpi3-android10-bsp/releases) baja el archivo `.img.xz` y su `.sha256`. Comprueba que la descarga llegó completa:

- Windows (PowerShell): `Get-FileHash .\lineage-17.1-*-UNOFFICIAL-rpi3.img.xz` y compara el resultado con el que trae el archivo `.sha256`.
- Linux o macOS: `sha256sum -c lineage-17.1-*-UNOFFICIAL-rpi3.img.xz.sha256`

## 2. Grabar la tarjeta

Con [Raspberry Pi Imager](https://www.raspberrypi.com/software/): Choose OS → Use custom → el archivo `.img.xz` (no hace falta descomprimirlo) → Choose storage → tu tarjeta → Write. Si ofrece personalizar el sistema, di que no: eso es para Raspberry Pi OS. balenaEtcher también funciona.

Grabar borra todo lo que tenga la tarjeta.

## 3. Primer arranque

Mete la tarjeta en la Pi, conecta el HDMI, el teclado, el ratón y la red, y al final la corriente.

- Primero sale un cuadro de colores, luego texto y después la animación de arranque. **El primer arranque tarda unos dos minutos**; los siguientes, unos 70 s.
- Un asistente pide idioma, red y algunas opciones.
- La imagen arranca a 1280x720, que cualquier tele HDMI acepta.

### Cambiar la resolución

Mete la tarjeta en una computadora. Aparece una unidad pequeña llamada `boot`. Abre `resolution.txt` con un editor de texto y escribe la resolución en una sola línea, por ejemplo `1366x768`. Si dejas el archivo vacío, se usa el modo que prefiera la tele.

Se probaron 1280x720 y 1366x768. Las más altas, como 1920x1080, no se probaron. La GPU tiene poca memoria: si no aparece imagen, vuelve a `1280x720`.

### Usar toda la tarjeta

La partición de apps y datos (`userdata`, la última) no crece sola: en una tarjeta de 32 GB quedan unos 25 GB sin usar. Recomiendo agrandarla con [GParted](https://gparted.org) en una computadora con Linux. Desde Windows o macOS se puede arrancar una memoria USB con GParted Live o Ubuntu.

1. Respalda lo que te importe de la Pi. Cambiar el tamaño no borra los datos, pero un corte de luz a la mitad sí puede.
2. Mete la tarjeta en la computadora y abre GParted. Arriba a la derecha, elige la tarjeta. Fíjate en el tamaño para no elegir tu propio disco.
3. Haz clic derecho en la última partición, `ext4` con la etiqueta `userdata`, y elige **Resize/Move**. Arrastra su borde derecho hasta el final y haz clic en **Resize/Move**.
4. Haz clic en **Apply** (la marca verde) y espera a que termine.

Android ve el tamaño nuevo en el siguiente arranque. Dos avisos: no se probó con esta imagen, y después de agrandarla ya no se puede cifrar `/data`, porque no queda espacio al final de la partición para los datos del cifrado. Esta versión no la cifra, así que no cambia nada mientras no actives el cifrado.

## 4. Manejarla con teclado y ratón

La Pi no tiene botones, así que el teclado los reemplaza:

| Tecla | Hace |
|---|---|
| F1 | Inicio |
| F2 | Atrás |
| F3 | Apps recientes |
| F4 | Menú |
| F11 | Bajar volumen |
| F12 | Subir volumen |
| Botón derecho del ratón | Atrás |

Muchos teclados inalámbricos mandan teclas multimedia en la fila de arriba si no mantienes presionada Fn. En el K400 Plus, F1 a F4 funcionan tal cual y F11 y F12 necesitan Fn; sin ella son Play/Pausa y Siguiente pista, que también funcionan.

F5 no apaga la pantalla, a propósito: apagarla y encenderla rápido puede congelar la imagen (ver [Problemas conocidos](#problemas-conocidos)). Si tu teclado tiene su propia tecla de encendido o de suspensión, funciona, pero no la presiones varias veces seguidas. Sin tecla de encendido, Android 10 no muestra el menú de apagado. Para apagar la Pi, desconéctala cuando no esté instalando ni descargando nada. Para apagarla de forma ordenada, escribe `reboot -p` en la terminal local con root (más abajo se explica cómo activarlos).

Las apps que solo funcionan en vertical se abren derechas en el centro, con franjas negras a los lados. La imagen de la tele ya no gira.

## 5. Instalar apps

No hay Google Play. Las apps se instalan desde su archivo `.apk`:

1. Baja el `.apk` con el navegador, o cópialo a una memoria USB y conéctala.
2. Ábrelo desde la app Files. Android te pide permitir que esa app instale otras; acepta y vuelve.
3. Toca Install.

[F-Droid](https://f-droid.org) es una tienda de apps libres que se instala de la misma forma.

### Apps de streaming

- DRM: la imagen incluye Widevine, la protección que usan los servicios de pago, en su nivel por software (L3). Algunos servicios limitan esos equipos a definición estándar y otros rechazan los que no tienen certificación de Google.
- El video lo decodifica la CPU. La Pi 3 tiene un decodificador H.264 por hardware, pero esta versión todavía no lo usa. Las resoluciones bajas se ven más fluidas.

## 6. Más funciones

- Sonido: por HDMI de forma predeterminada. Los parlantes y audífonos Bluetooth se vinculan desde Ajustes. Los micrófonos USB funcionan.
- Webcams USB: funcionan con la app Cámara.
- Punto de acceso Wi‑Fi: con la Pi conectada por cable, Settings → Network & internet → Hotspot & tethering comparte la conexión por Wi‑Fi.
- Opciones de desarrollador: Settings → About tablet → toca siete veces «Build number». Después, en Settings → System → Developer options:
  - Root access para apps, para adb o para ambos. Mantenlo apagado mientras no lo necesites.
  - Local terminal, una app de terminal.
  - SSH server. Solo acepta llaves: pon tu llave pública en `/data/ssh/authorized_keys` (como root) y entra como `root`.
  - Android debugging y ADB over network, para usar `adb` desde una computadora en la misma red.
- init.d: los scripts ejecutables de `/system/etc/init.d`, y `/data/local/userinit.sh` si existe, corren como root al principio de cada arranque, antes de que suban la red y las apps. Para escribirlos hace falta root; en `/system`, primero `mount -o remount,rw /`. Lo que escriban en el log se ve con logcat.
- GPIO, I2C y SPI: los drivers están y los dispositivos existen (`/dev/gpiochip0`, `/dev/i2c-1`, `/dev/spidev0.0`), pero solo root puede usarlos. Incluye `i2cdetect`.

## Problemas conocidos

- **La imagen puede congelarse** si la pantalla se apaga y se enciende varias veces en menos de un segundo, por ejemplo con la tecla de encendido o de suspensión de un teclado. Por eso F5 no es tecla de encendido. Si pasa, desconecta la corriente y vuelve a conectarla.
- Una vez, al reiniciar con la tele en reposo, la imagen se congeló de la misma forma. No volvió a pasar.
- La app Cámara se cerró una vez en unas 195 fotos, justo después de guardar una.

## Seguridad

Es una versión **no oficial**, hecha por una persona. No la publican LineageOS ni KonstaKANG.

- El nivel de parche que muestra Android es 2023-02-05, pero la imagen incluye los backports de seguridad de LineageOS fusionados hasta abril de 2026 y WebView 159. No se actualiza sola: al recompilarla entra lo que LineageOS haya fusionado desde entonces.
- SELinux está en modo permisivo, así que protege menos que un teléfono normal.
- Está firmada con las llaves de prueba públicas que usan todas las versiones no oficiales.

Sirve para ver videos en la tele. No la uses para el banco ni para nada delicado.

## Compilarla tú

Los pasos están en el [README del manifest](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building). Hace falta una computadora con Linux (sirve WSL 2) y unos 100 GB libres.

## Estado del proyecto

El proyecto está en pausa desde diciembre de 2026. La imagen ya cubre lo que yo necesitaba, así que por ahora no sigo trabajando en ella. Todo lo hecho hasta aquí está documentado en este repositorio, pero las preguntas y los issues pueden tardar en tener respuesta.
