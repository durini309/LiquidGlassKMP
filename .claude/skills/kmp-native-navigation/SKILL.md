---
name: kmp-native-navigation
description: Arquitectura de navegación nativa para apps Kotlin Multiplatform (Compose Multiplatform) — iOS usa chrome SwiftUI nativo con Liquid Glass real (TabView, NavigationStack, toolbar, Menu) y Android usa Material 3 Expressive (top bar con connected button group y bottom bar flotante con segmented button group que se alarga al seleccionar), mientras el contenido de cada pantalla es Compose compartido en commonMain. Úsalo siempre que se cree o modifique una app KMP/CMP con tabs, bottom navigation, top bar, back button, acciones de toolbar, navegación push/detalle, "liquid glass", "material expressive", "navbar", "tab bar" o "navegación nativa", aunque el usuario no mencione este skill.
---

# Navegación nativa en Kotlin Multiplatform (Liquid Glass + Material 3 Expressive)

## La idea central (no negociable)

**El chrome de navegación es nativo por plataforma; el contenido de las pantallas es Compose compartido.**

- **iOS**: Liquid Glass *solo existe* en chrome nativo de SwiftUI/UIKit (`TabView`, `NavigationStack`, `.toolbar`, `Menu`). No hay API para "pintar glass" desde Compose y las librerías que lo imitan con shaders (AndroidLiquidGlass, Liquid, etc.) **no** son el efecto del sistema. Por lo tanto la barra de tabs, la barra de navegación, el back y las acciones de arriba a la derecha se escriben en **SwiftUI**, y Compose se incrusta como contenido vía `ComposeUIViewController` + `UIViewControllerRepresentable`.
- **Android**: el chrome es Compose, pero vive en el módulo **androidApp** (o `androidMain`), nunca en `commonMain`, para que iOS no lo arrastre. Usa Material 3 Expressive:
  - **Arriba**: back y acciones (derecha) como **connected button groups**.
  - **Abajo**: en vez de `NavigationBar`, un **segmented button group flotante custom**: contenedor tipo píldora semi-opaco, cada destino es un botón píldora de solo icono, y el seleccionado **se alarga (más weight) y cambia de color**.
- **commonMain**: pantallas (`@Composable`), modelos de rutas/tabs, state holders/ViewModels, y descriptores de chrome (título + acciones) para que ambas plataformas rendericen lo mismo. Las pantallas **no** dibujan top bar, bottom bar, back ni `Scaffold`.

Referencia oficial: <https://kotlinlang.org/docs/multiplatform/ios-liquid-glass.html>

```
iosApp (SwiftUI)                         androidApp (Compose, M3 Expressive)
TabView ── Tab ── NavigationStack(path)  AppShell
             .navigationTitle / .toolbar   ├ ExpressiveTopBar  (connected groups)
             └ ComposeView ──┐             ├ contenido (pantalla compartida)
                             │             └ FloatingSegmentedNavBar
                             ▼                         │
                 shared/commonMain: pantallas Compose, rutas, state holders, ScreenChrome
                 shared/iosMain:    fábricas XxxViewController(...) : UIViewController
```

## Flujo de trabajo cuando crees/modifiques la app

1. **Define el contrato compartido** (ver `references/shared-contract.md`):
   - `enum class AppTab` (título, id) y rutas push como `sealed interface AppRoute`.
   - `ScreenChrome` / `ChromeAction` (id, label, `iosSystemImage`) por pantalla.
   - Cada pantalla compartida recibe `contentPadding: PaddingValues` y **callbacks** de navegación (`onOpenDetail(id)`, `onBack()`), nunca un NavController.
   - State holders en commonMain para que las acciones nativas del toolbar (iOS) y de la top bar (Android) muevan el mismo estado.
2. **iosMain**: una fábrica por pantalla `fun HomeViewController(holder, onOpenDetail: (String) -> Unit): UIViewController = ComposeUIViewController { ... }`. Usa tipos simples en la frontera (String, Int, lambdas, clases propias); evita enums/sealed de Kotlin como parámetros si complican Swift.
3. **iOS** (ver `references/ios-liquid-glass.md`): `TabView` con `Tab(...)`, un `NavigationStack(path:)` por tab, `ComposeView` con `.ignoresSafeArea()`, título inline, `.toolbarBackgroundVisibility(.visible, for: .navigationBar)`, acciones en `ToolbarItem(placement: .topBarTrailing)` / `Menu`. Rutas push espejadas en un `enum` Swift `Hashable`.
4. **Android** (ver `references/android-expressive.md`): `MaterialExpressiveTheme`, `AppShell` con `ExpressiveTopBar` (connected button groups) + contenido + `FloatingSegmentedNavBar`, back stack por tab + `BackHandler` (o Navigation 3).
5. **Verifica** con el checklist de abajo.

## Reglas que más se rompen

- **El contenido debe pasar por DEBAJO de las barras** en iOS. Si quitas `.ignoresSafeArea()` o metes `Scaffold`/`safeContentPadding()` en la pantalla compartida, el glass no tiene nada que refractar y se ve gris plano. No lo detecta ningún compilador. El `contentPadding` de la pantalla es lo que deja leer el primer y último ítem.
- **En iOS usa título `.inline` y fondo de nav bar visible.** Un `LazyColumn` de Compose no reporta su offset a SwiftUI: el large title nunca colapsa y `.tabBarMinimizeBehavior(.automatic)` no se dispara. Es una limitación verificada; no la "arregles" desde Compose.
- **Nunca dibujes back button en la pantalla compartida.** En iOS lo pone `NavigationStack` (glass, con swipe-back). En Android lo pone `ExpressiveTopBar`.
- **No pongas chrome de Android en commonMain.** `ExpressiveTopBar`/`FloatingSegmentedNavBar` van en androidApp/androidMain.
- **Íconos**: iOS usa SF Symbols (`systemImage:`); Android usa `ImageVector` (material-icons-extended o Material Symbols importados). El mapeo id → ícono Android vive en androidApp.
- **APIs Expressive son experimentales**: `@OptIn(ExperimentalMaterial3ExpressiveApi::class)`. Requieren material3 de Compose Multiplatform ≥ 1.9 (androidx material3 ≥ 1.4). El repo de referencia usa `org.jetbrains.compose.material3:material3:1.11.0-alpha07` (= androidx 1.5.0-alpha17).
- **Deployment target iOS 26** para Liquid Glass (`IPHONEOS_DEPLOYMENT_TARGET = 26.0`), Xcode 26. Si la app debe soportar < 26, envuelve APIs nuevas en `if #available(iOS 26, *)`; el chrome nativo igual se ve bien (sin glass) en versiones viejas.
- `ButtonGroup(overflowIndicator) { ... }` tiene un `content` **no composable** (usa `clickableItem/toggleableItem/customItem`) y la sobrecarga con contenido composable está **deprecada**. Para los grupos conectados usa `Row(horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween))` + botones con las formas `ButtonGroupDefaults.connected*` (es el patrón de los samples oficiales).

## Checklist de verificación

1. Android compila (`./gradlew :androidApp:assembleDebug`); los tabs cambian; el seleccionado se alarga con animación y cambia de color; el contenido se ve por detrás de la barra flotante; back de sistema hace pop del stack del tab y, en el root, sale de la app.
2. Top bar Android: back (solo si hay a dónde volver) y acciones como grupos conectados; el overflow abre menú.
3. iOS compila contra SDK 26 y la tab bar **refracta** el contenido (prueba: pon temporalmente el fondo del `LazyColumn` en rojo y confirma que sangra detrás de ambas barras).
4. iOS: push desde Compose abre detalle con back nativo glass y swipe-back; el `Menu` del toolbar abre un popup glass.
5. Las acciones del toolbar iOS y de la top bar Android cambian el mismo estado compartido.

## Archivos de referencia

- `references/shared-contract.md` — rutas, tabs, `ScreenChrome`, state holders, pantallas con `contentPadding`, fábricas de iosMain.
- `references/ios-liquid-glass.md` — plantillas SwiftUI: `ComposeView`, `TabView`, `NavigationStack` con push, toolbar/Menu, tab de búsqueda iOS 26.
- `references/android-expressive.md` — código completo de `ConnectedActionGroup`, `ExpressiveTopBar`, `FloatingSegmentedNavBar`, `AppShell`, tema y back stack.
