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
        let fit = Fit(width: turn ? rh : rw, height: turn ? rw : rh)

        return try render(width: C80Job.headDots, height: fit.rows, options: options) { ctx in
            fit.apply(to: ctx)
            if turn {
                // Counterclockwise quarter turn, (x, y) -> (rh - y, x): the right side of the page prints first,
                // which is where Vinted and Leboncoin put the shipping label.
                ctx.translateBy(x: rh, y: 0)
                ctx.rotate(by: .pi / 2)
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
        let fit = Fit(width: turn ? ih : iw, height: turn ? iw : ih)

        return try render(width: C80Job.headDots, height: fit.rows, options: options) { ctx in
            fit.apply(to: ctx)
            if turn {
                ctx.translateBy(x: ih, y: 0)
                ctx.rotate(by: .pi / 2)
            }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: iw, height: ih))
        }
    }

    /// Scales content to the head width, shrinking it (centered) when it would not fit on an A4 sheet.
    private struct Fit {
        let scale: CGFloat
        let xOffset: CGFloat
        let rows: Int

        init(width: CGFloat, height: CGFloat) {
            let head = CGFloat(C80Job.headDots)
            scale = min(head / width, CGFloat(C80Job.maxPageRows) / height)
            xOffset = ((head - width * scale) / 2).rounded()
            rows = Int((height * scale).rounded(.up))
        }

        func apply(to ctx: CGContext) {
            ctx.translateBy(x: xOffset, y: 0)
            ctx.scaleBy(x: scale, y: scale)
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
