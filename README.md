<div align="center">
  <img src="docs/media/logo-readme.png" alt="Estadio TV Logo" width="128" height="128" style="border-radius: 28px;" />

  # Estadio TV

  **Reproductor IPTV nativo para iPhone e iPad enfocado 100 % en TV en directo y deportes sobre Xtream Codes.**

  [🌐 Ver web del proyecto (GitHub Pages)](https://wacko87.github.io/estadio-tv/)

  ![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)
  ![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat-square&logo=apple&logoColor=white)
  ![Platforms](https://img.shields.io/badge/iOS%20%7C%20iPadOS-17.0%2B-1C1C1E?style=flat-square)
  ![Xtream Codes](https://img.shields.io/badge/API-Xtream%20Codes-DC2626?style=flat-square)
  ![Version](https://img.shields.io/badge/Release-v1.4.0-22C55E?style=flat-square)
</div>

---

## Vistas de la aplicación

| En Directo (iPhone) | Reproductor + Zapping Rápido | Guía EPG (iPad) |
| :---: | :---: | :---: |
| <img src="docs/media/screen-live-iphone.webp" alt="En Directo iPhone" width="240" /> | <img src="docs/media/screen-player-zapping.webp" alt="Reproductor con Zapping Rápido" width="420" /> | <img src="docs/media/screen-epg-ipad.webp" alt="Guía EPG iPad" width="380" /> |

---

## Características principales

- **100 % Live TV y Deportes:** Sin catálogo VOD ni distracciones; interfaz oscura OLED (`#090B0F` / `#12161F`) diseñada para el directo.
- **Cliente Xtream Codes multi-servidor:**
  - Soporte para múltiples servidores (`URL`, `usuario`, `contraseña`, formato `.m3u8` o `.ts`).
  - Estado de cuenta en tiempo real (estado activo, fecha de expiración, conexiones activas/máximas).
  - Ocultación de categorías no deseadas desde Ajustes.
- **Reproductor anti-microcortes (`StreamPlayerController`):**
  - **Perfil de buffer configurable:** *Estabilidad máxima (10 s)*, *Equilibrado (6 s)* o *Baja latencia (3 s)*.
  - **Watchdog de directo:** recuperación automática ante congelamientos (*stalls*) y monitorización de red (`NWPathMonitor`) ante microcortes Wi‑Fi/5G.
  - **Zapping Rápido y Favoritos ordenables:** cajón lateral deslizable (*Todos / Favoritos*), reordenación *drag & drop* en Favoritos, botones Anterior/Siguiente y **Último canal** en un toque.
  - **Pistas de Audio, Subtítulos y Gestos:** selector nativo de audio/subtítulos en directo, doble toque para relación de aspecto y arrastre vertical para brillo y volumen.
  - **Catch-Up (Timeshift):** reproducción desde el inicio en la Guía EPG para canales con archivo (`tv_archive`).
  - **Salto automático a canal espejo:** vinculación manual o detección automática de canales de respaldo si el principal cae (`HTTP 503`).
  - **Recordatorios EPG, Modo Radio y Swipe A ↔ B:** avisos 5 min antes del partido, modo audio con pantalla bloqueada (`MPNowPlayingInfoCenter`) y cambio rápido entre los 2 últimos canales deslizando.
  - **Live Activity & Widget:** seguimiento del partido en Dynamic Island y Pantalla de Bloqueo + widget *En directo ahora* (`estadiotv://`).
  - **Agenda de Hoy, Anti-Spoiler, Sleep Timer y Delay:** cartelera cronológica del día, modo Anti-Spoiler, apagado automático al terminar el partido, retardo manual (`+5/+10/+20 s`) y marcador de jugadas clave.
  - **TDT España & Radio sobre el partido (`TDTChannels` + `iptv-org`):** pestaña dedicada con canales TDT en abierto, fusión automática de espejos `iptv-org`, comprobación inteligente `ETag/304` y reproducción de emisoras deportivas (*COPE, SER, Radio Marca…*) sobre cualquier partido.
  - **Multivista 2x en iPad:** reproduce dos partidos simultáneamente lado a lado y alterna el audio activo tocando cada pantalla.
  - **Picture-in-Picture (PiP)** y **AirPlay** nativos (`AVAudioSession` en modo `.playback`).
- **Guía EPG con caché local:** Parrilla horaria *Ahora y Siguiente* con barra de progreso en vivo y caché en disco (`DiskEPGCache`, TTL 25 min).
- **Diseño adaptable:** `TabView` nativo en iPhone y `NavigationSplitView` con categorías en iPad.

---

## Seguridad y Privacidad

- **Credenciales en Keychain:** Las contraseñas Xtream se guardan cifradas en el Llavero de iOS con `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (sin respaldo hacia otros dispositivos).
- **Cero caché de credenciales en red:** `XtreamClient` utiliza `URLSessionConfiguration.ephemeral` sin `URLCache` en disco.
- **ATS acotado:** `NSAllowsLocalNetworking` + `NSAllowsArbitraryLoadsForMedia`, priorizando `https://` por defecto y validando estrictamente las URLs introducidas.
- **Sin telemetría:** `PrivacyInfo.xcprivacy` declara `NSPrivacyTracking: false` y cero recopilación de datos.

---

## Arquitectura

```text
estadio-tv/
├── project.yml                      # Definición XcodeGen (iOS 17+, Swift 6, Strict Concurrency)
├── Packages/
│   └── EstadioCore/                 # Paquete Swift modular (iOS / iPadOS / futuro tvOS)
│       ├── Sources/EstadioCore/
│       │   ├── Models/              # XtreamServer, LiveCategory, LiveChannel, EPGProgram, BufferProfile
│       │   ├── Networking/          # XtreamClient (player_api.php, sesión efímera)
│       │   ├── Persistence/         # LibraryStore (@Observable), DiskEPGCache
│       │   └── Security/            # KeychainStore
│       └── Tests/EstadioCoreTests/  # Suite Swift Testing
└── EstadioTV/
    ├── Sources/
    │   ├── Navigation/              # RootView (iPhone TabView / iPad NavigationSplitView)
    │   ├── Theme/                   # EstadioTheme
    │   └── Views/                   # Live, EPG, Favorites, Settings, Player
    └── Resources/
        ├── Assets.xcassets/         # AppIcon (1024x1024 RGB opaco) y AccentColor
        └── PrivacyInfo.xcprivacy    # Privacy Manifest (UserDefaults CA92.1)
```

---

## Compilación en local

### Requisitos
- macOS con **Xcode 16+** (iOS 17+ SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Pasos
```bash
# 1. Generar el proyecto Xcode
xcodegen generate

# 2. Ejecutar tests unitarios de EstadioCore
swift test --package-path Packages/EstadioCore

# 3. Abrir en Xcode
open EstadioTV.xcodeproj
```

---

## Aviso legal

Estadio TV es un **reproductor técnico**. No incluye, aloja ni distribuye canales, listas ni contenido multimedia. El usuario aporta sus propias credenciales Xtream Codes.
