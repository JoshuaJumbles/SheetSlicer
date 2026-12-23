import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum ImageLoading {
    /// Decodes image data into an upright CGImage at its native pixel size.
    static func cgImage(from data: Data) -> CGImage? {
        guard let image = UIImage(data: data) else { return nil }
        return cgImage(from: image)
    }

    static func cgImage(from image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cgImage = image.cgImage { return cgImage }
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }

    /// Flips an image left to right, pixel for pixel.
    static func mirrored(_ image: CGImage) -> CGImage? {
        let size = CGSize(width: image.width, height: image.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            cg.translateBy(x: size.width, y: 0)
            cg.scaleBy(x: -1, y: 1)
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }

    static func pngData(_ image: CGImage) -> Data? {
        UIImage(cgImage: image).pngData()
    }
}

/// A menu that brings in one image from Files, Photos or the clipboard.
struct ImageImportMenu<Label: View>: View {
    let onImport: (_ data: Data, _ suggestedName: String?) -> Void
    @ViewBuilder let label: () -> Label

    @State private var showFiles = false
    @State private var showPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var failed = false

    var body: some View {
        Menu {
            Button("Files", systemImage: "folder") { showFiles = true }
            Button("Photos", systemImage: "photo.on.rectangle") { showPhotos = true }
            Button("Paste", systemImage: "doc.on.clipboard") { paste() }
        } label: {
            label()
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                onImport(data, url.deletingPathExtension().lastPathComponent)
            } else {
                failed = true
            }
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    onImport(data, nil)
                } else {
                    failed = true
                }
            }
        }
        .alert("Couldn't load that image", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func paste() {
        if let image = UIPasteboard.general.image,
           let cgImage = ImageLoading.cgImage(from: image),
           let data = ImageLoading.pngData(cgImage) {
            onImport(data, nil)
        } else {
            failed = true
        }
    }
}
