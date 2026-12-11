import SwiftUI

@main
struct WianTribeMeasureApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(settings)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    enum Tab: Hashable {
        case measure
        case windows
        case rooms
        case saved
    }

    @State private var tab: Tab = .measure

    var body: some View {
        TabView(selection: $tab) {
            MeasureScreen()
                .tabItem { Label("Measure", systemImage: "ruler") }
                .tag(Tab.measure)
            WindowHelperScreen()
                .tabItem { Label("Windows", systemImage: "curtains.closed") }
                .tag(Tab.windows)
            RoomsScreen()
                .tabItem { Label("Rooms", systemImage: "square.split.bottomrightquarter") }
                .tag(Tab.rooms)
            SavedScreen()
                .tabItem { Label("Saved", systemImage: "tray.full") }
                .tag(Tab.saved)
        }
    }
}
