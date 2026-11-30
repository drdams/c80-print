import UIKit

/// A4 page with a border and centimetre rulers, to check width and alignment on paper.
enum TestPage {
    static func makePDF() -> URL {
        let size = CGSize(width: 595, height: 842)
        let cm = 72 / 2.54
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("page-de-test.pdf")
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { ctx in
            ctx.beginPage()
            let g = ctx.cgContext
            g.setStrokeColor(UIColor.black.cgColor)

            g.setLineWidth(2)
            g.stroke(CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1))

            g.setLineWidth(1)
            for i in 0...Int(size.width / cm) {
                let x = CGFloat(i) * cm
                let len: CGFloat = i % 5 == 0 ? 24 : 12
                g.strokeLineSegments(between: [CGPoint(x: x, y: 0), CGPoint(x: x, y: len)])
            }
            for i in 0...Int(size.height / cm) {
                let y = CGFloat(i) * cm
                let len: CGFloat = i % 5 == 0 ? 24 : 12
                g.strokeLineSegments(between: [CGPoint(x: 0, y: y), CGPoint(x: len, y: y)])
            }

            let title = NSAttributedString(string: "C80 Print - page de test", attributes: [
                .font: UIFont.boldSystemFont(ofSize: 28),
            ])
            title.draw(at: CGPoint(x: 60, y: 80))

            let body = NSAttributedString(string: """
            Le cadre doit être entier, sans bord coupé.
            Graduations : 1 cm, grand trait tous les 5 cm.
            """, attributes: [.font: UIFont.systemFont(ofSize: 16)])
            body.draw(in: CGRect(x: 60, y: 130, width: size.width - 120, height: 80))

            for (i, gray) in [0.0, 0.25, 0.5, 0.75].enumerated() {
                g.setFillColor(UIColor(white: gray, alpha: 1).cgColor)
                g.fill(CGRect(x: 60 + CGFloat(i) * 120, y: 240, width: 100, height: 60))
            }
        }
        try? data.write(to: url)
        return url
    }
}
