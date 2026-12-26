# MacRemote

App personal de iPadOS para controlar el MacBook por Tailscale, con los
gestos nativos de «Compartir pantalla» de Apple. Formulario y Keychain
propios; sesión, render y entrada de
[rootshellVNC](https://github.com/kitknox/rootshell-vnc) (MIT, Swift,
iOS 18+), clonado junto a este proyecto en la revisión `3d960bc` con
el parche de `patches/rootshell-vnc.patch` (pellizco a la app por
defecto y cursor oculto en modo directo):

```sh
git clone https://github.com/kitknox/rootshell-vnc.git ../rootshell-vnc
cd ../rootshell-vnc
git checkout 3d960bc74ea3429cd0d536eddd0bdbd21dfd39e3
git apply ../MacRemote/patches/rootshell-vnc.patch
```

## Estructura

```
MacRemote/
├── MacRemote.xcodeproj
├── README.md
└── MacRemote/
    ├── MacRemoteApp.swift
    ├── ContentView.swift      Conexión (propia) + RemoteDesktopView
    └── Network/
        └── Keychain.swift     Contraseña en el Keychain del iPad
```

## Qué da el cambio de motor

- Gestos que el Mac entiende como suyos: scroll preciso píxel a píxel,
  pellizco para zoom dentro de la app (actívalo en el menú HUD de la
  sesión), rotación y Look Up, con fases de gesto reales.
- Modo High Performance: vídeo HEVC de baja latencia por UDP, audio del
  Mac y escritorio virtual con la relación de aspecto del iPad
  (Match Client). Si la red no da para UDP, cae solo a modo Standard TCP.
- Portapapeles compartido y reconexión automática.
- Entrada táctil directa por defecto, con modo trackpad en el HUD,
  teclado en pantalla y físico, Apple Pencil.

Mission Control, App Exposé y cambiar de escritorio no tienen mensaje de
gesto en el protocolo de Apple: van como atajos (deslizar con tres dedos
los manda así).

Ajustes táctiles tipo iPad: pellizco a la app por defecto, cursor oculto
en modo directo, pulsación larga de 0,2 s para agarrar y escritorio
virtual de 1024x712 (interfaz ~16 % más grande que a tamaño iPad).

## Mac siempre alcanzable enchufado

En vez de Wake on LAN (Tailscale no transporta el paquete mágico), el
Mac no duerme cuando está enchufado, ni con la tapa cerrada:
`mac-setup/install-keep-awake.sh` instala un LaunchDaemon que pone
`disablesleep` solo con cargador y lo quita en batería. Ejecutar una
vez con sudo en Terminal; `--uninstall` lo revierte.

## Puesta en marcha

1. **Mac**: Ajustes → General → Compartir → **«Compartir pantalla»**
   activado, acceso solo para administradores, sin contraseña VNC clásica
   (la autenticación es usuario + contraseña de la cuenta, ARD).
   Mac despierto y sesión desbloqueada.
2. **Tailscale** activo en Mac e iPad. Host completo MagicDNS
   (`mac.tu-tailnet.ts.net`; el corto `mac` no resuelve en el iPad) o la
   IP `100.x.x.x`. Puerto 5900. Sin abrir puertos.
3. **Xcode**: abre `MacRemote.xcodeproj`, elige tu equipo de firma y tu
   iPad como destino, Run. Con cuenta gratuita: máximo 3 apps por
   dispositivo y caducidad de 7 días por instalación.

Compilación de verificación sin firma (simulador):

```sh
xcodebuild -project MacRemote.xcodeproj -scheme MacRemote \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

La firma por terminal falla por el llavero (`errSecInternalComponent`):
instalar en el iPad exige el Run gráfico de Xcode o instalar con
`devicectl` la app ya firmada por Xcode.
