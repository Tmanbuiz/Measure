import SwiftUI

/// A single library for measurements, windows and rooms.
struct SavedScreen: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var settings: AppSettings
    @State private var showSettings = false
    @State private var showCreateProject = false
    @State private var projectName = ""

    var body: some View {
        NavigationStack {
            Group {
                if store.measurements.isEmpty && store.windows.isEmpty && store.rooms.isEmpty && store.depthPhotos.isEmpty
                    && store.projects.isEmpty {
                    ContentUnavailableView("Nothing saved yet", systemImage: "tray",
                                           description: Text("Your measurements, windows and room scans show up here."))
                } else {
                    List {
                        if !store.projects.isEmpty {
                            Section("Projects") {
                                ForEach(store.projects) { project in
                                    NavigationLink {
                                        ProjectDetailView(projectID: project.id)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "folder.fill")
                                                .foregroundStyle(Theme.accent)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(project.name).font(.headline)
                                                if store.activeProjectID == project.id {
                                                    Text("Current project")
                                                        .font(.caption).foregroundStyle(.secondary)
                                                }
                                            }
                                        }
                                    }
                                }
                                .onDelete(perform: store.deleteProjects)
                            }
                        }
                        if !store.rooms.isEmpty {
                            Section("Rooms") {
                                ForEach(store.rooms) { room in
                                    NavigationLink {
                                        RoomDetailView(roomID: room.id)
                                    } label: { RoomRow(room: room) }
                                    .contextMenu {
                                        Menu("Move to project") {
                                            Button("No project") { store.moveRoom(room.id, to: nil) }
                                            ForEach(store.projects) { project in
                                                Button(project.name) { store.moveRoom(room.id, to: project.id) }
                                            }
                                        }
                                    }
                                }
                                .onDelete(perform: store.deleteRooms)
                            }
                        }
                        if !store.depthPhotos.isEmpty {
                            Section {
                                ForEach(store.depthPhotos) { photo in
                                    NavigationLink {
                                        DepthPhotoView(photoID: photo.id)
                                    } label: { DepthPhotoRow(record: photo) }
                                    .contextMenu {
                                        Menu("Move to project") {
                                            Button("No project") { store.moveDepthPhoto(photo.id, to: nil) }
                                            ForEach(store.projects) { project in
                                                Button(project.name) { store.moveDepthPhoto(photo.id, to: project.id) }
                                            }
                                        }
                                    }
                                }
                                .onDelete(perform: store.deleteDepthPhotos)
                            } header: {
                                Text("3D photos")
                            } footer: {
                                Text("Open a 3D photo to measure on it.")
                            }
                        }
                        if !store.measurements.isEmpty {
                            Section("Measurements") {
                                ForEach(store.measurements) { record in
                                    NavigationLink {
                                        MeasurementDetailView(recordID: record.id)
                                    } label: {
                                        MeasurementRow(record: record)
                                    }
                                    .contextMenu {
                                        Menu("Move to project") {
                                            Button("No project") { store.moveMeasurement(record.id, to: nil) }
                                            ForEach(store.projects) { project in
                                                Button(project.name) { store.moveMeasurement(record.id, to: project.id) }
                                            }
                                        }
                                    }
                                }
                                .onDelete(perform: store.deleteMeasurements)
                            }
                        }
                        if !store.windows.isEmpty {
                            Section("Windows") {
                                ForEach(store.windows) { window in
                                    NavigationLink {
                                        SavedWindowView(window: window)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(window.name).font(.headline)
                                            Text("\(settings.length(window.measurements.frameWidth)) wide · \(window.preferences.style.localizedTitle)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .contextMenu {
                                        Menu("Move to project") {
                                            Button("No project") { store.moveWindow(window.id, to: nil) }
                                            ForEach(store.projects) { project in
                                                Button(project.name) { store.moveWindow(window.id, to: project.id) }
                                            }
                                        }
                                    }
                                }
                                .onDelete(perform: store.deleteWindows)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        projectName = ""
                        showCreateProject = true
                    } label: { Image(systemName: "folder.badge.plus") }
                        .accessibilityLabel("Create a project")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .alert("New project", isPresented: $showCreateProject) {
                TextField("Project name", text: $projectName)
                Button("Create") { _ = store.createProject(name: projectName) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Future measurements, windows and room scans will be saved to this project until you change it.")
            }
        }
    }
}

struct MeasurementRow: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: AppStore
    let record: MeasurementRecord

    init(record: MeasurementRecord) {
        self.record = record
    }

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let file = record.photoFile, let image = store.photo(named: file) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: record.kind.symbol)
                        .font(.title3)
                        .foregroundStyle(Theme.accent)
                }
            }
            .frame(width: 52, height: 52)
            .background(Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(record.title)
                    .font(.headline)
                Text(valueText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var valueText: String {
        let value = record.kind == .area ? settings.bothAreas(record.value) : settings.bothLengths(record.value)
        if let spread = record.spread, let samples = record.samples {
            return String(localized: "\(value) ± \(settings.length(spread)) (average of \(String(samples)))")
        }
        return value
    }
}

struct MeasurementDetailView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: AppStore
    let recordID: UUID
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var measurementPDF: URL?

    init(recordID: UUID) {
        self.recordID = recordID
    }

    var body: some View {
        if let record = store.measurements.first(where: { $0.id == recordID }) {
            content(record)
        } else {
            ContentUnavailableView("Measurement deleted", systemImage: "trash")
        }
    }

    private func content(_ record: MeasurementRecord) -> some View {
        List {
            if let file = record.photoFile, let image = store.photo(named: file) {
                Section {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
            }
            Section {
                VStack(spacing: 4) {
                    if record.kind == .area {
                        ReadingView(value: settings.area(record.value),
                                    other: settings.otherArea(record.value),
                                    caption: record.kind.localizedTitle)
                    } else {
                        ReadingView(value: settings.length(record.value), other: settings.otherLength(record.value),
                                    caption: record.kind.localizedTitle)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            Section("Details") {
                if let horizontal = record.horizontal {
                    LabeledContent("Across", value: settings.length(horizontal))
                }
                if let vertical = record.vertical {
                    LabeledContent("Up or down", value: settings.length(vertical))
                }
                if let angle = record.angleFromLevel {
                    LabeledContent("Angle from level", value: angle.decimal(1) + "°")
                }
                if let above = record.aboveFloor {
                    LabeledContent("Above the floor", value: settings.length(above))
                }
                if let perimeter = record.perimeter {
                    LabeledContent("Around the edge", value: settings.length(perimeter))
                }
                if let samples = record.samples, let spread = record.spread {
                    LabeledContent("Readings averaged", value: String(samples))
                    LabeledContent("Repeat variation (not accuracy)", value: "± \(settings.length(spread))")
                }
                LabeledContent("Saved on", value: record.date.formatted(date: .long, time: .shortened))
            }
            Section {
                if let file = record.photoFile, let image = store.photo(named: file) {
                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview(record.title, image: Image(uiImage: image))) {
                        Label("Share the photo", systemImage: "photo")
                    }
                }
                if let measurementPDF {
                    ShareLink(item: measurementPDF) {
                        Label("Share measurement report (PDF)", systemImage: "doc.richtext")
                    }
                }
                ShareLink(item: shareText(record)) {
                    Label("Share as text", systemImage: "square.and.arrow.up")
                }
            }
        }
        .navigationTitle(record.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: record.id) {
            measurementPDF = MeasureReport.measurement(record, settings: settings,
                                                       photo: record.photoFile.flatMap(store.photo(named:)))
        }
        .toolbar {
            Button("Rename") {
                newTitle = record.title
                renaming = true
            }
        }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $newTitle)
            Button("Save") {
                let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { store.rename(record, to: trimmed) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func shareText(_ record: MeasurementRecord) -> String {
        var value = record.kind == .area ? settings.bothAreas(record.value) : settings.bothLengths(record.value)
        if let spread = record.spread {
            value += " ± " + settings.length(spread)
        }
        return "\(record.title): \(value)"
    }
}

/// A saved window with its curtain, rod and blind sizes.
struct SavedWindowView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var windowPDF: URL?
    let window: SavedWindow

    init(window: SavedWindow) {
        self.window = window
    }

    var body: some View {
        Form {
            Section("Measurements") {
                LabeledContent("Frame width", value: settings.bothLengths(window.measurements.frameWidth))
                LabeledContent("Top of frame", value: settings.bothLengths(window.measurements.frameTopHeight))
                if let sill = window.measurements.sillHeight {
                    LabeledContent("Sill height", value: settings.bothLengths(sill))
                }
                if let ceiling = window.measurements.ceilingHeight {
                    LabeledContent("Ceiling height", value: settings.bothLengths(ceiling))
                }
                if let heater = window.measurements.heaterTopHeight {
                    LabeledContent("Top of heater", value: settings.bothLengths(heater))
                }
                LabeledContent("Style", value: "\(window.preferences.style.localizedTitle), \(window.preferences.heading.localizedTitle.lowercased())")
            }
            CurtainResultsSections(measurements: window.measurements, preferences: window.preferences)
            Section {
                NavigationLink {
                    WindowHelperForm(savedWindow: window)
                } label: {
                    Label("Edit window measurements and style", systemImage: "pencil")
                }
                if let windowPDF {
                    ShareLink(item: windowPDF) {
                        Label("Share window shopping plan (PDF)", systemImage: "doc.richtext")
                    }
                }
                NavigationLink {
                    ListingCheckView(measurements: window.measurements, preferences: window.preferences)
                } label: {
                    Label("Check a product listing", systemImage: "tag")
                }
            }
        }
        .navigationTitle(window.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: window.id) {
            windowPDF = MeasureReport.window(window, settings: settings)
        }
    }
}
