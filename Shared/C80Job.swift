import Foundation

/// A 1-bit page ready for the printer: MSB = leftmost pixel, 1 = black.
struct RasterPage {
    let bytesPerRow: Int
    let rows: Int
    let bits: Data
}

enum Darkness: Int, CaseIterable, Identifiable {
    case light = 0, medium = 1, dark = 2
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .light: return "Clair"
        case .medium: return "Moyen"
        case .dark: return "Foncé"
        }
    }
}

/// Byte stream for one page, following the A80 protocol notes (same maker and BLE bridge as the C80).
enum C80Job {
    /// Print head width in dots at 203 dpi; the printer centers narrower rows.
    static let headDots = 1664
    /// A4 length minus the ~16 mm the printer feeds before the first printed row, at 8 dots/mm.
    static let maxPageRows = (297 - 16) * 8
    static let bandRows = 256
    /// Feed after the page so the content clears the tear bar (4 mm + 16 mm head-to-bar).
    static let feedDots = 8 * 4 + 128

    static let statusQuery: [UInt8] = [0x10, 0xFF, 0x40]
    static let batteryQuery: [UInt8] = [0x10, 0xFF, 0x50, 0xF1]

    static func bytes(for page: RasterPage, darkness: Darkness) -> Data {
        var out = Data(count: 128) // wake-up zeros
        out.append(contentsOf: [0x10, 0xFF, 0xF1, 0x03])                  // start job
        out.append(contentsOf: [0x1F, 0x80, 0x01, 0x10])                  // roll (continuous) media
        out.append(contentsOf: [0x10, 0xFF, 0x10, 0x00, UInt8(darkness.rawValue)])

        let bpr = page.bytesPerRow
        var y = 0
        while y < page.rows {
            let n = min(bandRows, page.rows - y)
            out.append(contentsOf: [0x1D, 0x76, 0x30, 0x00,
                                    UInt8(bpr & 0xFF), UInt8(bpr >> 8),
                                    UInt8(n & 0xFF), UInt8(n >> 8)])
            out.append(page.bits.subdata(in: (y * bpr)..<((y + n) * bpr)))
            y += n
        }

        var feed = feedDots
        while feed > 0 {
            out.append(contentsOf: [0x1B, 0x4A, UInt8(min(feed, 255))])
            feed -= 255
        }
        out.append(contentsOf: [0x10, 0xFF, 0xFE, 0x45])                  // end job
        return out
    }
}
