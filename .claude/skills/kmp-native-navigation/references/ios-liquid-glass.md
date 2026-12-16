# iOS: chrome SwiftUI nativo con Liquid Glass

Todo lo que debe ser glass (tab bar, nav bar, back, acciones, menús) es SwiftUI. Kotlin no sabe que existe.

## 1. Puente Compose → SwiftUI

```swift
import SwiftUI
import UIKit
import Shared

/// Envuelve cualquier UIViewController creado en iosMain.
struct ComposeView: UIViewControllerRepresentable {
    let make: () -> UIViewController

    func makeUIViewController(context: Context) -> UIViewController { make() }
    func updateUIViewController(_ vc: UIViewController, context: Context) {}
}
```

`makeUIViewController` se llama una vez por aparición de la vista: no recrees holders ahí, recíbelos ya creados (`@State`).

## 2. Modificadores de pantalla (glass correcto con contenido Compose)

```swift
extension View {
    /// Aplica a TODO ComposeView que vive en un NavigationStack.
    func composeScreen(title: String) -> some View {
        self
            .ignoresSafeArea()                                   // contenido pasa DEBAJO del glass
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)                   // large title nunca colapsaría
            .toolbarBackgroundVisibility(.visible, for: .navigationBar) // si no, título ilegible
    }
}
```

## 3. Acciones del toolbar desde `ScreenChrome`

```swift
struct ChromeToolbar: ToolbarContent {
    let chrome: ScreenChrome
    let onAction: (String) -> Void

    var body: some ToolbarContent {
        let visible = chrome.actions.filter { !$0.inOverflow }
        let overflow = chrome.actions.filter { $0.inOverflow }

        ToolbarItemGroup(placement: .topBarTrailing) {
            ForEach(visible, id: \.id) { action in
                Button(action.label, systemImage: action.iosSystemImage) { onAction(action.id) }
            }
            if !overflow.isEmpty {
                Menu {
                    ForEach(overflow, id: \.id) { action in
                        Button(action.label, systemImage: action.iosSystemImage) { onAction(action.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
    }
}
```

En iOS 26 los ítems de un `ToolbarItemGroup` se agrupan en una sola cápsula glass automáticamente. Usa `ToolbarSpacer(.fixed)` (iOS 26) si quieres separarlos en cápsulas distintas.

## 4. Tab con NavigationStack y push desde Compose

```swift
enum LibraryDestination: Hashable {
    case album(id: String)
    case settings
}

struct LibraryTab: View {
    @State private var holder = LibraryStateHolder()
    @State private var path: [LibraryDestination] = []

    var body: some View {
        NavigationStack(path: $path) {
            ComposeView {
                ViewControllersKt.LibraryViewController(
                    holder: holder,
                    onOpenAlbum: { id in path.append(.album(id: id)) }
                )
            }
            .composeScreen(title: holder.chrome.title)
            .toolbar { ChromeToolbar(chrome: holder.chrome, onAction: holder.onAction) }
            .navigationDestination(for: LibraryDestination.self) { destination in
                switch destination {
                case .album(let id):
                    ComposeView {
                        ViewControllersKt.AlbumDetailViewController(
                            albumId: id,
                            onBack: { if !path.isEmpty { path.removeLast() } }
                        )
                    }
                    .composeScreen(title: "Album")
                    .toolbar(.hidden, for: .tabBar)   // opcional: oculta tab bar en detalle
                case .settings:
                    ComposeView { ViewControllersKt.SettingsViewController() }
                        .composeScreen(title: "Settings")
                }
            }
        }
    }
}
```

- El back button glass y el swipe-back los da `NavigationStack`. La pantalla Compose **no** dibuja back.
- Si Compose necesita volver por su cuenta (p. ej. tras guardar), usa el callback `onBack` que hace `path.removeLast()`.
- Si `holder.onAction` no compila como referencia de método, usa `{ holder.onAction(id: $0) }`.
- Si el título depende de estado Kotlin (`StateFlow`), observa el flow en Swift (SKIE o un wrapper `ObservableObject`) o mantén el título estático.

## 5. Raíz: TabView

```swift
struct ContentView: View {
    @State private var selection = "inbox"

    var body: some View {
        TabView(selection: $selection) {
            Tab("Inbox", systemImage: "tray", value: "inbox") { InboxTab() }
            Tab("Queue", systemImage: "music.note.list", value: "queue") { QueueTab() }
            Tab("Library", systemImage: "square.stack", value: "library") { LibraryTab() }
            // iOS 26: el rol .search lo separa en su propio botón glass a la derecha.
            Tab("Search", systemImage: "magnifyingglass", value: "search", role: .search) { SearchTab() }
        }
        // Inerte con contenido Compose (LazyColumn no reporta offset a SwiftUI); se deja porque no cuesta nada.
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
```

- Usa los `id` de `AppTab` como `value` para mantener consistencia con Android.
- Un `NavigationStack` **por tab** (dentro del `Tab`), nunca uno envolviendo el `TabView`.

## 6. Configuración del proyecto

- `IPHONEOS_DEPLOYMENT_TARGET = 26.0` en Debug y Release (o `#available` si debes soportar menos).
- Xcode 26 / SDK iOS 26, simulador iOS 26.
- Framework `Shared` estático (`isStatic = true`) como en la plantilla KMP.

## Limitaciones conocidas

- Minimizar la tab bar al scrollear y colapsar large titles dependen de un `UIScrollView` nativo; un `LazyColumn` de Compose no los dispara y no hay API pública para forzarlo.
- La refracción del glass y los menús glass funcionan al 100%.
- Si un tab necesita esa coreografía de scroll, haz ese tab con una `List`/`ScrollView` SwiftUI nativa.
