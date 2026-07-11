import UIKit
import SwiftUI
import Shared

struct ComposeView: UIViewControllerRepresentable {
    let tabName: String

    func makeUIViewController(context: Self.Context) -> UIViewController {
        MainViewControllerKt.TabViewController(tabName: tabName)
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Self.Context) {}
}

struct TabContent: View {
    let tabName: String

    var body: some View {
        NavigationStack {
            ComposeView(tabName: tabName)
                .ignoresSafeArea()
                .navigationTitle(tabName)
                .toolbarTitleDisplayMode(.inline)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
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
            Tab("Home", systemImage: "house", value: "Home") {
                TabContent(tabName: "Home")
            }
            Tab("Search", systemImage: "magnifyingglass", value: "Search") {
                TabContent(tabName: "Search")
            }
            Tab("Profile", systemImage: "person.crop.circle", value: "Profile") {
                TabContent(tabName: "Profile")
            }
        }
        // Inactive while the tab hosts Compose content: minimize-on-scroll is driven by a
        // native UIScrollView's offset, which a Compose LazyColumn never reports.
        .tabBarMinimizeBehavior(.automatic)
    }
}
