import SwiftUI
import UIKit

/// Saved measurements, windows and rooms, kept as small JSON files in the app's own folder.
final class AppStore: ObservableObject {
    @Published private(set) var measurements: [MeasurementRecord] = []
    @Published private(set) var windows: [SavedWindow] = []
    @Published private(set) var rooms: [RoomRecord] = []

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
    }

    // MARK: Measurements

    func add(_ record: MeasurementRecord) {
        measurements.insert(record, at: 0)
        save(measurements, to: "measurements.json")
    }

    func rename(_ record: MeasurementRecord, to title: String) {
        guard let index = measurements.firstIndex(where: { $0.id == record.id }) else { return }
        measurements[index].title = title
        save(measurements, to: "measurements.json")
    }

    func deleteMeasurements(at offsets: IndexSet) {
        for index in offsets {
            if let file = measurements[index].photoFile {
                try? FileManager.default.removeItem(at: photoURL(file))
            }
        }
        measurements.remove(atOffsets: offsets)
        save(measurements, to: "measurements.json")
    }

    // MARK: Windows

    func save(window: SavedWindow) {
        if let index = windows.firstIndex(where: { $0.id == window.id }) {
            windows[index] = window
        } else {
            windows.insert(window, at: 0)
        }
        save(windows, to: "windows.json")
    }

    func deleteWindows(at offsets: IndexSet) {
        windows.remove(atOffsets: offsets)
        save(windows, to: "windows.json")
    }

    // MARK: Rooms

    func add(room: RoomRecord) {
        rooms.insert(room, at: 0)
        save(rooms, to: "rooms.json")
    }

    func rename(room: RoomRecord, to name: String) {
        guard let index = rooms.firstIndex(where: { $0.id == room.id }) else { return }
        rooms[index].name = name
        save(rooms, to: "rooms.json")
    }

    func deleteRooms(at offsets: IndexSet) {
        for index in offsets {
            if let file = rooms[index].modelFile {
                try? FileManager.default.removeItem(at: modelURL(file))
            }
        }
        rooms.remove(atOffsets: offsets)
        save(rooms, to: "rooms.json")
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
        guard let data = image.jpegData(compressionQuality: 0.8) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: photoURL(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return name
        } catch {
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
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        guard !isSample else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: folder.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
