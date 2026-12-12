import SwiftUI
import UIKit

/// Saved measurements, windows and rooms, kept as small JSON files in the app's own folder.
final class AppStore: ObservableObject {
    @Published private(set) var measurements: [MeasurementRecord] = []
    @Published private(set) var windows: [SavedWindow] = []
    @Published private(set) var rooms: [RoomRecord] = []
    @Published private(set) var depthPhotos: [DepthPhotoRecord] = []
    @Published private(set) var projects: [MeasureProject] = []
    @Published private(set) var activeProjectID: UUID?
    @Published private(set) var storageError: String?
    private var protectedFiles = Set<String>()

    func clearStorageError() { storageError = nil }

    let folder: URL
    /// True for App Store screenshots: shows sample data and never writes to disk.
    private let isSample: Bool

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        folder = documents ?? FileManager.default.temporaryDirectory
        isSample = ScreenshotScene.current != nil
        if isSample {
            measurements = SampleData.measurements
            windows = SampleData.windows
            rooms = [SampleData.livingRoom]
            return
        }
        measurements = load("measurements.json") ?? []
        windows = load("windows.json") ?? []
        rooms = load("rooms.json") ?? []
        depthPhotos = load("depthPhotos.json") ?? []
        projects = load("projects.json") ?? []
        if let text = UserDefaults.standard.string(forKey: "activeMeasureProject"),
           let id = UUID(uuidString: text), projects.contains(where: { $0.id == id }) {
            activeProjectID = id
        }
    }

    var activeProject: MeasureProject? {
        projects.first { $0.id == activeProjectID }
    }

    func selectProject(_ id: UUID?) {
        guard id == nil || projects.contains(where: { $0.id == id }) else { return }
        activeProjectID = id
        UserDefaults.standard.set(id?.uuidString, forKey: "activeMeasureProject")
    }

    @discardableResult
    func createProject(name: String) -> Bool {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        let project = MeasureProject(name: title)
        projects.insert(project, at: 0)
        guard save(projects, to: "projects.json") else {
            projects.removeAll { $0.id == project.id }
            return false
        }
        selectProject(project.id)
        return true
    }

    func renameProject(_ id: UUID, to name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let index = projects.firstIndex(where: { $0.id == id }) else { return }
        let before = projects
        projects[index].name = title
        if !save(projects, to: "projects.json") { projects = before }
    }


    func deleteProjects(at offsets: IndexSet) {
        let selected = offsets.compactMap { projects.indices.contains($0) ? projects[$0].id : nil }
        let containsData = selected.contains { id in
            measurements.contains { $0.projectID == id } ||
            windows.contains { $0.projectID == id } ||
            rooms.contains { $0.projectID == id } ||
            depthPhotos.contains { $0.projectID == id }
        }
        guard !containsData else {
            storageError = String(localized: "Move the saved work out of a project before deleting the project itself.")
            return
        }
        let before = projects
        projects.remove(atOffsets: offsets)
        if !save(projects, to: "projects.json") {
            projects = before
        } else if let current = activeProjectID, selected.contains(current) {
            selectProject(nil)
        }
    }

    // MARK: Measurements

    @discardableResult
    func add(_ record: MeasurementRecord) -> Bool {
        var tagged = record
        if tagged.projectID == nil { tagged.projectID = activeProjectID }
        measurements.insert(tagged, at: 0)
        guard save(measurements, to: "measurements.json") else {
            measurements.removeAll { $0.id == record.id }
            return false
        }
        return true
    }

    func rename(_ record: MeasurementRecord, to title: String) {
        guard let index = measurements.firstIndex(where: { $0.id == record.id }) else { return }
        let before = measurements
        measurements[index].title = title
        if !save(measurements, to: "measurements.json") { measurements = before }
    }

    func deleteMeasurements(at offsets: IndexSet) {
        let before = measurements
        let files = offsets.compactMap { before.indices.contains($0) ? before[$0].photoFile : nil }
        measurements.remove(atOffsets: offsets)
        guard save(measurements, to: "measurements.json") else {
            measurements = before
            return
        }
        for file in files { try? FileManager.default.removeItem(at: photoURL(file)) }
    }

    // MARK: Windows

    @discardableResult
    func save(window: SavedWindow) -> Bool {
        var tagged = window
        if tagged.projectID == nil && !windows.contains(where: { $0.id == tagged.id }) {
            tagged.projectID = activeProjectID
        }
        let original = windows
        if let index = windows.firstIndex(where: { $0.id == window.id }) {
            windows[index] = tagged
        } else {
            windows.insert(tagged, at: 0)
        }
        guard save(windows, to: "windows.json") else {
            windows = original
            return false
        }
        return true
    }

    func deleteWindows(at offsets: IndexSet) {
        let before = windows
        windows.remove(atOffsets: offsets)
        if !save(windows, to: "windows.json") { windows = before }
    }

    // MARK: Rooms

    @discardableResult
    func add(room: RoomRecord) -> Bool {
        var tagged = room
        if tagged.projectID == nil { tagged.projectID = activeProjectID }
        rooms.insert(tagged, at: 0)
        guard save(rooms, to: "rooms.json") else {
            rooms.removeAll { $0.id == room.id }
            return false
        }
        return true
    }

    func rename(room: RoomRecord, to name: String) {
        guard let index = rooms.firstIndex(where: { $0.id == room.id }) else { return }
        let before = rooms
        rooms[index].name = name
        if !save(rooms, to: "rooms.json") { rooms = before }
    }

    func deleteRooms(at offsets: IndexSet) {
        let before = rooms
        let files = offsets.compactMap { before.indices.contains($0) ? before[$0].modelFile : nil }
        rooms.remove(atOffsets: offsets)
        guard save(rooms, to: "rooms.json") else {
            rooms = before
            return
        }
        for file in files { try? FileManager.default.removeItem(at: modelURL(file)) }
    }

    // MARK: 3D photos

    /// Saves the picture and its depth as files, then the record. Nothing is kept if any step fails.
    @discardableResult
    func addDepthPhoto(image: UIImage, map: DepthMap, camera: DepthCamera, title: String) -> Bool {
        guard let jpeg = image.jpegData(compressionQuality: 0.85) else {
            storageError = String(localized: "The 3D photo couldn't be saved.")
            return false
        }
        let name = UUID().uuidString
        let record = DepthPhotoRecord(title: title, imageFile: name + ".jpg", depthFile: name + ".depth",
                                      depthWidth: map.width, depthHeight: map.height, camera: camera,
                                      projectID: activeProjectID)
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        do {
            try jpeg.write(to: depthPhotoURL(record.imageFile), options: options)
            try map.encoded().write(to: depthPhotoURL(record.depthFile), options: options)
        } catch {
            removeDepthPhotoFiles(record)
            storageError = String(localized: "The 3D photo couldn't be saved: \(error.localizedDescription)")
            return false
        }
        depthPhotos.insert(record, at: 0)
        guard save(depthPhotos, to: "depthPhotos.json") else {
            depthPhotos.removeAll { $0.id == record.id }
            removeDepthPhotoFiles(record)
            return false
        }
        return true
    }

    /// Saves a changed 3D photo (a new line, a new name).
    @discardableResult
    func update(depthPhoto: DepthPhotoRecord) -> Bool {
        guard let index = depthPhotos.firstIndex(where: { $0.id == depthPhoto.id }) else { return false }
        let before = depthPhotos
        depthPhotos[index] = depthPhoto
        guard save(depthPhotos, to: "depthPhotos.json") else {
            depthPhotos = before
            return false
        }
        return true
    }

    func deleteDepthPhotos(at offsets: IndexSet) {
        let before = depthPhotos
        let removed = offsets.compactMap { before.indices.contains($0) ? before[$0] : nil }
        depthPhotos.remove(atOffsets: offsets)
        guard save(depthPhotos, to: "depthPhotos.json") else {
            depthPhotos = before
            return
        }
        for record in removed { removeDepthPhotoFiles(record) }
    }

    func depthPhotoImage(_ record: DepthPhotoRecord) -> UIImage? {
        UIImage(contentsOfFile: depthPhotoURL(record.imageFile).path)
    }

    func depthMap(_ record: DepthPhotoRecord) -> DepthMap? {
        guard let data = try? Data(contentsOf: depthPhotoURL(record.depthFile)) else { return nil }
        return DepthMap(data: data, width: record.depthWidth, height: record.depthHeight)
    }

    private func depthPhotoURL(_ name: String) -> URL {
        subfolder("3D Photos").appendingPathComponent(name)
    }

    private func removeDepthPhotoFiles(_ record: DepthPhotoRecord) {
        try? FileManager.default.removeItem(at: depthPhotoURL(record.imageFile))
        try? FileManager.default.removeItem(at: depthPhotoURL(record.depthFile))
    }

    // MARK: Organizing saved work

    func moveMeasurement(_ id: UUID, to projectID: UUID?) {
        guard projectID == nil || projects.contains(where: { $0.id == projectID }),
              let index = measurements.firstIndex(where: { $0.id == id }) else { return }
        let previous = measurements
        measurements[index].projectID = projectID
        if !save(measurements, to: "measurements.json") { measurements = previous }
    }

    func moveWindow(_ id: UUID, to projectID: UUID?) {
        guard projectID == nil || projects.contains(where: { $0.id == projectID }),
              let index = windows.firstIndex(where: { $0.id == id }) else { return }
        let previous = windows
        windows[index].projectID = projectID
        if !save(windows, to: "windows.json") { windows = previous }
    }

    func moveDepthPhoto(_ id: UUID, to projectID: UUID?) {
        guard projectID == nil || projects.contains(where: { $0.id == projectID }),
              let index = depthPhotos.firstIndex(where: { $0.id == id }) else { return }
        let previous = depthPhotos
        depthPhotos[index].projectID = projectID
        if !save(depthPhotos, to: "depthPhotos.json") { depthPhotos = previous }
    }

    func moveRoom(_ id: UUID, to projectID: UUID?) {
        guard projectID == nil || projects.contains(where: { $0.id == projectID }),
              let index = rooms.firstIndex(where: { $0.id == id }) else { return }
        let previous = rooms
        rooms[index].projectID = projectID
        if !save(rooms, to: "rooms.json") { rooms = previous }
    }

    // MARK: Files

    func photoURL(_ name: String) -> URL {
        subfolder("Photos").appendingPathComponent(name)
    }

    func modelURL(_ name: String) -> URL {
        subfolder("Rooms").appendingPathComponent(name)
    }

    /// Saves a photo and returns its file name.
    func savePhoto(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.8) else {
            storageError = String(localized: "The photo couldn't be saved.")
            return nil
        }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: photoURL(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return name
        } catch {
            storageError = String(localized: "The photo couldn't be saved: \(error.localizedDescription)")
            return nil
        }
    }

    func photo(named name: String) -> UIImage? {
        UIImage(contentsOfFile: photoURL(name).path)
    }

    private func subfolder(_ name: String) -> URL {
        let url = folder.appendingPathComponent(name, isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    private func load<T: Decodable>(_ name: String) -> T? {
        let url = folder.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(T.self, from: Data(contentsOf: url))
        } catch {
            let backup = folder.appendingPathComponent(name + ".backup")
            if let data = try? Data(contentsOf: backup),
               let recovered = try? decoder.decode(T.self, from: data) {
                let corruptCopy = folder.appendingPathComponent(name + ".corrupt-" + UUID().uuidString)
                do {
                    // Preserve the damaged primary before making the good backup current.
                    try FileManager.default.copyItem(at: url, to: corruptCopy)
                    try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    storageError = String(localized: "Restored from the last backup: \(Self.friendlyName(name)). Check that nothing is missing.")
                } catch {
                    protectedFiles.insert(name)
                    storageError = String(localized: "Restored from the last backup, but not yet saved: \(Self.friendlyName(name)). Share anything important before closing the app.")
                }
                return recovered
            }
            protectedFiles.insert(name)
            storageError = String(localized: "Couldn't read \(Self.friendlyName(name)). The file is kept as it is and nothing new will be saved over it. Please contact support.")
            return nil
        }
    }

    /// What a data file holds, in words for people rather than its file name.
    private static func friendlyName(_ file: String) -> String {
        switch file {
        case "measurements.json": return String(localized: "saved measurements")
        case "windows.json": return String(localized: "saved windows")
        case "rooms.json": return String(localized: "saved rooms")
        case "projects.json": return String(localized: "projects")
        case "depthPhotos.json": return String(localized: "3D photos")
        default: return file
        }
    }

    @discardableResult
    private func save<T: Encodable>(_ value: T, to name: String) -> Bool {
        if isSample { return true }
        guard !protectedFiles.contains(name) else {
            storageError = String(localized: "Not saved, to protect the existing file: \(Self.friendlyName(name)).")
            return false
        }
        let url = folder.appendingPathComponent(name)
        let backup = folder.appendingPathComponent(name + ".backup")
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(value)
            if FileManager.default.fileExists(atPath: url.path) {
                try Data(contentsOf: url).write(to: backup,
                    options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            storageError = String(localized: "Couldn't save \(Self.friendlyName(name)): \(error.localizedDescription)")
            return false
        }
    }
}
