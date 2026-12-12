import SwiftUI
import UIKit

/// A saved 3D photo: tap two points to measure between them, using the LiDAR depth saved with the picture.
struct DepthPhotoView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var settings: AppSettings
    let photoID: UUID

    @State private var image: UIImage?
    @State private var map: DepthMap?
    @State private var loaded = false
    @State private var start: Vec2?
    @State private var problem: String?
    @State private var renaming = false
    @State private var newName = ""
    @State private var shareImage: UIImage?

    init(photoID: UUID) {
        self.photoID = photoID
    }

    var body: some View {
        if let record = store.depthPhotos.first(where: { $0.id == photoID }) {
            content(record)
        } else {
            ContentUnavailableView("3D photo deleted", systemImage: "trash")
        }
    }

    private func content(_ record: DepthPhotoRecord) -> some View {
        List {
            Section {
                if let image {
                    photo(image, record: record)
                        .listRowInsets(EdgeInsets())
                } else if loaded {
                    ContentUnavailableView("The photo couldn't be opened", systemImage: "photo")
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            } footer: {
                if let problem {
                    Text(problem).foregroundStyle(.orange)
                } else if start == nil {
                    Text("Tap two points on the photo to measure between them. Best on solid surfaces within 3.5 m.")
                } else {
                    Text("Now tap the second point.")
                }
            }

            if !record.lines.isEmpty {
                Section {
                    ForEach(Array(record.lines.enumerated()), id: \.element.id) { item in
                        LabeledContent(String(localized: "Line \(String(item.offset + 1))")) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(settings.bothLengths(item.element.length))
                                    .monospacedDigit()
                                if !item.element.confident {
                                    Text("Rough: low confidence or far away")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        var changed = record
                        changed.lines.remove(atOffsets: offsets)
                        store.update(depthPhoto: changed)
                    }
                } header: {
                    Text("Measurements")
                } footer: {
                    Text("Measured from the depth saved with the photo: close, but less precise than measuring live. Check sizes that matter.")
                }
            }

            if let shareImage, !record.lines.isEmpty {
                Section {
                    ShareLink(item: Image(uiImage: shareImage),
                              preview: SharePreview(record.title, image: Image(uiImage: shareImage))) {
                        Label("Share the photo with sizes", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .navigationTitle(record.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        newName = record.title
                        renaming = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        var changed = record
                        changed.lines = []
                        store.update(depthPhoto: changed)
                        start = nil
                    } label: {
                        Label("Clear the lines", systemImage: "trash")
                    }
                    .disabled(record.lines.isEmpty)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .alert("Rename 3D photo", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                var changed = record
                changed.title = name
                store.update(depthPhoto: changed)
            }
            Button("Cancel", role: .cancel) {}
        }
        .task(id: record.id) {
            if !loaded {
                image = store.depthPhotoImage(record)
                map = store.depthMap(record)
                loaded = true
            }
        }
        .task(id: shareKey(record)) {
            // Drawn once per change of lines, not on every redraw.
            shareImage = image.map { annotated($0, record: record) }
        }
    }

    /// The photo with the lines on it; taps place the ends of a new line.
    private func photo(_ image: UIImage, record: DepthPhotoRecord) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geometry in
                    let size = geometry.size
                    ZStack {
                        ForEach(record.lines) { line in
                            lineView(line, in: size)
                        }
                        if let start {
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: 14, height: 14)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                                .position(x: start.x * size.width, y: start.y * size.height)
                        }
                    }
                    .frame(width: size.width, height: size.height)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        tapped(Vec2(Double(location.x / size.width), Double(location.y / size.height)), record: record)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("3D photo. Tap two points to measure between them.")
    }

    private func lineView(_ line: PhotoLine, in size: CGSize) -> some View {
        let a = CGPoint(x: line.start.x * size.width, y: line.start.y * size.height)
        let b = CGPoint(x: line.end.x * size.width, y: line.end.y * size.height)
        let colour = line.confident ? Theme.accent : Color.orange
        return ZStack {
            Path { path in
                path.move(to: a)
                path.addLine(to: b)
            }
            .stroke(colour, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .shadow(color: .black.opacity(0.5), radius: 2)
            ForEach(0..<2, id: \.self) { end in
                Circle()
                    .fill(colour)
                    .frame(width: 10, height: 10)
                    .position(end == 0 ? a : b)
            }
            Text(settings.length(line.length))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.black.opacity(0.72), in: Capsule())
                .foregroundStyle(.white)
                .position(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - 16)
        }
    }

    private func shareKey(_ record: DepthPhotoRecord) -> String {
        record.lines.map(\.id.uuidString).joined(separator: ",") + (image == nil ? "" : "+photo")
    }

    private func tapped(_ point: Vec2, record: DepthPhotoRecord) {
        problem = nil
        guard let first = start else {
            start = point
            settings.tap()
            return
        }
        start = nil
        guard let map, let distance = DepthPhotoGeometry.distance(from: first, to: point, map: map,
                                                                 camera: record.camera) else {
            settings.warn()
            problem = String(localized: "No depth reading there. Try points on a solid surface, closer to the camera.")
            return
        }
        var changed = record
        changed.lines.append(PhotoLine(start: first, end: point, length: distance.metres,
                                       confident: distance.confident))
        if store.update(depthPhoto: changed) {
            settings.success()
        }
    }

    /// The photo with the lines and sizes drawn on it, to share.
    private func annotated(_ image: UIImage, record: DepthPhotoRecord) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        let scale = max(size.width, size.height) / 1000
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            image.draw(in: CGRect(origin: .zero, size: size))
            let cg = context.cgContext
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 26 * scale, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            for line in record.lines {
                let a = CGPoint(x: line.start.x * size.width, y: line.start.y * size.height)
                let b = CGPoint(x: line.end.x * size.width, y: line.end.y * size.height)
                let colour = line.confident ? UIColor(Theme.accent) : UIColor.orange
                cg.setStrokeColor(colour.cgColor)
                cg.setLineWidth(5 * scale)
                cg.setLineCap(.round)
                cg.move(to: a)
                cg.addLine(to: b)
                cg.strokePath()
                let text = settings.length(line.length) as NSString
                let textSize = text.size(withAttributes: attributes)
                let centre = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - 30 * scale)
                let box = CGRect(x: centre.x - textSize.width / 2 - 10 * scale, y: centre.y - textSize.height / 2 - 5 * scale,
                                 width: textSize.width + 20 * scale, height: textSize.height + 10 * scale)
                UIColor.black.withAlphaComponent(0.72).setFill()
                UIBezierPath(roundedRect: box, cornerRadius: box.height / 2).fill()
                text.draw(at: CGPoint(x: box.minX + 10 * scale, y: box.minY + 5 * scale), withAttributes: attributes)
            }
        }
    }
}

/// A row for a 3D photo in Library: a small picture, the name and the date.
struct DepthPhotoRow: View {
    @EnvironmentObject private var store: AppStore
    let record: DepthPhotoRecord
    @State private var thumbnail: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "camera.aperture")
                        .foregroundStyle(Theme.accent)
                }
            }
            .frame(width: 44, height: 56)
            .background(Color.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(record.title)
                    .font(.headline)
                Text(record.lines.isEmpty
                     ? String(localized: "Tap to measure")
                     : String(localized: "\(record.lines.count) lines measured"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(record.date, format: .dateTime.day().month().year().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: record.imageFile) {
            guard thumbnail == nil, let image = store.depthPhotoImage(record) else { return }
            thumbnail = image.preparingThumbnail(of: CGSize(width: 120, height: 160))
        }
    }
}
