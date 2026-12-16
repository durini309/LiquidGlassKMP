# Contrato compartido (commonMain + iosMain)

Objetivo: una sola fuente de verdad para tabs, rutas, títulos y acciones, que SwiftUI y Compose-Android renderizan con su chrome nativo.

## 1. Tabs y rutas

```kotlin
// shared/src/commonMain/kotlin/<pkg>/navigation/AppTab.kt
enum class AppTab(val id: String, val title: String) {
    Inbox("inbox", "Inbox"),
    Queue("queue", "Queue"),
    Library("library", "Library"),
    Search("search", "Search");

    companion object {
        fun fromId(id: String): AppTab = entries.first { it.id == id }
    }
}

// Destinos que se "empujan" encima del root de un tab.
sealed interface AppRoute {
    data class AlbumDetail(val albumId: String) : AppRoute
    data object Settings : AppRoute
}
```

- iOS no usa `AppRoute` directamente: espeja las rutas en un `enum` Swift `Hashable` (más simple que envolver objetos Kotlin). Kotlin le comunica la navegación vía callbacks tipados.
- Android sí usa `AppRoute` en su back stack.

## 2. Descriptor de chrome (título + acciones)

```kotlin
// shared/src/commonMain/kotlin/<pkg>/navigation/ScreenChrome.kt
data class ChromeAction(
    val id: String,              // estable; Android mapea id -> ImageVector
    val label: String,           // contentDescription / texto en menú
    val iosSystemImage: String,  // SF Symbol, p.ej. "arrow.up.arrow.down"
    val inOverflow: Boolean = false, // true = va dentro del menú "más"
)

data class ScreenChrome(
    val title: String,
    val actions: List<ChromeAction> = emptyList(),
)
```

Cada pantalla expone su `ScreenChrome` (constante o derivado del estado). Regla de UX: máximo 2–3 acciones visibles; el resto `inOverflow = true` (iOS → `Menu`, Android → último botón del grupo con `DropdownMenu`).

## 3. State holders compartidos

Las acciones de chrome (nativas) y la pantalla (Compose) deben mover el **mismo** estado. Crea un holder por pantalla en commonMain:

```kotlin
class LibraryStateHolder {
    private val _state = MutableStateFlow(LibraryState())
    val state: StateFlow<LibraryState> = _state.asStateFlow()

    val chrome = ScreenChrome(
        title = "Library",
        actions = listOf(
            ChromeAction("sort", "Ordenar", "arrow.up.arrow.down"),
            ChromeAction("filter", "Filtrar", "line.3.horizontal.decrease", inOverflow = true),
        ),
    )

    fun onAction(id: String) = when (id) {
        "sort" -> _state.update { it.copy(sortAscending = !it.sortAscending) }
        "filter" -> { /* ... */ }
        else -> Unit
    }
}
```

Puede ser un `ViewModel` (lifecycle-viewmodel KMP) si la app ya lo usa. En iOS se guarda en `@State` del lado Swift (instancia estable) y se pasa a la fábrica; en Android con `remember {}` / `viewModel {}`.

## 4. Pantallas compartidas

```kotlin
@Composable
fun LibraryScreen(
    holder: LibraryStateHolder,
    onOpenAlbum: (albumId: String) -> Unit,
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues = PaddingValues(),
) {
    val state by holder.state.collectAsStateWithLifecycle()
    LazyColumn(modifier = modifier.fillMaxSize(), contentPadding = contentPadding) { /* ... */ }
}
```

Reglas:
- Sin `Scaffold`, sin top/bottom bar, sin back button, sin `safeContentPadding()`.
- `fillMaxSize()` y dibuja fondo hasta los bordes: el contenido debe pasar detrás de las barras.
- Aplica `contentPadding` al `LazyColumn`/scroll (no como `padding` del contenedor) para que el contenido siga scrolleando por debajo de las barras.
- Navegación solo por callbacks (`onOpenAlbum`, `onBack`).

### Padding en iOS
El Compose view está en `.ignoresSafeArea()` así que ocupa toda la pantalla. El repo de referencia usa valores fijos verificados en simulador iOS 26: `PaddingValues(top = 110.dp, bottom = 120.dp)` (nav bar inline + tab bar flotante). Para pantallas push con la tab bar oculta, baja el bottom (~40.dp). Puedes probar `WindowInsets.safeDrawing.asPaddingValues()`, pero verifica en el simulador que no devuelva 0 antes de confiar en él.

## 5. Fábricas iosMain

```kotlin
// shared/src/iosMain/kotlin/<pkg>/ViewControllers.kt   -> Swift: ViewControllersKt
fun LibraryViewController(
    holder: LibraryStateHolder,
    onOpenAlbum: (String) -> Unit,
): UIViewController = ComposeUIViewController {
    AppTheme { // tema Compose compartido para el contenido
        LibraryScreen(
            holder = holder,
            onOpenAlbum = onOpenAlbum,
            contentPadding = PaddingValues(top = 110.dp, bottom = 120.dp),
        )
    }
}

fun AlbumDetailViewController(albumId: String, onBack: () -> Unit): UIViewController =
    ComposeUIViewController {
        AppTheme { AlbumDetailScreen(albumId, onBack, contentPadding = PaddingValues(top = 110.dp, bottom = 40.dp)) }
    }
```

- Una lambda Kotlin `(String) -> Unit` llega a Swift como `(String) -> Void`.
- Pasa `String`/`Int`/clases propias. Si un enum es necesario, usa su `id: String` + `AppTab.fromId()`. `valueOf` con typo truena en runtime: falla rápido, está bien.
- El nombre del archivo define la clase Swift (`ViewControllers.kt` → `ViewControllersKt`).
- Para tiempo de vida/cancelación, si el holder lanza coroutines, dale un `fun clear()` que Swift llame en `.onDisappear` o usa `ViewModel`.
