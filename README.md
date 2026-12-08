# Estadio TV

**Reproductor IPTV nativo para iPhone e iPad enfocado 100 % en TV en directo y deportes sobre Xtream Codes.**

Estadio TV está construido en **Swift 6** y **SwiftUI** con arquitectura modular (`EstadioCore`), estética oscura de alto contraste y motor de reproducción diseñado para evitar microcortes en retransmisiones en directo.

---

## Características principales

- **Cliente Xtream Codes multi-servidor:**
  - Gestión de múltiples servidores (`baseURL`, `username`, `password`) con almacenamiento seguro de credenciales en el **Llavero de iOS (Keychain)**.
  - Consulta de estado de cuenta (activo, fecha de expiración, conexiones activas/máximas).
  - Ocultación de categorías del servidor para mantener una lista limpia centrada en deportes y canales de interés.
- **TV en directo y Guía EPG:**
  - Vista **En Directo** con chips de categorías, búsqueda instantánea, badge `EN VIVO` y barra de progreso del programa actual.
  - **Guía EPG** *Ahora y Siguiente* con caché local en disco (TTL de 25 minutos) para apertura instantánea.
  - Pestaña de **Favoritos** y canales vistos recientemente.
- **Reproductor avanzado anti-cortes:**
  - **Perfil de estabilidad configurable** (*Estabilidad máxima 10 s*, *Equilibrado 6 s*, *Baja latencia 3 s*).
  - **Watchdog de directo** con recuperación automática ante *stalls* y monitorización de red (`NWPathMonitor`) para reconectar tras microcortes Wi‑Fi/5G.
  - **Zapping Rápido:** cajón lateral deslizable (Todos / Favoritos), botones Anterior/Siguiente y botón **Último canal** de un toque.
  - **Picture-in-Picture (PiP)** y **AirPlay** nativos.
  - **Multivista 2x en iPad:** dos partidos simultáneos lado a lado con cambio de audio en un toque.
- **Diseño adaptable:** `TabView` en iPhone y `NavigationSplitView` en iPad.

---

## Arquitectura del proyecto

```text
estadio-tv/
├── project.yml                      # Definición XcodeGen (iOS 17+, Swift 6, Strict Concurrency)
├── Packages/
│   └── EstadioCore/                 # Paquete Swift modular (reutilizable en iOS / iPadOS / futuro tvOS)
│       ├── Sources/EstadioCore/
│       │   ├── Models/              # XtreamServer, LiveCategory, LiveChannel, EPGProgram, BufferProfile
│       │   ├── Networking/          # XtreamClient (player_api.php)
│       │   ├── Persistence/         # LibraryStore (@Observable), DiskEPGCache
│       │   └── Security/            # KeychainStore
│       └── Tests/EstadioCoreTests/  # Suite Swift Testing
└── EstadioTV/
    ├── Sources/
    │   ├── Navigation/              # RootView (iPhone TabView / iPad NavigationSplitView)
    │   ├── Theme/                   # EstadioTheme
    │   └── Views/                   # Live, EPG, Favorites, Settings, Player (HUD + Zapping + Multivista)
    └── Resources/
        ├── Assets.xcassets/         # AppIcon (1024x1024) y AccentColor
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

## Aviso legal y privacidad

Estadio TV es un **reproductor técnico**. No incluye, aloja ni distribuye canales, listas ni contenido multimedia. El usuario aporta sus propias credenciales Xtream Codes y toda la información se almacena exclusivamente en el dispositivo (Keychain y `UserDefaults`), sin telemetría ni rastreadores de terceros.
