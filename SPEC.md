# SPEC — Estadio TV

## 1. Visión del Producto
**Estadio TV** es un reproductor IPTV nativo para **iPhone e iPad** (iOS 17+, Swift 6, SwiftUI) diseñado desde cero específicamente para **canales de televisión en directo y retransmisiones deportivas** sobre servidores **Xtream Codes**. Sin catálogo VOD de películas ni series: interfaz rápida, oscura y centrada en el directo.

## 2. Alcance Funcional (Cerrado)

### Incluido
1. **Multi-servidor Xtream Codes:**
   - Alta, edición, cambio rápido y borrado de servidores (`serverURL`, `username`, `password`).
   - Credenciales almacenadas de forma segura en **Keychain**.
   - Verificación de estado de cuenta (activo, fecha de expiración, conexiones activas/máximas).
2. **TV en Directo y Deportes (Live TV):**
   - Listado de categorías y canales en directo.
   - Búsqueda instantánea por nombre de canal o categoría.
   - Gestión de **canales favoritos** y **canales recientes**.
   - **Ocultar categorías** del servidor para limpiar la lista (p. ej. dejar solo deportes y canales de interés).
3. **Guía EPG (Programación):**
   - Obtención de EPG XMLTV / `get_short_epg` de Xtream.
   - Vista *Ahora y Siguiente* en tarjetas de canal con barra de progreso en tiempo real.
   - Pestaña dedicada de **Guía EPG** con parrilla horaria.
4. **Reproductor de Vídeo:**
   - Reproducción en pantalla completa y modo compacto/mini-reproductor.
   - Zapping rápido (botón/gesto canal anterior y siguiente + cajón rápido de canales sin salir del vídeo).
   - Soporte de **Picture-in-Picture (PiP)** y **AirPlay**.
   - Selector de pistas de audio, subtítulos y relación de aspecto.
   - Motor híbrido: `AVPlayer` para HLS (`.m3u8`) y motor externo (`KSPlayer` / `VLCKit`) para streams MPEG-TS (`.ts`) cuando el servidor no entregue HLS.
5. **Privacidad y Control Parental:**
   - Bloqueo opcional de categorías o ajustes con PIN / Face ID.

### Fuera de Alcance (v1)
- Películas (VOD) y Series.
- Descargas offline de contenido.
- Soporte tvOS (se prepara la arquitectura modular para añadirlo en una fase futura).

## 3. Diseño y Navegación
- **iPhone:** `TabView` con 4 pestañas: `En Directo`, `Guía EPG`, `Favoritos`, `Ajustes`.
- **iPad:** `NavigationSplitView` con barra lateral de categorías/secciones y vista principal adaptable.
- **Identidad Visual:** Estética *Broadcast Deportivo Oscuro*: fondo OLED (`#090B0F`), tarjetas (`#12161F`), indicador `EN VIVO` en rojo estadio (`#DC2626`) y acento de favoritos en dorado (`#FBBF24`). Tipografía nativa SF Pro con jerarquía clara y números tabulares para horarios.

## 4. Arquitectura Técnica
- **Lenguaje:** Swift 6, SwiftUI, `@Observable`, `async/await`.
- **Persistencia local:** SwiftData o almacenamiento JSON + `UserDefaults` para preferencias/favoritos/categorías ocultas, y **Keychain** para contraseñas Xtream.
- **Modularización:** Separación clara entre `Core` (modelos, cliente Xtream API, parser EPG, Keychain) y `UI` (vistas iPhone/iPad) para facilitar el futuro target **tvOS**.
