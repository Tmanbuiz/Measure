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
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: AppStore
    enum Tab: Hashable { case home, measure, plan, saved }
    @State private var tab: Tab = ScreenshotScene.current?.tab ?? .home

    var body: some View {
        TabView(selection: $tab) {
            DashboardScreen(onMeasure: { tab = .measure },
                            onPlan: { tab = .plan },
                            onLibrary: { tab = .saved })
                .tabItem { Label("Home", systemImage: "house") }.tag(Tab.home)
            MeasureScreen()
                .tabItem { Label("Measure", systemImage: "ruler") }.tag(Tab.measure)
            Group {
                if let scene = ScreenshotScene.current {
                    switch scene {
                    case .windows, .curtains, .listing: ScreenshotWindowsView(scene: scene)
                    case .rooms: NavigationStack { RoomDetailView(roomID: SampleData.livingRoom.id) }
                    case .saved, .tutorial: PlanHubScreen()
                    }
                } else {
                    PlanHubScreen()
                }
            }
            .tabItem { Label("Plan", systemImage: "square.grid.2x2") }.tag(Tab.plan)
            SavedScreen()
                .tabItem { Label("Library", systemImage: "square.stack.3d.up") }.tag(Tab.saved)
        }
        .fullScreenCover(isPresented: Binding(
            get: { !settings.hasSeenTutorial },
            set: { if !$0 { settings.hasSeenTutorial = true } }
        )) { OnboardingView() }
        .alert("Storage problem", isPresented: Binding(
            get: { store.storageError != nil },
            set: { if !$0 { store.clearStorageError() } }
        )) {
            Button("OK", role: .cancel) { store.clearStorageError() }
        } message: {
            Text(store.storageError ?? "")
        }
    }
}
