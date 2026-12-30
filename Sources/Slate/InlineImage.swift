import Foundation
import ImageIO
import UniformTypeIdentifiers

struct InlineImage {
    let png: Data
    let width: Int
    let height: Int

    static func destination(in line: String) -> String? {
        let syntax = try! NSRegularExpression(pattern: #"^\s*!\[[^\]]*\]\(([^)]+)\)\s*$"#)
        guard let match = syntax.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[range])
    }

    static func load(_ url: URL) -> Self? {
        guard url.isFileURL,
              let values = try? FileManager.default.attributesOfItem(atPath: url.path),
              values[.type] as? FileAttributeType == .typeRegular,
              let size = values[.size] as? Int, size <= 20 * 1024 * 1024,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 1024,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return Self(png: data as Data, width: image.width, height: image.height)
    }

    func cells(maxColumns: Int) -> (columns: Int, rows: Int) {
        let rows = max(1, Int(ceil(Double(maxColumns) * Double(height) / Double(width * 2))))
        return (maxColumns, rows)
    }
}

final class InlineImageCache {
    private struct Entry {
        let modified: Date?
        let size: Int?
        let image: InlineImage?
    }
    private var entries: [URL: Entry] = [:]

    func image(at url: URL) -> InlineImage? {
        guard url.isFileURL else { return nil }
        let values = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modified = values?[.modificationDate] as? Date
        let size = values?[.size] as? Int
        if let entry = entries[url], entry.modified == modified, entry.size == size {
            return entry.image
        }
        let image = InlineImage.load(url)
        if entries.count >= 32 { entries.removeAll() }
        entries[url] = Entry(modified: modified, size: size, image: image)
        return image
    }
}

struct KittyImagePlacement: Equatable {
    let png: Data
    let row: Int
    let column: Int
    let columns: Int
    let rows: Int
    var cropY: Int? = nil
    var cropHeight: Int? = nil

    static func supported(environment: [String: String]) -> Bool {
        let program = environment["TERM_PROGRAM"]?.lowercased() ?? ""
        return environment["TMUX"] == nil && (program == "ghostty" || program == "kitty" || environment["TERM"] == "xterm-kitty")
    }

    static func delete(id: Int) -> String { "\u{1b}_Ga=d,d=I,i=\(id),q=2\u{1b}\\" }

    func sequence(id: Int) -> String {
        let payload = Array(png.base64EncodedString().utf8)
        var output = "\u{1b}[\(row + 1);\(column + 1)H"
        for start in stride(from: 0, to: payload.count, by: 4096) {
            let end = min(start + 4096, payload.count)
            let more = end < payload.count ? 1 : 0
            let crop: String
            if let cropY, let cropHeight { crop = ",y=\(cropY),h=\(cropHeight)" }
            else { crop = "" }
            let header = start == 0 ? "a=T,f=100,t=d,i=\(id),c=\(columns),r=\(rows),C=1,q=2,m=\(more)\(crop)" : "m=\(more),q=2"
            output += "\u{1b}_G\(header);" + String(decoding: payload[start..<end], as: UTF8.self) + "\u{1b}\\"
        }
        return output
    }
}
