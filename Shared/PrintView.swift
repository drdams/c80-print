import SwiftUI

struct PrintView: View {
    let fileURL: URL
    var onClose: (() -> Void)?

    @StateObject private var printer = C80Printer()
    @AppStorage("darkness") private var darknessRaw = Darkness.dark.rawValue
    @AppStorage("rotateLandscape") private var rotateLandscape = true
    @AppStorage("trimBottom") private var trimBottom = false

    @State private var pages: [PreparedPage] = []
    @State private var loadError: String?

    private var darkness: Darkness { Darkness(rawValue: darknessRaw) ?? .dark }
    private var options: RasterOptions { RasterOptions(rotateLandscape: rotateLandscape, trimBottom: trimBottom) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                controls
            }
            .navigationTitle("C80 Print")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fermer") {
                            printer.disconnect()
                            onClose()
                        }
                    }
                }
            }
        }
        .task(id: "\(rotateLandscape)-\(trimBottom)") { await load() }
    }

    @ViewBuilder private var preview: some View {
        if let loadError {
            ContentUnavailableView("Fichier illisible", systemImage: "doc.questionmark", description: Text(loadError))
        } else if pages.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(pages) { page in
                        Image(uiImage: page.preview)
                            .resizable()
                            .interpolation(.medium)
                            .scaledToFit()
                            .background(Color.white)
                            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                    }
                }
                .padding()
            }
            .background(Color(.secondarySystemBackground))
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Picker("Noirceur", selection: $darknessRaw) {
                ForEach(Darkness.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)

            Toggle("Pivoter les pages en paysage", isOn: $rotateLandscape)
            Toggle("Couper le blanc en bas de page", isOn: $trimBottom)

            status

            Button {
                Task { await printer.print(pages.map(\.raster), darkness: darkness) }
            } label: {
                Text(printButtonTitle).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(pages.isEmpty || printer.isBusy)
        }
        .padding()
        .background(.bar)
    }

    @ViewBuilder private var status: some View {
        switch printer.phase {
        case .idle:
            EmptyView()
        case .connecting:
            Label("Connexion à l'imprimante…", systemImage: "antenna.radiowaves.left.and.right")
                .foregroundStyle(.secondary)
        case let .printing(page, count, progress):
            VStack(alignment: .leading, spacing: 4) {
                Text(count > 1 ? "Envoi de la page \(page)/\(count)…" : "Envoi en cours…")
                    .foregroundStyle(.secondary)
                ProgressView(value: progress)
            }
        case .finishing:
            Label("Impression…", systemImage: "printer").foregroundStyle(.secondary)
        case .done:
            Label(doneText, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }

    private var doneText: String {
        if let battery = printer.battery { return "Imprimé (batterie \(battery) %)" }
        return "Imprimé"
    }

    private var printButtonTitle: String {
        if case .done = printer.phase { return "Réimprimer" }
        return pages.count > 1 ? "Imprimer \(pages.count) pages" : "Imprimer"
    }

    private func load() async {
        let url = fileURL, opts = options
        do {
            pages = try await Task.detached(priority: .userInitiated) {
                try Rasterizer.pages(fromFileAt: url, options: opts)
            }.value
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}
