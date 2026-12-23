import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SlicerView: View {
    @Environment(TemplateStore.self) private var store
    let templateID: UUID

    @AppStorage("overlayOpacity") private var overlayOpacity = 0.5

    @State private var sheet: CGImage?
    /// Position of the sheet's top-left corner, in template pixels. Always whole pixels.
    @State private var offset = CGPoint.zero
    @State private var dragBase: (offset: CGPoint, translation: CGSize)?
    @State private var zoom: CGFloat = 1
    @State private var zoomBase: CGFloat?
    /// Flips the slice horizontally, in the preview and in the export.
    @State private var mirrored = false

    @State private var showNamePrompt = false
    @State private var exportName = ""
    @State private var exportFile: PNGFile?
    @State private var exportFileName = ""
    @State private var showFolderPicker = false
    @State private var shareItem: ShareItem?
    @State private var toast: Toast?
    @State private var errorMessage: String?

    private struct Toast: Equatable {
        let id = UUID()
        let text: String
    }

    var body: some View {
        if let template = store.template(id: templateID), let templateImage = store.image(for: template) {
            content(template: template, templateImage: templateImage)
        } else {
            ContentUnavailableView("Template Missing", systemImage: "questionmark.square.dashed")
        }
    }

    // MARK: - Layout

    private func content(template: SliceTemplate, templateImage: CGImage) -> some View {
        let crop = cropRect(template: template)

        return GeometryReader { geometry in
            let scale = displayScale(template: template, in: geometry.size)
            let templateSize = CGSize(
                width: CGFloat(template.pixelWidth) * scale,
                height: CGFloat(template.pixelHeight) * scale
            )
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let origin = CGPoint(x: center.x - templateSize.width / 2, y: center.y - templateSize.height / 2)

            ZStack {
                Checkerboard(cell: 16)

                if let sheet {
                    let sheetSize = CGSize(width: CGFloat(sheet.width) * scale, height: CGFloat(sheet.height) * scale)
                    Image(decorative: sheet, scale: 1)
                        .resizable()
                        .interpolation(scale >= 2 ? .none : .medium)
                        .frame(width: sheetSize.width, height: sheetSize.height)
                        .position(
                            x: origin.x + offset.x * scale + sheetSize.width / 2,
                            y: origin.y + offset.y * scale + sheetSize.height / 2
                        )
                }

                if mirrored, let sheet, let crop, let cropped = sheet.cropping(to: crop) {
                    // Cover the unflipped sheet inside the frame, then draw the slice flipped
                    // about the template's vertical centre line.
                    Checkerboard(cell: 16, phase: origin)
                        .frame(width: templateSize.width, height: templateSize.height)
                        .position(center)
                    Image(decorative: cropped, scale: 1)
                        .resizable()
                        .interpolation(scale >= 2 ? .none : .medium)
                        .frame(width: crop.width * scale, height: crop.height * scale)
                        .scaleEffect(x: -1, y: 1)
                        .position(
                            x: origin.x + (CGFloat(template.pixelWidth) - (crop.minX + offset.x) - crop.width / 2) * scale,
                            y: origin.y + (crop.minY + offset.y + crop.height / 2) * scale
                        )
                }

                Image(decorative: templateImage, scale: 1)
                    .resizable()
                    .interpolation(scale >= 2 ? .none : .medium)
                    .frame(width: templateSize.width, height: templateSize.height)
                    .position(center)
                    .opacity(sheet == nil ? 1 : overlayOpacity)

                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
                    .frame(width: templateSize.width + 3, height: templateSize.height + 3)
                    .position(center)
            }
            .contentShape(Rectangle())
            .gesture(panAndZoom(scale: scale))
        }
        .clipped()
        .overlay(alignment: .top) {
            if let toast {
                Text(toast.text)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
        .task(id: toast) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { toast = nil }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if sheet == nil {
                sheetMenu {
                    Label("Load Entity Sheet", systemImage: "square.grid.3x3")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding()
                .background(.bar)
            } else {
                controls(template: template, crop: crop)
            }
        }
        .navigationTitle(template.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if sheet != nil {
                ToolbarItem(placement: .primaryAction) {
                    sheetMenu { Label("Load Sheet", systemImage: "square.grid.3x3") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset Zoom", systemImage: "arrow.up.left.and.down.right.magnifyingglass") {
                        zoom = 1
                    }
                    .disabled(zoom == 1)
                }
            }
        }
        .alert("Export Slice", isPresented: $showNamePrompt) {
            TextField("Name", text: $exportName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button("Save to Folder…") { export(template: template, crop: crop, to: .folder) }
            Button("Share…") { export(template: template, crop: crop, to: .share) }
        } message: {
            if let crop {
                Text("\(Int(crop.width)) × \(Int(crop.height)) px PNG\(mirrored ? ", mirrored" : "")")
            }
        }
        .fileExporter(
            isPresented: $showFolderPicker,
            document: exportFile,
            contentType: .png,
            defaultFilename: exportFileName
        ) { result in
            exportFile = nil
            switch result {
            case .success(let url):
                finishExport(template: template, savedName: url.lastPathComponent)
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .sheet(item: $shareItem) { item in
            ActivitySheet(url: item.url) { completed in
                shareItem = nil
                if completed { finishExport(template: template, savedName: item.url.lastPathComponent) }
            }
            .presentationDetents([.medium, .large])
        }
        .alert("Export Failed", isPresented: errorBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func controls(template: SliceTemplate, crop: CGRect?) -> some View {
        VStack(spacing: 10) {
            HStack {
                if let crop {
                    Text("Crop \(Int(crop.width)) × \(Int(crop.height)) px")
                } else {
                    Text("Sheet is outside the template")
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text("x \(Int(-offset.x))  y \(Int(-offset.y))")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote.monospacedDigit())

            HStack(spacing: 10) {
                Image(systemName: "circle.lefthalf.filled")
                    .foregroundStyle(.secondary)
                Slider(value: $overlayOpacity, in: 0...1)
                    .accessibilityLabel("Template opacity")
            }

            HStack(spacing: 6) {
                nudge("arrow.left", "Nudge left", dx: -1, dy: 0)
                nudge("arrow.up", "Nudge up", dx: 0, dy: -1)
                nudge("arrow.down", "Nudge down", dx: 0, dy: 1)
                nudge("arrow.right", "Nudge right", dx: 1, dy: 0)
                mirrorButton

                Spacer(minLength: 4)

                Button {
                    exportName = defaultExportName(for: template)
                    showNamePrompt = true
                } label: {
                    Text("Export")
                        .fontWeight(.semibold)
                        .fixedSize()
                        .frame(height: 28)
                }
                .buttonStyle(.borderedProminent)
                .disabled(crop == nil)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.bar)
    }

    @ViewBuilder
    private var mirrorButton: some View {
        let button = Button {
            mirrored.toggle()
        } label: {
            Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                .frame(width: 20, height: 28)
        }
        .accessibilityLabel("Mirror horizontally")
        .accessibilityAddTraits(mirrored ? .isSelected : [])

        if mirrored {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private func nudge(_ symbol: String, _ label: String, dx: CGFloat, dy: CGFloat) -> some View {
        Button {
            offset.x += dx
            offset.y += dy
        } label: {
            Image(systemName: symbol)
                .frame(width: 20, height: 28)
        }
        .buttonStyle(.bordered)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private func sheetMenu<L: View>(@ViewBuilder label: @escaping () -> L) -> some View {
        ImageImportMenu(onImport: { data, _ in
            guard let image = ImageLoading.cgImage(from: data) else {
                errorMessage = "That file isn't an image the app can read."
                return
            }
            sheet = image
            mirrored = false
            offset = .zero
            zoom = 1
        }, label: label)
    }

    // MARK: - Geometry

    /// Screen points per image pixel.
    private func displayScale(template: SliceTemplate, in size: CGSize) -> CGFloat {
        let width = max(CGFloat(template.pixelWidth), 1)
        let height = max(CGFloat(template.pixelHeight), 1)
        let fit = min(size.width / width, size.height / height) * 0.7
        return max(fit, 0.01) * zoom
    }

    /// The part of the sheet under the template, in sheet pixels.
    private func cropRect(template: SliceTemplate) -> CGRect? {
        guard let sheet else { return nil }
        let templateRect = CGRect(
            x: -offset.x, y: -offset.y,
            width: CGFloat(template.pixelWidth), height: CGFloat(template.pixelHeight)
        )
        let rect = templateRect.intersection(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        guard !rect.isNull, rect.width >= 1, rect.height >= 1 else { return nil }
        return rect
    }

    private func panAndZoom(scale: CGFloat) -> some Gesture {
        let drag = DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard sheet != nil else { return }
                // While pinching, hold position and re-anchor so the pan doesn't jump.
                if zoomBase != nil {
                    dragBase = (offset, value.translation)
                    return
                }
                let base = dragBase ?? (offset, value.translation)
                dragBase = base
                offset = CGPoint(
                    x: (base.offset.x + (value.translation.width - base.translation.width) / scale).rounded(),
                    y: (base.offset.y + (value.translation.height - base.translation.height) / scale).rounded()
                )
            }
            .onEnded { _ in dragBase = nil }

        let magnify = MagnifyGesture()
            .onChanged { value in
                let base = zoomBase ?? zoom
                zoomBase = base
                zoom = min(max(base * value.magnification, 0.1), 16)
            }
            .onEnded { _ in zoomBase = nil }

        return drag.simultaneously(with: magnify)
    }

    // MARK: - Export

    private func defaultExportName(for template: SliceTemplate) -> String {
        "\(template.name)-\(String(format: "%02d", template.exportCount + 1))"
    }

    private func sanitized(_ name: String) -> String {
        var result = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.lowercased().hasSuffix(".png") { result.removeLast(4) }
        result = result
            .components(separatedBy: CharacterSet(charactersIn: "/:\\"))
            .joined(separator: "-")
        while result.hasPrefix(".") { result.removeFirst() }
        return result
    }

    private enum Destination { case folder, share }

    private func export(template: SliceTemplate, crop: CGRect?, to destination: Destination) {
        guard let sheet, let crop,
              let cropped = sheet.cropping(to: crop),
              let output = mirrored ? ImageLoading.mirrored(cropped) : cropped,
              let data = ImageLoading.pngData(output) else {
            errorMessage = "There is no overlap between the template and the sheet to export."
            return
        }
        var name = sanitized(exportName)
        if name.isEmpty { name = sanitized(defaultExportName(for: template)) }
        if name.isEmpty { name = "Slice" }

        switch destination {
        case .folder:
            // The system picker opens at the last folder used, including Dropbox and other providers.
            exportFileName = name
            exportFile = PNGFile(data: data)
            showFolderPicker = true
        case .share:
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Share", isDirectory: true)
            let url = folder.appendingPathComponent("\(name).png")
            do {
                try? FileManager.default.removeItem(at: folder)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                shareItem = ShareItem(url: url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func finishExport(template: SliceTemplate, savedName: String) {
        store.recordExport(template.id)
        toast = Toast(text: "Exported \(savedName)")
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }
}

private struct PNGFile: FileDocument {
    static let readableContentTypes: [UTType] = [.png]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL
    let onFinish: (_ completed: Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in onFinish(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
