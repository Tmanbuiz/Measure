import SwiftUI

/// A purpose-led start screen: one obvious action and easy access to the rest of the app.
struct DashboardScreen: View {
    @EnvironmentObject private var store: AppStore
    @State private var showingSettings = false
    let onMeasure: () -> Void
    let onLibrary: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("WIANTRIBE  /  MEASURE")
                        .font(.caption.weight(.heavy)).tracking(2)
                        .foregroundStyle(Theme.accent)
                    Text("Your space.\nYour plans.")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("Measure, plan, and check what fits—without the guesswork.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let project = store.activeProject {
                        Label("Saving to: \(project.name)", systemImage: "folder.fill")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(Theme.accent)
                            .background(Theme.accent.opacity(0.10), in: Capsule())
                    }

                    Button(action: onMeasure) {
                        VStack(alignment: .leading, spacing: 14) {
                            Image(systemName: "viewfinder")
                                .font(.largeTitle).foregroundStyle(Theme.accent)
                            Text("Quick measure")
                                .font(.title2.weight(.bold)).foregroundStyle(.white)
                            Text("Point your camera. Tap to measure.")
                                .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                            Label("Start measuring", systemImage: "arrow.right")
                                .font(.headline)
                                .foregroundStyle(Color(red: 0.06, green: 0.17, blue: 0.18))
                                .padding(.horizontal, 16).padding(.vertical, 10)
                                .background(Theme.accent, in: Capsule())
                        }
                        .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
                        .padding(22)
                        .background(LinearGradient(
                            colors: [Color(red: 0.06, green: 0.16, blue: 0.21),
                                     Color(red: 0.09, green: 0.31, blue: 0.32)],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 25))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start measuring")

                    Text("What would you like to do?")
                        .font(.title3.weight(.bold))
                    HStack(spacing: 12) {
                        NavigationLink {
                            WindowHelperForm()
                        } label: {
                            dashboardTile("curtains.closed", "Plan windows", "Curtains & blinds")
                        }
                        NavigationLink {
                            RoomsScreen()
                        } label: {
                            dashboardTile("square.dashed", "Scan a room", "Floor plans")
                        }
                    }
                    .buttonStyle(.plain)
                    NavigationLink {
                        PassageCheckView()
                    } label: {
                        Label("Will it get through the door?", systemImage: "door.left.hand.open")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))
                    }
                    .buttonStyle(.plain)

                    HStack {
                        Text("Your work").font(.title3.weight(.bold))
                        Spacer()
                        Button("View library", action: onLibrary)
                    }
                    HStack(spacing: 10) {
                        countCard(store.measurements.count, "Measurements")
                        countCard(store.windows.count, "Windows")
                        countCard(store.rooms.count, "Rooms")
                    }
                    Label("Check important dimensions with a tape measure before ordering made-to-measure items.",
                          systemImage: "checkmark.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    private func dashboardTile(_ symbol: String, _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.title2).foregroundStyle(Theme.accent)
            Spacer(minLength: 0)
            Text(title).font(.headline).foregroundStyle(.primary)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 125, alignment: .leading)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))
        .accessibilityElement(children: .combine)
    }

    private func countCard(_ number: Int, _ name: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(number.formatted()).font(.title2.weight(.bold)).monospacedDigit()
            Text(name).font(.caption).lineLimit(1)
                .minimumScaleFactor(0.75).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
    }
}

/// Collects planning jobs in one place instead of giving each one a permanent tab.
struct PlanHubScreen: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Plan your space")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("Choose a task; Measure will guide you through the measurements.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    NavigationLink {
                        WindowHelperForm()
                    } label: {
                        planTile("curtains.closed", "Windows & curtains",
                                 "Measure a window, choose a style and check what to buy.")
                    }
                    NavigationLink {
                        RoomsScreen()
                    } label: {
                        planTile("square.split.bottomrightquarter", "Room scans",
                                 "Create a floor plan, measure walls and plan scanned windows.")
                    }
                    NavigationLink {
                        PassageCheckView()
                    } label: {
                        planTile("door.left.hand.open", "Will it get through?",
                                 "Check a sofa, bed or fridge against a doorway and the turn from the hallway.")
                    }
                    Label("Furniture fit is available in Measure → Fit.",
                          systemImage: "shippingbox")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Plan")
        }
    }

    private func planTile(_ symbol: String, _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title2).foregroundStyle(Theme.accent)
                .frame(width: 52, height: 52)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .foregroundStyle(.primary)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}
