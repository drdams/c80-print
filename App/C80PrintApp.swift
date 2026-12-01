import SwiftUI
import UniformTypeIdentifiers

@main
struct C80PrintApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

private struct OpenedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

struct ContentView: View {
    @State private var opened: OpenedFile?
    @State private var importing = false
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            List {
                #if targetEnvironment(macCatalyst)
                Section {
                    Label("Glisse un PDF ou une image dans cette fenêtre", systemImage: "arrow.down.doc")
                } header: {
                    Text("Imprimer une étiquette")
                }
                #else
                Section {
                    Label("Sur Vinted ou Leboncoin, ouvre le bordereau PDF", systemImage: "1.circle")
                    Label("Touche Partager puis C80 Print", systemImage: "2.circle")
                    Label("Touche Imprimer", systemImage: "3.circle")
                } header: {
                    Text("Imprimer une étiquette")
                } footer: {
                    Text("Si C80 Print n'apparaît pas, fais défiler les apps du menu Partager jusqu'à « Plus » et active-la.")
                }
                #endif

                Section {
                    Button {
                        importing = true
                    } label: {
                        Label("Choisir un PDF ou une image", systemImage: "doc")
                    }
                    Button {
                        open(TestPage.makePDF())
                    } label: {
                        Label("Imprimer une page de test", systemImage: "ruler")
                    }
                }

                if let importError {
                    Section { Text(importError).foregroundStyle(.red) }
                }
            }
            .navigationTitle("C80 Print")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image]) { result in
            switch result {
            case let .success(url): open(url)
            case let .failure(error): importError = error.localizedDescription
            }
        }
        .onOpenURL { open($0) }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            open(url)
            return true
        }
        .sheet(item: $opened) { file in
            PrintView(fileURL: file.url) { opened = nil }
        }
    }

    /// Copies the file into the temporary directory so it stays readable after the security scope ends.
    private func open(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(url.pathExtension)
            try FileManager.default.copyItem(at: url, to: copy)
            importError = nil
            opened = OpenedFile(url: copy)
        } catch {
            importError = error.localizedDescription
        }
    }
}
