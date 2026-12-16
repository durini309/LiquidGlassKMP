# Android: chrome Material 3 Expressive

Todo este código vive en **androidApp** (o `shared/src/androidMain`), nunca en `commonMain`.

Diseño objetivo:
- **Top bar**: back a la izquierda (si hay a dónde volver) y acciones a la derecha, cada lado como **connected button group** (botones tonales pegados, extremos redondos, separación de 2dp, se deforman al presionar).
- **Bottom bar**: **segmented button group flotante custom** en vez de `NavigationBar`: píldora contenedora semi-opaca con sombra, un botón píldora de solo icono por destino; el seleccionado **se alarga** (más weight, animado con spring) y **cambia de color** (p. ej. lavanda `primaryContainer` sobre gris oscuro).
- El contenido pasa por **detrás** de ambas barras (igual que en iOS), con `contentPadding` para que se lea el primer/último ítem.

API verificada contra `org.jetbrains.compose.material3:material3:1.11.0-alpha07` (androidx 1.5.0-alpha17): `ButtonGroupDefaults.ConnectedSpaceBetween`, `connectedLeadingButtonShape/PressShape`, `connectedTrailingButtonShape/PressShape`, `connectedMiddleButtonPressShape`, `IconButtonShapes`, `FilledTonalIconButton(onClick, shapes, ...)`, `ToggleButton`, `ToggleButtonShapes`, `ToggleButtonDefaults.toggleButtonColors`, `MaterialExpressiveTheme`.

## 0. Dependencias

```toml
# libs.versions.toml
material3 = "1.11.0-alpha07"            # CMP material3 con Expressive (>= 1.9 mínimo)
androidx-materialIconsExtended = "1.7.8"
compose-material3 = { module = "org.jetbrains.compose.material3:material3", version.ref = "material3" }
androidx-material-iconsExtended = { module = "androidx.compose.material:material-icons-extended", version.ref = "androidx-materialIconsExtended" }
```

`material-icons-core` no trae `Inbox`, `QueueMusic`, `LibraryMusic`, etc. Usa `material-icons-extended` (pesado; activa R8 en release) o importa Material Symbols como vector drawables.

## 1. Tema

```kotlin
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun AndroidAppTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val context = LocalContext.current
    val colors = when {
        Build.VERSION.SDK_INT >= 31 && dark -> dynamicDarkColorScheme(context)
        Build.VERSION.SDK_INT >= 31 -> dynamicLightColorScheme(context)
        dark -> darkColorScheme()
        else -> expressiveLightColorScheme()
    }
    MaterialExpressiveTheme(colorScheme = colors, content = content)
}
```

`MaterialExpressiveTheme` activa el `motionScheme` expressive (springs) que usan los componentes.

## 2. Mapeo de íconos (id de `ChromeAction` / `AppTab` → ImageVector)

```kotlin
val AppTab.icon: ImageVector
    get() = when (this) {
        AppTab.Inbox -> Icons.Outlined.Inbox
        AppTab.Queue -> Icons.AutoMirrored.Filled.QueueMusic
        AppTab.Library -> Icons.Outlined.LibraryMusic
        AppTab.Search -> Icons.Outlined.Search
    }

fun chromeIcon(id: String): ImageVector = when (id) {
    "sort" -> Icons.AutoMirrored.Filled.Sort
    "filter" -> Icons.Outlined.FilterList
    else -> Icons.Outlined.Circle
}
```

## 3. ConnectedActionGroup (base de la top bar)

```kotlin
data class GroupAction(val id: String, val label: String, val icon: ImageVector)

/**
 * Connected button group de íconos (M3 Expressive). Un solo ítem -> botón redondo.
 * Si [overflow] no está vacío se agrega un botón "más" al final que abre un DropdownMenu.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun ConnectedActionGroup(
    actions: List<GroupAction>,
    onAction: (id: String) -> Unit,
    modifier: Modifier = Modifier,
    overflow: List<GroupAction> = emptyList(),
    buttonSize: DpSize = DpSize(width = 52.dp, height = 48.dp),
    colors: IconButtonColors = IconButtonDefaults.filledTonalIconButtonColors(),
) {
    var menuOpen by remember { mutableStateOf(false) }
    val more = GroupAction(id = "__overflow__", label = "Más opciones", icon = Icons.Default.MoreVert)
    val items = if (overflow.isEmpty()) actions else actions + more
    if (items.isEmpty()) return

    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        items.forEachIndexed { index, item ->
            val shapes = when {
                items.size == 1 -> IconButtonShapes(shape = CircleShape, pressedShape = RoundedCornerShape(16.dp))
                index == 0 -> IconButtonShapes(
                    shape = ButtonGroupDefaults.connectedLeadingButtonShape,
                    pressedShape = ButtonGroupDefaults.connectedLeadingButtonPressShape,
                )
                index == items.lastIndex -> IconButtonShapes(
                    shape = ButtonGroupDefaults.connectedTrailingButtonShape,
                    pressedShape = ButtonGroupDefaults.connectedTrailingButtonPressShape,
                )
                else -> IconButtonShapes(
                    shape = ShapeDefaults.Small,
                    pressedShape = ButtonGroupDefaults.connectedMiddleButtonPressShape,
                )
            }
            Box {
                FilledTonalIconButton(
                    onClick = { if (item === more) menuOpen = true else onAction(item.id) },
                    shapes = shapes,
                    colors = colors,
                    modifier = Modifier.size(buttonSize),
                ) {
                    Icon(item.icon, contentDescription = item.label)
                }
                if (item === more) {
                    DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                        overflow.forEach { action ->
                            DropdownMenuItem(
                                text = { Text(action.label) },
                                leadingIcon = { Icon(action.icon, contentDescription = null) },
                                onClick = { menuOpen = false; onAction(action.id) },
                            )
                        }
                    }
                }
            }
        }
    }
}
```

Para una selección (p. ej. filtros "Día / Semana / Mes" dentro de una pantalla) usa el mismo `Row` con `ToggleButton` y `ButtonGroupDefaults.connectedLeadingButtonShapes() / connectedMiddleButtonShapes() / connectedTrailingButtonShapes()` (devuelven `ToggleButtonShapes`, el seleccionado se vuelve píldora completa).

## 4. ExpressiveTopBar

```kotlin
@Composable
fun ExpressiveTopBar(
    chrome: ScreenChrome,
    canGoBack: Boolean,
    onBack: () -> Unit,
    onAction: (id: String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val bg = MaterialTheme.colorScheme.background
    Row(
        modifier = modifier
            .fillMaxWidth()
            // Scrim en degradado: el contenido se intuye por detrás sin perder legibilidad.
            .background(Brush.verticalGradient(listOf(bg, bg.copy(alpha = 0.85f), bg.copy(alpha = 0f))))
            .statusBarsPadding()
            .height(TopBarHeight)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (canGoBack) {
            ConnectedActionGroup(
                actions = listOf(GroupAction("back", "Atrás", Icons.AutoMirrored.Filled.ArrowBack)),
                onAction = { onBack() },
            )
        }
        Text(
            text = chrome.title,
            style = MaterialTheme.typography.titleLarge,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        ConnectedActionGroup(
            actions = chrome.actions.filterNot { it.inOverflow }.map { GroupAction(it.id, it.label, chromeIcon(it.id)) },
            overflow = chrome.actions.filter { it.inOverflow }.map { GroupAction(it.id, it.label, chromeIcon(it.id)) },
            onAction = onAction,
        )
    }
}

val TopBarHeight = 64.dp
```

Si el back debe ir conectado con otra acción a la izquierda (p. ej. back + cerrar), pásalas juntas en el primer `ConnectedActionGroup`.

## 5. FloatingSegmentedNavBar (bottom navigation)

```kotlin
/**
 * Bottom navigation tipo segmented button group flotante:
 * - contenedor píldora semi-opaco con sombra
 * - cada destino es una píldora de solo icono
 * - el seleccionado se alarga (weight animado) y cambia de color
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun <T> FloatingSegmentedNavBar(
    items: List<T>,
    selected: T,
    onSelect: (T) -> Unit,
    icon: (T) -> ImageVector,
    label: (T) -> String,
    modifier: Modifier = Modifier,
    showSelectedLabel: Boolean = false,
    selectedWeight: Float = 2.2f,
    itemHeight: Dp = 60.dp,
    containerColor: Color = MaterialTheme.colorScheme.surfaceContainerHighest.copy(alpha = 0.88f),
    itemColor: Color = MaterialTheme.colorScheme.surfaceContainerLow,
    itemContentColor: Color = MaterialTheme.colorScheme.onSurface,
    selectedItemColor: Color = MaterialTheme.colorScheme.primaryContainer,
    selectedItemContentColor: Color = MaterialTheme.colorScheme.onPrimaryContainer,
) {
    Surface(
        modifier = modifier,
        shape = CircleShape,
        color = containerColor,
        shadowElevation = 8.dp,
    ) {
        Row(
            modifier = Modifier.padding(6.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            items.forEach { item ->
                val isSelected = item == selected
                val weight by animateFloatAsState(
                    targetValue = if (isSelected) selectedWeight else 1f,
                    animationSpec = spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow),
                    label = "navItemWeight",
                )
                ToggleButton(
                    checked = isSelected,
                    onCheckedChange = { onSelect(item) },   // re-tap en el seleccionado = pop to root
                    modifier = Modifier.weight(weight).height(itemHeight),
                    shapes = ToggleButtonShapes(
                        shape = CircleShape,
                        pressedShape = RoundedCornerShape(20.dp), // pequeño "squish" expressive
                        checkedShape = CircleShape,
                    ),
                    colors = ToggleButtonDefaults.toggleButtonColors(
                        containerColor = itemColor,
                        contentColor = itemContentColor,
                        checkedContainerColor = selectedItemColor,
                        checkedContentColor = selectedItemContentColor,
                    ),
                    elevation = null,
                    contentPadding = PaddingValues(horizontal = 12.dp),
                ) {
                    Icon(icon(item), contentDescription = label(item), modifier = Modifier.size(26.dp))
                    AnimatedVisibility(visible = showSelectedLabel && isSelected) {
                        Text(label(item), modifier = Modifier.padding(start = 8.dp), maxLines = 1)
                    }
                }
            }
        }
    }
}
```

Ajustes de look:
- Más/menos alargamiento → `selectedWeight` (2–2.5 se parece a la referencia).
- Fondo más o menos opaco → alpha de `containerColor` (0.8–0.92). Para blur real detrás de la barra (API 31+) puedes añadir una capa con `Modifier.blur` sobre una copia del contenido, pero no es necesario para el look.
- Colores fijos de marca: pasa `selectedItemColor = Color(0xFFCBC3FF)` etc.

## 6. AppShell: back stack por tab + layout flotante

```kotlin
@Composable
fun AppShell() {
    var selectedTab by rememberSaveable { mutableStateOf(AppTab.Inbox) }
    // Un back stack por tab (cada tab conserva su historial al cambiar).
    val backStacks = remember { AppTab.entries.associateWith { mutableStateListOf<AppRoute>() } }
    val stack = backStacks.getValue(selectedTab)
    val currentRoute = stack.lastOrNull()

    // State holders a nivel shell para que sobrevivan al cambio de tab.
    val libraryHolder = remember { LibraryStateHolder() }

    BackHandler(enabled = stack.isNotEmpty()) { stack.removeLastOrNull() }

    val chrome: ScreenChrome = when (currentRoute) {
        null -> when (selectedTab) {
            AppTab.Library -> libraryHolder.chrome
            else -> ScreenChrome(selectedTab.title)
        }
        is AppRoute.AlbumDetail -> ScreenChrome("Album")
        AppRoute.Settings -> ScreenChrome("Settings")
    }
    val onAction: (String) -> Unit = { id ->
        if (currentRoute == null && selectedTab == AppTab.Library) libraryHolder.onAction(id)
    }

    val systemTop = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val systemBottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val showNavBar = currentRoute == null
    val contentPadding = PaddingValues(
        top = systemTop + TopBarHeight,
        bottom = systemBottom + if (showNavBar) 72.dp + 24.dp else 16.dp,
    )

    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        AnimatedContent(
            targetState = selectedTab to currentRoute,
            label = "screen",
        ) { (tab, route) ->
            when (route) {
                null -> when (tab) {
                    AppTab.Library -> LibraryScreen(
                        holder = libraryHolder,
                        onOpenAlbum = { id -> backStacks.getValue(tab).add(AppRoute.AlbumDetail(id)) },
                        contentPadding = contentPadding,
                    )
                    else -> PlaceholderScreen(tab.title, contentPadding = contentPadding)
                }
                is AppRoute.AlbumDetail -> AlbumDetailScreen(
                    albumId = route.albumId,
                    onBack = { backStacks.getValue(tab).removeLastOrNull() },
                    contentPadding = contentPadding,
                )
                AppRoute.Settings -> SettingsScreen(contentPadding = contentPadding)
            }
        }

        ExpressiveTopBar(
            chrome = chrome,
            canGoBack = stack.isNotEmpty(),
            onBack = { stack.removeLastOrNull() },
            onAction = onAction,
            modifier = Modifier.align(Alignment.TopCenter),
        )

        AnimatedVisibility(
            visible = showNavBar,
            enter = slideInVertically { it } + fadeIn(),
            exit = slideOutVertically { it } + fadeOut(),
            modifier = Modifier.align(Alignment.BottomCenter),
        ) {
            FloatingSegmentedNavBar(
                items = AppTab.entries,
                selected = selectedTab,
                onSelect = { tab ->
                    if (tab == selectedTab) backStacks.getValue(tab).clear() // re-tap = pop to root
                    else selectedTab = tab
                },
                icon = { it.icon },
                label = { it.title },
                modifier = Modifier
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 12.dp)
                    .fillMaxWidth(),
            )
        }
    }
}
```

En `MainActivity`: `enableEdgeToEdge()` antes de `super.onCreate`, luego `setContent { AndroidAppTheme { AppShell() } }`.

Notas:
- `BackHandler` viene de `androidx.activity.compose`. En el root del tab el back de sistema sale de la app (o, si prefieres, vuelve al primer tab: `BackHandler(selectedTab != AppTab.Inbox) { selectedTab = AppTab.Inbox }`).
- El back stack con `mutableStateListOf` no sobrevive a la muerte del proceso. Si lo necesitas, usa **Navigation 3** (`androidx.navigation3`: `rememberNavBackStack` + `NavDisplay(backStack, onBack, entryProvider)`) con rutas `@Serializable : NavKey`, uno por tab; el chrome de arriba no cambia.
- Para apps grandes, mueve `chrome`/`onAction`/`when` a una función `screenFor(tab, route)` que devuelva `(ScreenChrome, onAction, @Composable content)`.
