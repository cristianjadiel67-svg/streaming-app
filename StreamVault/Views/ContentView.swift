import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            CatalogView()
                .tabItem {
                    Label("Anime", systemImage: "sparkles.tv")
                }

            RepoSettingsView()
                .tabItem {
                    Label("Repositorios", systemImage: "externaldrive")
                }
        }
        .tint(.pink)
        .preferredColorScheme(.dark)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}
