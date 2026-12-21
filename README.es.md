# Android 10 en la Raspberry Pi 3

Soporte de placa para LineageOS 17.1 (Android 10) en la Raspberry Pi 3, reconstruido desde el código público.

![Escritorio de Android 10 en una tele de 1366x768](images/home-screen.png)

El proyecto [lineage-rpi](https://github.com/lineage-rpi) de KonstaKANG publicó LineageOS 17.1 para la Pi 3 y quedó descontinuado en 2020. Su device tree es público, pero una parte del soporte de la placa estaba en un repositorio privado. Una imagen compilada solo con el código público se reiniciaba a los cinco segundos del kernel y volvía al cuadro de colores del firmware, sin mostrar nada más.

Llevé ese árbol hasta un sistema que funciona en una Raspberry Pi 3 Model B v1.2. Aquí cuento cómo encontré y arreglé cada problema; el código está en once forks.

## Estado

Arranca hasta el escritorio en unos 70 s. La imagen sale por HDMI a 1366x768, la resolución nativa de la tele, con barra de navegación, la pantalla siempre encendida y OpenGL ES 2.0 en la GPU VC4. Hay Ethernet, Wi‑Fi y Bluetooth (BCM43430), y ratón USB. La Pi comparte su conexión por Wi‑Fi: un cliente baja a unos 30 Mbps, con el cable como salida a internet. El sonido sale por HDMI, por el jack de 3,5 mm o por Bluetooth; los micrófonos USB graban, y la música y el video se reproducen con los decodificadores por software. Las webcams USB (UVC) muestran la vista previa y toman fotos. Android tiene 951 MB de RAM (antes 756) y la GPU 384 MB de CMA. Para depurar hay adb por red, logs del arranque en la SD, consola serie, pstore con watchdog y un revisor de imágenes. Desde las opciones de desarrollador se activan el root (para apps, para adb o para ambos), una terminal local y un servidor SSH. Faltan el control remoto infrarrojo, SELinux en modo estricto y la decodificación de video por hardware.

El video va a un plano overlay y lo escala el hardware de pantalla (HVS), así que no ocupa la GPU. Queda un problema abierto: la app de cámara se cerró una vez en unas 195 fotos, dentro del driver vc4 de Mesa, justo después de guardar la foto, y en pruebas más largas no volvió a pasar. Además, una vez la salida de vc4 se trabó (`flip_done timed out`) después de un reinicio en caliente con la tele en reposo; no se repitió.

## Los casos

Los documentos están en inglés:

1. [Cuadro de colores y reinicio en bucle](docs/01-boot-loop.md): la primera etapa de `init` no podía montar `/boot`, y para verlo antes tuve que arreglar un script del kernel que fallaba sin avisar.
2. [Sin imagen y luego la GPU sin memoria](docs/02-display.md): el compositor se rendía porque el HDMI y la salida compuesta comparten un CRTC; después, a 1366x768, la GPU se quedaba sin memoria contigua.
3. [Pánicos del kernel al conectar el Wi‑Fi](docs/03-wifi-panics.md): dos punteros nulos en brcmfmac, capturados con pstore y un watchdog de hardware porque la placa se congelaba sin dejar rastro.
4. [Cambiar de entrada en la tele reiniciaba Android](docs/04-hdmi-hotplug.md): lo encontré con la consola serie; Android 10 no soporta perder su pantalla principal.
5. [Sin sonido](docs/05-audio.md): no había HAL de audio ni lista de códecs, y el volumen de medios arrancaba en −33 dB.
6. [Video](docs/06-video.md): el gralloc de vc4 no ofrecía un formato YUV, y después el decodificador no encontraba el mapper de gráficos hasta pasar al VNDK completo.

De los siguientes todavía no hay documento; mientras tanto, los mensajes de commit cuentan cada caso:

7. Bluetooth: el driver en espacio de usuario se caía con el primer byte que perdía el UART, y esta placa no tiene control de flujo hacia el chip. Ahora lo maneja el driver del kernel ([kernel](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/68a4bd2f2), [rpi3](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/1a7a607)), el FIFO avisa antes y una trama rota ya no deja el Bluetooth muerto varios minutos ([FIFO](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/931efc6c3), [tramas](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/c38c416a7)).
8. [SurfaceFlinger se caía al agotarse la CMA](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/f9b0732): vc4 saca cada búfer de la GPU de memoria contigua, y un fondo de 1920x1920 ocupaba 14 MB. Lo arreglaron un fondo de 16:9 y [384 MB de CMA](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/7dc479b).
9. [129 MB de RAM sin usar](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f79c4eb05): sin highmem, la división 3G/1G le dejaba al kernel 767 de 896 MB. El registro de pánicos [pasó al device tree](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f94b19991) y el firmware de la GPU [quedó con 64 MB](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/48d83f9) en lugar de 128.
10. [Los micrófonos USB hacían abortar la app de grabación](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/65dbb8e): el HAL de audio primario respondía 0 de búfer de entrada, y Android 10 lo convertía en un desbordamiento.
11. Webcams USB: el proveedor de cámaras externas ([rpi-common](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/589d25c)), el uso de cámara en el gralloc ([minigbm](https://github.com/Erica4fr/android_external_minigbm/commit/38478fa)), un backport de AOSP para que la app de cámara acepte cámaras externas ([Camera2](https://github.com/Erica4fr/android_packages_apps_Camera2/commit/3f2275f)) y el port de un arreglo de AOSP para una carrera en `cameraserver` que perdía la webcam en algunos arranques ([frameworks/av](https://github.com/Erica4fr/android_frameworks_av/commit/6bf4a7b)).
12. [Las descargas del punto de acceso iban por la cola Wi‑Fi más lenta](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/695de07): el [punto de acceso](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/a1a2b84) funcionaba, pero los clientes bajaban a 11–14 Mbps con un enlace que da 28,6. El proveedor marca toda la bajada como AF41; al reenviarla, el kernel lo lee como la vieja indicación TOS de tráfico masivo, y brcmfmac manda ese tráfico a la cola de fondo. Ahora un script que `netd` corre al arrancar manda lo reenviado por la cola normal, y los clientes bajan a unos 30 Mbps.
13. [SSH no aceptaba ninguna llave](https://github.com/Erica4fr/android_external_openssh/commit/b56e39c): Lineage trae `sshd` pero ningún servicio, y su configuración dejaba `StrictModes` encendido. Como `/data` es de `system`, `sshd` rechazaba todas las llaves. Lineage lo había apagado en 2018, pero en un archivo que Android no instala. Ahora `sshd` sigue un [interruptor en las opciones de desarrollador](https://github.com/Erica4fr/android_packages_apps_Settings/commit/657e1d2) mediante un [servicio del dispositivo](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/f68bba0).
14. [El root para apps había desaparecido](https://github.com/Erica4fr/android_packages_apps_Settings/commit/bdfa93e): Lineage 17.1 quitó su `su` junto con la opción de las opciones de desarrollador. Volvió el `su` de Lineage 17.0, [sin AppOps (Android 10 no lo tiene) y como `/system/bin/su` al lado del de AOSP](https://github.com/Erica4fr/android_system_extras_su/commits/lineage-17.1-rpi3), y también la opción de Lineage 16.0. Con el root apagado, el kernel esconde `su` a las apps.
15. [El video nunca llegaba a un plano overlay de vc4](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/2c247c3): los overlays estaban apagados porque se culpó al video en un overlay de una traba de la pantalla. En realidad `scale_with_gpu`, encendido desde el primer commit, mandaba a la GPU toda capa escalada, y drm_hwcomposer no podía importar los búferes YV12 de tres planos de minigbm hasta dos backports ([1](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/24b5078), [2](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/3a8642c)). Después la tele mostró artefactos verdes al cerrarse el video: el kernel 4.19 repartía la memoria de líneas del HVS en píxeles, pero el hardware la cuenta de a dos píxeles, y un segundo plano escalado caía donde no debía ([arreglo de la LBM](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/ee8ca2868), y un [arreglo de la FIFO del PixelValve](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/40db3b50a) como prevención). Ahora el HVS escala el video y la GPU, que recibía unas 304 interrupciones por segundo durante la reproducción, no hace nada.

La Pi 3 no tiene USB en modo dispositivo, así que adb por USB nunca fue opción. Las herramientas que armé para reemplazarlo están en [docs/debugging-toolkit.md](docs/debugging-toolkit.md).

## Código

Cada mensaje de commit explica qué fallaba, qué cambié y cómo lo probé. Los forks y sus ramas están en la tabla del [README en inglés](README.md#code), y los pasos para compilar, en el [README del manifest](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building).

## Créditos y licencia

El punto de partida es [lineage-rpi](https://github.com/lineage-rpi), de KonstaKANG, y [LineageOS](https://github.com/LineageOS). En los forks, sus commits conservan su autoría, igual que los arreglos de upstream que porté: de Roman Stratiienko (drm_hwcomposer), Dom Cobley (vc4), Patrick Pun (Camera2) y Shuzhen Wang (`cameraserver`). La documentación y los scripts de este repositorio usan la [licencia MIT](LICENSE); los forks mantienen las suyas: GPL-2.0 para el kernel y Apache 2.0 para los árboles de Android.
