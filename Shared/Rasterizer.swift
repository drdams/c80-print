import PDFKit
import UIKit

struct PreparedPage: Identifiable {
    let id = UUID()
    let raster: RasterPage
    /// Exactly what will come out of the printer, for the preview.
    let preview: UIImage
}

enum RasterizerError: LocalizedError {
    case unreadable
    var errorDescription: String? { "Impossible de lire ce fichier." }
}

struct RasterOptions {
    var rotateLandscape = true
    var trimBottom = false
    var threshold: UInt8 = 160
}

enum Rasterizer {
    static func pages(fromFileAt url: URL, options: RasterOptions) throws -> [PreparedPage] {
        if let doc = PDFDocument(url: url) {
            return try pages(from: doc, options: options)
        }
        guard let image = UIImage(contentsOfFile: url.path) else { throw RasterizerError.unreadable }
        return [try page(from: image, options: options)]
    }

    static func pages(from doc: PDFDocument, options: RasterOptions) throws -> [PreparedPage] {
        guard doc.pageCount > 0 else { throw RasterizerError.unreadable }
        return try (0..<doc.pageCount).compactMap { doc.page(at: $0) }.map { try page(from: $0, options: options) }
    }

    static func page(from pdfPage: PDFPage, options: RasterOptions) throws -> PreparedPage {
        let box = pdfPage.bounds(for: .mediaBox)
        let quarter = (pdfPage.rotation / 90) % 2 != 0
        let rw = quarter ? box.height : box.width
        let rh = quarter ? box.width : box.height
        let turn = options.rotateLandscape && rw > rh
        let fw = turn ? rh : rw
        let fh = turn ? rw : rh
        let scale = CGFloat(C80Job.headDots) / fw

        return try render(width: C80Job.headDots, height: Int((fh * scale).rounded(.up)), options: options) { ctx in
            ctx.scaleBy(x: scale, y: scale)
            if turn {
                // Clockwise quarter turn: (x, y) -> (y, rw - x)
                ctx.translateBy(x: 0, y: rw)
                ctx.rotate(by: -.pi / 2)
            }
            pdfPage.draw(with: .mediaBox, to: ctx)
        }
    }

    static func page(from image: UIImage, options: RasterOptions) throws -> PreparedPage {
        // Bake the EXIF orientation in so the CGImage is upright.
        let upright = UIGraphicsImageRenderer(size: image.size, format: {
            let f = UIGraphicsImageRendererFormat()
            f.scale = image.scale
            f.opaque = true
            return f
        }()).image { _ in image.draw(at: .zero) }
        guard let cg = upright.cgImage else { throw RasterizerError.unreadable }

        let iw = CGFloat(cg.width), ih = CGFloat(cg.height)
        let turn = options.rotateLandscape && iw > ih
        let fw = turn ? ih : iw
        let fh = turn ? iw : ih
        let scale = CGFloat(C80Job.headDots) / fw

        return try render(width: C80Job.headDots, height: Int((fh * scale).rounded(.up)), options: options) { ctx in
            ctx.scaleBy(x: scale, y: scale)
            if turn {
                ctx.translateBy(x: 0, y: iw)
                ctx.rotate(by: -.pi / 2)
            }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: iw, height: ih))
        }
    }

    private static func render(width: Int, height: Int, options: RasterOptions,
                               draw: (CGContext) -> Void) throws -> PreparedPage {
        guard height > 0,
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let raw = ctx.data
        else { throw RasterizerError.unreadable }

        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.interpolationQuality = .high
        ctx.saveGState()
        draw(ctx)
        ctx.restoreGState()

        // Memory row 0 is the top of the page, which is what the printer wants first.
        let gray = raw.bindMemory(to: UInt8.self, capacity: width * height)
        let bpr = (width + 7) / 8
        var bits = Data(count: bpr * height)
        var lastInkRow = -1
        bits.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            for y in 0..<height {
                var rowHasInk = false
                for x in 0..<width {
                    let i = y * width + x
                    if gray[i] < options.threshold {
                        out[y * bpr + x / 8] |= 0x80 >> UInt8(x % 8)
                        gray[i] = 0
                        rowHasInk = true
                    } else {
                        gray[i] = 255
                    }
                }
                if rowHasInk { lastInkRow = y }
            }
        }

        var rows = height
        if options.trimBottom {
            // Keep a small white margin under the last printed row.
            rows = min(height, max(lastInkRow + 1 + 40, 1))
            bits = bits.prefix(rows * bpr)
        }

        guard let full = ctx.makeImage(),
              let cropped = full.cropping(to: CGRect(x: 0, y: 0, width: width, height: rows))
        else { throw RasterizerError.unreadable }

        return PreparedPage(raster: RasterPage(bytesPerRow: bpr, rows: rows, bits: bits),
                            preview: UIImage(cgImage: cropped))
    }
}
