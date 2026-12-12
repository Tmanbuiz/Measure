import SwiftUI

/// A named local space for measurements, window plans and room scans.
struct ProjectDetailView: View {
    @EnvironmentObject private var store: AppStore
    let projectID: UUID
    @State private var showRename = false
    @State private var newName = ""

    var body: some View {
        if let project = store.projects.first(where: { $0.id == projectID }) {
            List {
                Section {
                    if store.activeProjectID == projectID {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("New work will be saved here", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(Theme.accent)
                            Button("Stop using this project for new work") { store.selectProject(nil) }
                                .font(.footnote)
                        }
                    } else {
                        Button {
                            store.selectProject(projectID)
                        } label: {
                            Label("Use for new measurements", systemImage: "checkmark.circle")
                        }
                    }
                }
                let measurements = store.measurements.filter { $0.projectID == projectID }
                let windows = store.windows.filter { $0.projectID == projectID }
                let rooms = store.rooms.filter { $0.projectID == projectID }
                let photos = store.depthPhotos.filter { $0.projectID == projectID }
                if !rooms.isEmpty {
                    Section("Rooms") {
                        ForEach(rooms) { room in
                            NavigationLink { RoomDetailView(roomID: room.id) } label: { RoomRow(room: room) }
                        }
                    }
                }
                if !photos.isEmpty {
                    Section("3D photos") {
                        ForEach(photos) { photo in
                            NavigationLink { DepthPhotoView(photoID: photo.id) } label: { DepthPhotoRow(record: photo) }
                        }
                    }
                }
                if !measurements.isEmpty {
                    Section("Measurements") {
                        ForEach(measurements) { record in
                            NavigationLink { MeasurementDetailView(recordID: record.id) } label: {
                                MeasurementRow(record: record)
                            }
                        }
                    }
                }
                if !windows.isEmpty {
                    Section("Windows") {
                        ForEach(windows) { window in
                            NavigationLink { SavedWindowView(window: window) } label: {
                                Label(window.name, systemImage: "curtains.closed")
                            }
                        }
                    }
                }
                if rooms.isEmpty && windows.isEmpty && measurements.isEmpty && photos.isEmpty {
                    Section {
                        ContentUnavailableView("No work in this project yet", systemImage: "folder",
                                               description: Text("Make this the current project, then measure or scan."))
                    }
                }
            }
            .navigationTitle(project.name)
            .toolbar {
                Button("Rename") {
                    newName = project.name
                    showRename = true
                }
            }
            .alert("Rename project", isPresented: $showRename) {
                TextField("Project name", text: $newName)
                Button("Save") { store.renameProject(projectID, to: newName) }
                Button("Cancel", role: .cancel) {}
            }
        } else {
            ContentUnavailableView("Project not found", systemImage: "folder.badge.questionmark")
        }
    }
}
