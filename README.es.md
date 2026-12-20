# Android 10 en la Raspberry Pi 3

Soporte de placa para LineageOS 17.1 (Android 10) en la Raspberry Pi 3, reconstruido desde el código público.

![Escritorio de Android 10 en una tele de 1366x768](images/home-screen.png)

El proyecto [lineage-rpi](https://github.com/lineage-rpi) de KonstaKANG publicó LineageOS 17.1 para la Pi 3 y quedó descontinuado en 2020. Su device tree es público, pero una parte del soporte de la placa estaba en un repositorio privado. Una imagen compilada solo con el código público se reiniciaba a los cinco segundos del kernel y volvía al cuadro de colores del firmware, sin mostrar nada más.

Llevé ese árbol hasta un sistema que funciona en una Raspberry Pi 3 Model B v1.2. Aquí cuento cómo encontré y arreglé cada problema; el código está en siete forks.

## Estado

Arranca hasta el escritorio en unos 70 s. La imagen sale por HDMI a 1366x768, la resolución nativa de la tele, con barra de navegación y la pantalla siempre encendida. Hay Ethernet, Wi‑Fi (BCM43430) y ratón USB. El sonido sale por HDMI o por el jack de 3,5 mm, y la música y el video se reproducen con los decodificadores por software. Para depurar hay adb por red, logs del arranque en la SD, consola serie y pstore con watchdog. Faltan el Bluetooth, SELinux en modo estricto y la decodificación de video por hardware.

Un problema sigue abierto: después de algunos reinicios en caliente, el HDMI de vc4 se traba (`flip_done timed out`) y SurfaceFlinger compone en negro hasta reiniciar el compositor.

## Los casos

Los documentos están en inglés:

1. [Cuadro de colores y reinicio en bucle](docs/01-boot-loop.md): la primera etapa de `init` no podía montar `/boot`, y para verlo antes tuve que arreglar un script del kernel que fallaba sin avisar.
2. [Sin imagen y luego la GPU sin memoria](docs/02-display.md): el compositor se rendía porque el HDMI y la salida compuesta comparten un CRTC; después, a 1366x768, la GPU se quedaba sin memoria contigua.
3. [Pánicos del kernel al conectar el Wi‑Fi](docs/03-wifi-panics.md): dos punteros nulos en brcmfmac, capturados con pstore y un watchdog de hardware porque la placa se congelaba sin dejar rastro.
4. [Cambiar de entrada en la tele reiniciaba Android](docs/04-hdmi-hotplug.md): lo encontré con la consola serie; Android 10 no soporta perder su pantalla principal.
5. [Sin sonido](docs/05-audio.md): no había HAL de audio ni lista de códecs, y el volumen de medios arrancaba en −33 dB.
6. [Video](docs/06-video.md): el gralloc de vc4 no ofrecía un formato YUV, y después el decodificador no encontraba el mapper de gráficos hasta pasar al VNDK completo.

La Pi 3 no tiene USB en modo dispositivo, así que adb por USB nunca fue opción. Las herramientas que armé para reemplazarlo están en [docs/debugging-toolkit.md](docs/debugging-toolkit.md).

## Código

Cada mensaje de commit explica qué fallaba, qué cambié y cómo lo probé. Los forks y sus ramas están en la tabla del [README en inglés](README.md#code), y los pasos para compilar, en el [README del manifest](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building).

## Créditos y licencia

El punto de partida es [lineage-rpi](https://github.com/lineage-rpi), de KonstaKANG, y [LineageOS](https://github.com/LineageOS). En los forks, sus commits conservan su autoría. La documentación y los scripts de este repositorio usan la [licencia MIT](LICENSE); los forks mantienen las suyas: GPL-2.0 para el kernel y Apache 2.0 para los árboles de Android.
