# Liquid Glass Bottom Navigation Showcase — Design

**Date:** 2026-07-10
**Project:** LiquidGlassPrep (Kotlin Multiplatform + Compose Multiplatform)
**Goal:** A minimal demo app that showcases the iOS 26 Liquid Glass effect on video, with a native SwiftUI tab bar + toolbar menu on iOS and an equivalent Material 3 bottom navigation + dropdown menu on Android. Both platforms share the same Compose Multiplatform screen content.

## Background: is Liquid Glass native or imitated?

**It is genuinely native.** Compose Multiplatform does not draw, approximate, or emulate the Liquid Glass material.

The effect is rendered by iOS 26 itself, and only for **native SwiftUI/UIKit chrome** — specifically `TabView`, `NavigationStack`, toolbars, and `Menu`. There is no Liquid Glass API to call. The system applies the material automatically when those native containers are used.

The consequence for architecture: any UI that should be made of glass must be a **native SwiftUI view**, not a Compose composable. Compose's role inverts from "owns the whole screen" to "renders the content area inside native chrome." Compose is embedded via `ComposeUIViewController` and surfaced to SwiftUI through `UIViewControllerRepresentable`.

Alternatives explicitly rejected for this project:
- Embedding a native `UITabBar` into a Compose-driven hierarchy (interop; more fragile, more code).
- Compose-only imitation libraries such as [AndroidLiquidGlass](https://klibs.io/project/Kyant0/AndroidLiquidGlass) or [Liquid](https://klibs.io/project/FletchMcKee/liquid). These *approximate* the look with shaders. They are not the system effect and will not match Apple's behavior on video.

Reference: <https://kotlinlang.org/docs/multiplatform/ios-liquid-glass.html>

## Scope

**In scope.** Three tabs (Home, Search, Profile). Each tab is a long scrollable list, so that iOS 26's tab-bar minimize-on-scroll animation is visible. Each tab has a toolbar overflow menu. iOS gets a native `TabView` + `NavigationStack` + `Menu`; Android gets Material 3 `NavigationBar` + `TopAppBar` + `DropdownMenu`.

**Out of scope, and why.**
- *Push navigation / detail screens.* The KotlinLang tutorial forwards Compose navigation events into a SwiftUI `NavigationStack` via coordinators, `RouteWrapper`, and `onNavigate`/`onGoBack`/`onSet`/`onActivate` callbacks. That machinery exists so that *pushed detail screens* also get native nav-bar glass. This demo has no detail screens, so none of it is needed. Each tab is one self-contained Compose screen.
- *Route title/subtitle metadata.* The tutorial's `AppRoute.title` / `.subtitle` section exists purely to feed `.navigationTitle()` on pushed destinations. With no pushed destinations, titles are hardcoded in SwiftUI.
- *Pre-iOS-26 fallback.* This is a demo, not a shipping app. `IPHONEOS_DEPLOYMENT_TARGET` is raised to 26.0 and no `#available` branch is written.
- *ViewModels, DI, state management.* Menu actions are inert. This is a visual showcase.

## Architecture

```
┌─ iosApp (SwiftUI, native) ────────────┐   ┌─ androidApp (Compose) ──────┐
│ TabView                                │   │ Scaffold                    │
│  .tabBarMinimizeBehavior(.automatic)   │   │  topBar   = TopAppBar       │
│   ├ Tab → NavigationStack              │   │           + DropdownMenu    │
│   │        .navigationTitle            │   │  bottomBar= NavigationBar   │
│   │        .toolbar { Menu }           │   │  content  = TabScreen(...)  │
│   │        └ ComposeView ──┐           │   └──────────┬──────────────────┘
│   ├ Tab → …                │           │              │
│   └ Tab → …                │           │              │
└────────────────────────────┼──────────┘              │
                             │                          │
                    ┌────────▼──────────────────────────▼───┐
                    │ shared/commonMain                     │
                    │   TabScreen(tab: DemoTab)  @Composable │
                    │   DemoTab enum + sample item data      │
                    └───────────────────────────────────────┘
                             ▲
                    ┌────────┴──────────────┐
                    │ shared/iosMain        │
                    │  TabViewController(   │
                    │    tabName: String    │
                    │  ): UIViewController  │
                    └───────────────────────┘
```

The glass surfaces (tab bar, nav bar, toolbar menu) live **entirely in SwiftUI**. Kotlin knows nothing about them.

## Components

### `shared/commonMain` — `DemoTab.kt`

```kotlin
enum class DemoTab { Home, Search, Profile }
```

Carries a display title and an accent `Color` per tab, so the three lists are visually distinguishable on video. Also exposes `sampleItems(): List<DemoItem>` producing ~30 rows (`DemoItem(title, subtitle)`), deterministic, no randomness.

Rationale for an enum over three separate composables: the screens are identical apart from title and color. One parameterized composable keeps the shared surface to a single function and avoids three near-duplicate files.

### `shared/commonMain` — `TabScreen.kt`

```kotlin
@Composable fun TabScreen(tab: DemoTab, modifier: Modifier = Modifier)
```

A `LazyColumn` of ~30 `Card` rows tinted with `tab.accent`. Critically:
- **No `safeContentPadding()` and no `Scaffold`.** On iOS the SwiftUI `NavigationStack` supplies the safe area, and the Compose view is `.ignoresSafeArea()`-ed so content scrolls *under* the translucent glass bars. That under-scroll is exactly what makes the glass refract — without it there is nothing to see.
- Instead the `LazyColumn` takes `contentPadding` large enough (top ~8.dp, bottom ~96.dp) that the first and last rows can still be read once scrolled clear of the bars.

This is the one place where the iOS and Android hosts disagree: Android's `Scaffold` *does* pass real inner padding. `TabScreen` therefore accepts a `contentPadding: PaddingValues` parameter, defaulted for iOS, and Android passes the `Scaffold`'s.

### `shared/iosMain` — `MainViewController.kt`

Replaces the existing `fun MainViewController() = ComposeUIViewController { App() }` with:

```kotlin
fun TabViewController(tabName: String): UIViewController =
    ComposeUIViewController { TabScreen(DemoTab.valueOf(tabName)) }
```

`tabName: String` rather than the enum itself: Kotlin enums bridge to Objective-C as classes with awkward generated names (`SharedDemoTab.home`). A `String` keyed off `DemoTab.valueOf` keeps the Swift call site readable at the cost of a runtime failure on typo — acceptable for a three-case demo. Swift passes `"Home" | "Search" | "Profile"`.

### `androidApp` — `MainActivity.kt`

A `Scaffold` whose
- `bottomBar` is a Material 3 `NavigationBar` with three `NavigationBarItem`s bound to `var selectedTab by rememberSaveable { mutableStateOf(DemoTab.Home) }`,
- `topBar` is a `TopAppBar` titled `selectedTab.title` with an `IconButton(Icons.Default.MoreVert)` toggling a `DropdownMenu` containing "Sort by Name" / "Sort by Date" / divider / "Filter…",
- `content` is `TabScreen(selectedTab, contentPadding = innerPadding)`.

Menu items call `onClick = { menuExpanded = false }` and nothing else — inert by design.

### `iosApp` — `ContentView.swift`

```swift
struct ComposeView: UIViewControllerRepresentable {
    let tabName: String
    func makeUIViewController(context: Context) -> UIViewController {
        MainViewControllerKt.TabViewController(tabName: tabName)
    }
    func updateUIViewController(_ vc: UIViewController, context: Context) {}
}

struct TabContent: View {
    let tabName: String
    var body: some View {
        NavigationStack {
            ComposeView(tabName: tabName)
                .ignoresSafeArea()
                .navigationTitle(tabName)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Sort by Name", systemImage: "textformat") {}
                            Button("Sort by Date", systemImage: "calendar") {}
                            Divider()
                            Button("Filter…", systemImage: "line.3.horizontal.decrease.circle") {}
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
        }
    }
}

struct ContentView: View {
    @State private var selection = "Home"
    var body: some View {
        TabView(selection: $selection) {
            Tab("Home",    systemImage: "house",             value: "Home")    { TabContent(tabName: "Home") }
            Tab("Search",  systemImage: "magnifyingglass",   value: "Search")  { TabContent(tabName: "Search") }
            Tab("Profile", systemImage: "person.crop.circle",value: "Profile") { TabContent(tabName: "Profile") }
        }
        .tabBarMinimizeBehavior(.automatic)
    }
}
```

Three glass surfaces come out of this for free, with no glass-specific API call:
1. The **floating tab bar**, which visibly refracts the list content passing behind it.
2. The **navigation bar**, pinned visible via `.toolbarBackgroundVisibility(.visible, for: .navigationBar)`.
3. The **toolbar menu** — both the `ellipsis.circle` button and the popup it presents.

### Verified limitation: scroll-driven chrome does not fire

`.tabBarMinimizeBehavior(.automatic)` (tab bar shrinking to a pill on scroll) and large-title
collapse are both driven by a native `UIScrollView` publishing its content offset. The
scrolling here happens inside a Compose `LazyColumn`, which SwiftUI cannot observe. Confirmed
empirically on an iOS 26.5 simulator: after scrolling the Compose list from item 1 to item 19,
the tab bar remained full size and the large title remained expanded, floating over the content.

Consequences, all reflected in the code above:
- The title is set to `.toolbarTitleDisplayMode(.inline)`. A large title would never collapse
  and would overlap the list permanently.
- The nav bar background is pinned visible. Left to itself SwiftUI believes the scroll view is
  forever at its top edge, so the scroll-edge effect keeps the bar fully transparent and the
  inline title renders unreadably over the cards.
- `.tabBarMinimizeBehavior(.automatic)` is retained but is inert; it is left in place because it
  costs nothing and becomes live if a tab is ever given native SwiftUI scrolling content.

There is no public API to drive tab-bar minimization imperatively, so this cannot be worked
around from the Compose side. Glass *refraction* and the glass *menu* work fully; glass
*scroll choreography* requires native scrolling content.

### Build configuration

`iosApp/iosApp.xcodeproj/project.pbxproj`: `IPHONEOS_DEPLOYMENT_TARGET` 18.2 → 26.0 (both Debug and Release). Requires Xcode 26 (26.5 present) and an iOS 26 simulator or device.

No Gradle or `Info.plist` change is required. `composeMultiplatform = "1.11.1"` and `kotlin = "2.4.0"` in the existing version catalog are sufficient; `ComposeUIViewController` is long-standing API.

## Data flow

Unidirectional and trivial. On iOS, SwiftUI owns tab selection; each `Tab` builds its own `NavigationStack` → `ComposeView` → a **fresh** `ComposeUIViewController` per tab. There is no state shared between tabs and no state crossing the Kotlin/Swift boundary in either direction. Toolbar menu taps are absorbed by SwiftUI and never reach Kotlin.

On Android, `MainActivity` owns `selectedTab` and passes it down. Same absence of cross-boundary state.

This is deliberate. The tutorial's bidirectional `onNavigate`/`onActivate` callback plumbing exists only to keep a Compose back stack and a SwiftUI `NavigationStack` in sync; with no back stack there is nothing to sync.

## Error handling

Three failure modes worth naming:

- **`DemoTab.valueOf(tabName)` throws** on a Swift-side typo. Contained to the demo; the three call sites are adjacent and a wrong string fails loudly and immediately on tab open, which is the right behavior for a demo.
- **Building against an iOS < 26 SDK or simulator** fails at compile time on `.tabBarMinimizeBehavior` / `Tab(_:systemImage:value:)`. Deliberate — there is no fallback path, and a silent non-glass render would be worse than a build error.
- **Compose content not scrolling under the bars.** The most likely *silent* failure: if `.ignoresSafeArea()` is dropped, or `TabScreen` reintroduces `safeContentPadding()`/`Scaffold`, the glass has nothing behind it to refract and renders as flat translucent gray. This looks "fine" but defeats the entire demo. Called out here because it is not caught by any compiler or test.

## Testing

No automated tests. The deliverable is a visual effect that only a human eye on an iOS 26 device can verify; a unit test asserting `sampleItems().size == 30` would test nothing that matters.

Manual verification checklist:
1. Android builds and runs; Material bottom nav switches tabs; overflow menu opens. — **verified**
2. iOS builds against the iOS 26 simulator. — **verified** (Xcode 26.5, iOS 26.5 sim)
3. Tab bar is translucent and **refracts the list content behind it** (not flat gray). — **verified**
4. Nav bar renders as glass with an inline title, content scrolling under it. — **verified**
5. Tapping the `ellipsis.circle` toolbar item presents a **glass** popup menu. — *not yet verified;
   needs a human tap on the simulator.*

Item 3 is the one that distinguishes a correct build from a plausible-looking broken one. Verified
by temporarily setting the `LazyColumn` background to solid red and confirming it bled edge-to-edge
behind both bars.

## Build sequence

1. `shared/commonMain`: `DemoTab.kt`, `TabScreen.kt`.
2. `shared/iosMain`: rewrite `MainViewController.kt` → `TabViewController(tabName:)`.
3. `androidApp`: rewrite `MainActivity.kt` with `Scaffold` + `NavigationBar` + `TopAppBar` + `DropdownMenu`. Verify on Android first — it needs no Xcode and proves `TabScreen` renders.
4. Delete the now-unused `App.kt`, `Greeting.kt`, `GreetingUtil.kt`, `Platform*.kt` scaffold and their tests, plus the `compose-multiplatform.xml` drawable.
5. Bump `IPHONEOS_DEPLOYMENT_TARGET` to 26.0.
6. `iosApp/ContentView.swift`: `ComposeView` + `TabContent` + `ContentView`.
7. Run on an iOS 26 simulator; walk the manual checklist.
