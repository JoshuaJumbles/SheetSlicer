import CoreGraphics
import Foundation
import Observation

struct SliceTemplate: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var fileName: String
    var pixelWidth: Int
    var pixelHeight: Int
    var exportCount = 0
    var dateAdded = Date()
}

/// The template library. Images live as PNG files in Application Support,
/// with a small JSON index beside them.
@MainActor
@Observable
final class TemplateStore {
    private(set) var templates: [SliceTemplate] = []

    @ObservationIgnored private var imageCache: [UUID: CGImage] = [:]
    @ObservationIgnored private let directory: URL
    @ObservationIgnored private let indexURL: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = support.appendingPathComponent("Templates", isDirectory: true)
        indexURL = directory.appendingPathComponent("templates.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL),
           let saved = try? JSONDecoder().decode([SliceTemplate].self, from: data) {
            templates = saved
        }
    }

    func template(id: UUID) -> SliceTemplate? {
        templates.first { $0.id == id }
    }

    func image(for template: SliceTemplate) -> CGImage? {
        if let cached = imageCache[template.id] { return cached }
        let url = directory.appendingPathComponent(template.fileName)
        guard let data = try? Data(contentsOf: url),
              let image = ImageLoading.cgImage(from: data) else { return nil }
        imageCache[template.id] = image
        return image
    }

    /// Adds a template from raw image data. Returns nil if the data is not an image.
    @discardableResult
    func add(imageData: Data, suggestedName: String?) -> SliceTemplate? {
        guard let image = ImageLoading.cgImage(from: imageData),
              let png = ImageLoading.pngData(image) else { return nil }
        let id = UUID()
        let trimmed = suggestedName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let template = SliceTemplate(
            id: id,
            name: trimmed.isEmpty ? "Template \(templates.count + 1)" : trimmed,
            fileName: "\(id.uuidString).png",
            pixelWidth: image.width,
            pixelHeight: image.height
        )
        do {
            try png.write(to: directory.appendingPathComponent(template.fileName), options: .atomic)
        } catch {
            return nil
        }
        imageCache[id] = image
        templates.append(template)
        save()
        return template
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = templates.firstIndex(where: { $0.id == id }) else { return }
        templates[index].name = trimmed
        save()
    }

    func delete(_ id: UUID) {
        guard let index = templates.firstIndex(where: { $0.id == id }) else { return }
        let template = templates.remove(at: index)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(template.fileName))
        imageCache[id] = nil
        save()
    }

    func recordExport(_ id: UUID) {
        guard let index = templates.firstIndex(where: { $0.id == id }) else { return }
        templates[index].exportCount += 1
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(templates) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
