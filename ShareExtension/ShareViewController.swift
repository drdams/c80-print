import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        Task { await loadAttachment() }
    }

    private func loadAttachment() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        for type in [UTType.pdf, .image] {
            guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type.identifier) })
            else { continue }
            if let url = await copyFile(from: provider, type: type) {
                show(PrintView(fileURL: url) { [weak self] in self?.close() })
                return
            }
        }
        show(ContentUnavailableView("Aucun PDF à imprimer", systemImage: "doc.questionmark"))
    }

    /// The provided file is only valid inside the callback, so copy it to our temporary directory.
    private func copyFile(from provider: NSItemProvider, type: UTType) async -> URL? {
        await withCheckedContinuation { cont in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { return cont.resume(returning: nil) }
                let copy = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)
                    .appendingPathExtension(url.pathExtension.isEmpty ? (type.preferredFilenameExtension ?? "") : url.pathExtension)
                do {
                    try FileManager.default.copyItem(at: url, to: copy)
                    cont.resume(returning: copy)
                } catch {
                    cont.resume(returning: nil)
                }
            }
        }
    }

    private func show(_ root: some View) {
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    private func close() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
