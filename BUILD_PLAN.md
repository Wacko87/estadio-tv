# BUILD_PLAN — Estadio TV

## Estado Actual (máx. 3 líneas)
- **Fase:** Fase 5 activa (v1.4.13 build 24 — Arquitectura modularizada y publicada en Sideload/GitHub)
- **Última verificación local:** `swift test` (8/8 OK), `xcodebuild` Debug iPhone 17 + Release `generic/platform=iOS` OK
- **Bloqueos:** Ninguno

## Mapa de Archivos Vivo (1 línea por archivo clave)
- `SPEC.md` — Especificación funcional y alcance cerrado (Live TV & Deportes sobre Xtream Codes).
- `project.yml` — Definición XcodeGen del target `EstadioTV` (iPhone + iPad) y paquete local `EstadioCore`.
- `Packages/EstadioCore/Sources/EstadioCore/` — Modelos Xtream, Keychain, cliente API, `DiskEPGCache` (TTL 25 min) y `LibraryStore`.
- `EstadioTV/Sources/Navigation/RootView.swift` — Navegación adaptable: `TabView` en iPhone y `NavigationSplitView` en iPad.
- `EstadioTV/Sources/Views/Live/LiveTVView.swift` — Canales en directo, chips de categorías, búsqueda y refresco.
- `EstadioTV/Sources/Views/EPG/EPGGuideView.swift` — Guía de programación horaria *Ahora y Siguiente*.
- `EstadioTV/Sources/Views/Favorites/FavoritesView.swift` — Canales recientes y favoritos.
- `EstadioTV/Sources/Views/Settings/` — Multi-servidor Xtream, estado de cuenta y visibilidad de categorías.
- `EstadioTV/Sources/Views/Player/StreamPlayerController.swift` — Motor `AVPlayer` + `AVAudioSession` `.playback` y reintento automático.
- `EstadioTV/Sources/Views/Player/NativeVideoPlayerView.swift` — Wrapper `AVPlayerViewController` (PiP) y `AVRoutePickerView` (AirPlay).
- `EstadioTV/Sources/Views/Player/QuickZappingDrawer.swift` — Cajón lateral de zapping rápido y selección de Pantalla 2.
- `EstadioTV/Sources/Services/PlaybackSession.swift` — Módulo unificado de sesión de reproducción (nativa + web) y estado de mini-reproductor.
- `EstadioTV/Sources/Services/StreamSessionEngine.swift` — Orquestación de failover/espejos, stepping y multivista 2x.
- `EstadioTV/Sources/Services/WebPlayerEngine.swift` — Motor `WKWebView` con bloqueo de anuncios, modo cine DOM y sincronización SPA.
- `EstadioTV/Sources/Views/Player/PlayerSheetView.swift` — HUD deportivo, Último canal, Anterior/Siguiente y Multivista 2x en iPad.
- `EstadioTV/Sources/Views/Player/InAppWebPlayerSheet.swift` — HUD y mini-reproductor persistente para canales TDT web.

## Hoja de Ruta
- [x] Fase 0: Setup de carpeta, `.gitignore`, `SPEC.md` y sistema de diseño (`ui-ux-pro-max`).
- [x] Fase 1: `project.yml` (XcodeGen), modelos `EstadioCore`, Keychain y cliente Xtream Codes API (Live + EPG) con tests unitarios.
- [x] Fase 2: Navegación nativa iPhone (`TabView`) + iPad (`NavigationSplitView`), vistas En Directo, Guía EPG, Favoritos y Ajustes.
- [x] Fase 3: Reproductor Pro (reconexión automática, `AVAudioSession`, PiP, AirPlay, Zapping Rápido, Último Canal, Multivista 2x en iPad y caché EPG).
- [x] Fase 4: Tests locales completos, auditoría App Store / HIG y limpieza.
- [x] Fase 5 (Solo bajo orden expresa): Sideload / GitHub público sanitizado.
