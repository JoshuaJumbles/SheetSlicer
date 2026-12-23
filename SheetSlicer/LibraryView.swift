import SwiftUI

struct LibraryView: View {
    @Environment(TemplateStore.self) private var store

    @State private var path: [UUID] = []
    @State private var renaming: SliceTemplate?
    @State private var renameText = ""
    @State private var deleting: SliceTemplate?
    @State private var importFailed = false

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.templates.isEmpty {
                    ContentUnavailableView {
                        Label("No Templates", systemImage: "square.dashed")
                    } description: {
                        Text("Add a template image to start slicing sheets.")
                    } actions: {
                        importMenu { Text("Add Template") }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(store.templates) { template in
                                NavigationLink(value: template.id) {
                                    TemplateCell(template: template)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Rename", systemImage: "pencil") {
                                        renameText = template.name
                                        renaming = template
                                    }
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        deleting = template
                                    }
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Templates")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    importMenu { Label("Add Template", systemImage: "plus") }
                }
            }
            .navigationDestination(for: UUID.self) { id in
                SlicerView(templateID: id)
            }
        }
        .alert("Rename Template", isPresented: renameBinding) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let renaming { store.rename(renaming.id, to: renameText) }
            }
        }
        .confirmationDialog(
            "Delete \"\(deleting?.name ?? "")\"?",
            isPresented: deleteBinding,
            titleVisibility: .visible
        ) {
            Button("Delete Template", role: .destructive) {
                if let deleting { store.delete(deleting.id) }
            }
        } message: {
            Text("Exported slices are kept.")
        }
        .alert("That file isn't an image the app can read", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func importMenu<L: View>(@ViewBuilder label: @escaping () -> L) -> some View {
        ImageImportMenu(onImport: { data, name in
            if let template = store.add(imageData: data, suggestedName: name) {
                path = [template.id]
            } else {
                importFailed = true
            }
        }, label: label)
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }
}

private struct TemplateCell: View {
    @Environment(TemplateStore.self) private var store
    let template: SliceTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Checkerboard()
                if let image = store.image(for: template) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFit()
                        .padding(8)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary))

            Text(template.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Text("\(template.pixelWidth) × \(template.pixelHeight) px")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Light checkerboard so transparent artwork stays readable.
struct Checkerboard: View {
    var cell: CGFloat = 12
    /// Where this view's top-left sits in a larger checkerboard, so the two patterns line up.
    var phase: CGPoint = .zero

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.92)))
            var path = Path()
            let period = cell * 2
            let dx = (phase.x.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period)
            let dy = (phase.y.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period)
            let columns = Int(ceil((size.width + dx) / cell))
            let rows = Int(ceil((size.height + dy) / cell))
            guard columns > 0, rows > 0 else { return }
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    path.addRect(CGRect(x: CGFloat(column) * cell - dx, y: CGFloat(row) * cell - dy, width: cell, height: cell))
                }
            }
            context.fill(path, with: .color(Color(white: 0.8)))
        }
    }
}
