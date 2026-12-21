# LineageOS 17.1 (Android 10) para la Raspberry Pi 3

Soporte de placa para la Raspberry Pi 3, reconstruido desde el código público, con una [imagen lista para grabar](https://github.com/Erica4fr/rpi3-android10-bsp/releases/latest).

![Escritorio de Android 10 a 1280x720, la resolución con la que arranca la imagen](images/home-screen.png)

El proyecto [lineage-rpi](https://github.com/lineage-rpi) de KonstaKANG publicó LineageOS 17.1 para la Pi 3 y quedó descontinuado en 2020. Su device tree es público, pero una parte del soporte de la placa estaba en un repositorio privado. Una imagen compilada solo con el código público se reiniciaba a los cinco segundos del kernel y volvía al cuadro de colores del firmware, sin mostrar nada más.

Llevé ese árbol hasta un sistema que funciona en una Raspberry Pi 3 Model B v1.2. Aquí cuento cómo encontré y arreglé cada problema; el código está en catorce forks.

**Para instalarla** sin compilar nada, sigue la [guía de instalación](docs/instalar.md).

## El proyecto está en pausa

Desde diciembre de 2026 dejé de trabajar en esto por un tiempo. Lo empecé para ver una app de streaming en una tele vieja con la Pi 3 que ya tenía, y la imagen ya lo hace. Todo lo terminado hasta aquí está documentado abajo y en [docs/](docs/). Los issues y las preguntas pueden tardar en tener respuesta.

## Estado

Arranca hasta el escritorio en unos 70 s. La imagen sale por HDMI a 1280x720 o al modo que diga `resolution.txt` (se probó 1366x768, la resolución nativa de la tele), con barra de navegación, la pantalla siempre encendida y OpenGL ES 2.0 en la GPU VC4. Si una app pide vertical, la pantalla se queda horizontal. Hay Ethernet, Wi‑Fi y Bluetooth (BCM43430), teclado y ratón USB. F1 a F4, F11 y F12 hacen de Inicio, Atrás, Recientes, Menú y volumen. El botón derecho del ratón vuelve atrás. La Pi comparte su conexión por Wi‑Fi: un cliente baja a unos 30 Mbps, con el cable como salida a internet. El sonido sale por HDMI, por el jack de 3,5 mm o por Bluetooth; los micrófonos USB graban, y la música y el video se reproducen con los decodificadores por software. Las webcams USB (UVC) muestran la vista previa y toman fotos. Trae Widevine L3 para las apps de streaming, y los drivers de GPIO, I2C y SPI para root. Android tiene 951 MB de RAM (antes 756) y la GPU 384 MB de CMA. Para depurar, las imágenes debug traen adb por red, logs del arranque en la SD, consola serie, pstore con watchdog y un revisor de imágenes. Desde las opciones de desarrollador se activan el root (para apps, para adb o para ambos), una terminal local y un servidor SSH. Los scripts de `init.d` corren al arrancar, como en LineageOS hasta la 16.0. Faltan el control remoto infrarrojo, SELinux en modo estricto y la decodificación de video por hardware.

El video va a un plano overlay y lo escala el hardware de pantalla (HVS), así que no ocupa la GPU. Queda un problema abierto: la app de cámara se cerró una vez en unas 195 fotos, dentro del driver vc4 de Mesa, justo después de guardar la foto, y en pruebas más largas no volvió a pasar. Además, la salida de vc4 se traba (`flip_done timed out`) hasta reiniciar si la pantalla se apaga y se enciende varias veces en menos de un segundo, como pasa al presionar seguido una tecla de encendido; por eso F5 no es tecla de encendido. Una vez se trabó igual después de un reinicio en caliente con la tele en reposo, y no se repitió.

## Comparación con la 17.1 de KonstaKANG

Esta imagen parte del trabajo de KonstaKANG, y su última LineageOS 17.1 para la Pi 3 es la que más gente conoce. Su columna sale de su [página de la versión](https://konstakang.com/devices/rpi3/LineageOS17.1/); no vi la parte privada de su código.

| | 17.1 de KonstaKANG (noviembre de 2020) | Esta imagen (diciembre de 2026) |
|---|---|---|
| Descarga | Descontinuada, ya no se puede bajar | [Releases](https://github.com/Erica4fr/rpi3-android10-bsp/releases) |
| Código | Device tree público, una parte privada | Todo público |
| Kernel / Mesa | 4.19.155 / 20.2.2 | 4.19.275 / 20.3.3 |
| Seguridad | Parche 2020-11-05 | Muestra 2023-02-05, con backports de LineageOS hasta abril de 2026 |
| Audio, Bluetooth, Wi‑Fi, punto de acceso | Sí | Sí |
| Webcams USB | Sí | Sí |
| Cámara oficial de la Pi | Sí | Sin probar |
| Root, terminal, SSH, init.d | Sí | Sí |
| Teclas de función, clic derecho como Atrás, horizontal forzado | Sí, con F5 como encendido | Sí, sin F5 como encendido |
| GPIO, I2C, SPI | Sí | Sí, con root |
| DAC, control remoto IR, RTC, pantallas táctiles | Sí | Drivers en el kernel, sin probar |
| GPS por USB | Sí | No hay HAL de GPS |
| TWRP, menú de ajustes de la Pi, SwiftShader | Sí | No |
| Botón de encendido en GPIO21, arranque desde USB | Sí | No |
| Agrandar `/data` a toda la tarjeta | Un zip para TWRP | GParted, a mano |
| Pi 3 B+ | Sí | Sin probar |
| Decodificación de video por hardware | No | No |
| SELinux | Permisivo | Permisivo |

## Los casos

Los documentos están en inglés:

1. [Cuadro de colores y reinicio en bucle](docs/01-boot-loop.md): la primera etapa de `init` no podía montar `/boot`, y para verlo antes tuve que arreglar un script del kernel que fallaba sin avisar.
2. [Sin imagen y luego la GPU sin memoria](docs/02-display.md): el compositor se rendía porque el HDMI y la salida compuesta comparten un CRTC; después, a 1366x768, la GPU se quedaba sin memoria contigua.
3. [Pánicos del kernel al conectar el Wi‑Fi](docs/03-wifi-panics.md): dos punteros nulos en brcmfmac, capturados con pstore y un watchdog de hardware porque la placa se congelaba sin dejar rastro.
4. [Cambiar de entrada en la tele reiniciaba Android](docs/04-hdmi-hotplug.md): lo encontré con la consola serie; Android 10 no soporta perder su pantalla principal.
5. [Sin sonido](docs/05-audio.md): no había HAL de audio ni lista de códecs, y el volumen de medios arrancaba en −33 dB.
6. [Video](docs/06-video.md): el gralloc de vc4 no ofrecía un formato YUV, y después el decodificador no encontraba el mapper de gráficos hasta pasar al VNDK completo.
7. [Bluetooth por un UART sin control de flujo](docs/07-bluetooth.md): el driver en espacio de usuario se caía con el primer byte que perdía el UART. Ahora el chip lo maneja el kernel, el UART avisa antes y una trama rota ya no deja el Bluetooth muerto varios minutos.
8. [SurfaceFlinger se caía al agotarse la memoria contigua de la GPU](docs/08-cma.md): vc4 saca cada búfer de la GPU de la CMA, y un fondo de 1920x1920 ocupaba 14 MB. Lo arreglaron un fondo de 16:9 y 384 MB de CMA.
9. [129 MB de RAM que el kernel nunca usaba](docs/09-ram.md): sin highmem, la división 3G/1G le dejaba al kernel 767 de 896 MB. Ahora Android tiene 951 MB.
10. [Los micrófonos USB hacían abortar la app de grabación](docs/10-usb-microphone.md): el HAL de audio primario respondía 0 de búfer de entrada, y Android 10 lo convertía en un desbordamiento.
11. [Webcams USB](docs/11-usb-webcam.md): un proveedor de cámaras externas, el uso de cámara en el gralloc, un backport de AOSP en la app de cámara y el port de un arreglo de AOSP para una carrera en `cameraserver`. Después, dos caídas que AOSP todavía tiene: la app de cámara sin cámaras y el proveedor cuando muere `cameraserver`.
12. [Punto de acceso Wi‑Fi: la cola más lenta y después una cola larga](docs/12-wifi-hotspot.md): las marcas DSCP del proveedor mandaban las descargas a la cola de fondo. Después, la cola del firmware sumaba latencia con carga; la bajó un límite de velocidad un poco por debajo del enlace.
13. [SSH no aceptaba ninguna llave](docs/13-ssh.md): `StrictModes` rechazaba toda llave guardada en `/data`. Lineage lo había apagado en 2018, pero en un archivo que Android no instala.
14. [El root para apps había desaparecido](docs/14-root-access.md): el `su` de Lineage 17.0, adaptado a la 17.1, y la opción de la 16.0.
15. [El video nunca llegaba a un plano overlay de vc4](docs/15-video-overlays.md): la GPU componía todo video hasta dos backports de drm_hwcomposer; después la memoria de líneas del HVS dejaba artefactos verdes. Ahora la GPU no hace nada durante la reproducción.
16. [Una tele, un teclado y ningún botón](docs/16-tv-input.md): las teclas de función con una distribución de teclado en vendor, el botón derecho como Atrás en el lector de entrada y las apps verticales derechas en una tele horizontal, porque Android 10 quitó la opción que usaba lineage-rpi.

La Pi 3 no tiene USB en modo dispositivo, así que adb por USB nunca fue opción. Las herramientas que armé para reemplazarlo están en [docs/debugging-toolkit.md](docs/debugging-toolkit.md).

## Código

Cada mensaje de commit explica qué fallaba, qué cambié y cómo lo probé. Los forks y sus ramas están en la tabla del [README en inglés](README.md#code), y los pasos para compilar, en el [README del manifest](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building).

## Créditos y licencia

El punto de partida es [lineage-rpi](https://github.com/lineage-rpi), de KonstaKANG, y [LineageOS](https://github.com/LineageOS). En los forks, sus commits conservan su autoría, igual que los arreglos de upstream que porté: de Roman Stratiienko (drm_hwcomposer), Dom Cobley (vc4), Patrick Pun (Camera2) y Shuzhen Wang (`cameraserver`). Los árboles de Rockchip para TV boxes mostraron dónde convertir el botón derecho en Atrás. La documentación y los scripts de este repositorio usan la [licencia MIT](LICENSE); los forks mantienen las suyas: GPL-2.0 para el kernel y Apache 2.0 para los árboles de Android.

La imagen trae además firmware y librerías propietarios que ninguna de esas licencias cubre: el firmware de arranque de la Pi (`LICENCE.broadcom`), el del Wi‑Fi y el Bluetooth (`LICENCE.broadcom_bcm43xx` y `LICENCE.cypress`, las tres en la partición `boot`) y Widevine, el DRM que necesitan las apps de streaming, que ninguna licencia permite redistribuir.
