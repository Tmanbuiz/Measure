import SwiftUI

/// A short introduction shown the first time the app opens.
struct OnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var page = 0

    private struct Page: Identifiable {
        let id: Int
        let symbol: String
        let title: String
        let text: String
    }

    private let pages: [Page] = [
        Page(id: 0, symbol: "ruler",
             title: String(localized: "Measure with your camera"),
             text: String(localized: "Point the dot at a surface and tap + at each end. On iPhone Pro models, the LiDAR sensor makes readings more precise.")),
        Page(id: 1, symbol: "scope",
             title: String(localized: "Watch the colour"),
             text: String(localized: "Green means a stable sensor reading, yellow is OK, red is rough. It does not guarantee an exact measurement. The dot snaps onto edges and corners, and the magnifier shows exactly where it will land.")),
        Page(id: 2, symbol: "curtains.closed",
             title: String(localized: "Plan curtains and blinds"),
             text: String(localized: "Measure a window to get the curtain length, rod size and how many panels to buy, or check a size from a shop.")),
        Page(id: 3, symbol: "square.split.bottomrightquarter",
             title: String(localized: "Scan rooms, test furniture"),
             text: String(localized: "Walk around a room for a floor plan you can share as a PDF. Use Fit to see a life-size sofa or bed before you buy it."))
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { finish() }
                    .padding()
            }
            TabView(selection: $page) {
                ForEach(pages) { item in
                    VStack(spacing: 24) {
                        Spacer()
                        Image(systemName: item.symbol)
                            .font(.system(size: 72, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(height: 100)
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(.title.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(item.text)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                        Spacer()
                        Spacer()
                    }
                    .tag(item.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    finish()
                }
            } label: {
                Text(page < pages.count - 1 ? String(localized: "Next") : String(localized: "Start measuring"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func finish() {
        settings.hasSeenTutorial = true
    }
}
