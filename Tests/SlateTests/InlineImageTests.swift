import AppKit
import Foundation
import Testing
@testable import Slate

struct InlineImageTests {
    @Test func readsLocalImagesAndFitsPreviews() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 20,
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                 isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: url)
        let cache = InlineImageCache()
        let image = try #require(cache.image(at: url))
        #expect(image.width == 40)
        #expect(image.height == 20)
        let cells = image.cells(maxColumns: 40)
        #expect(cells.columns == 40)
        #expect(cells.rows == 10)
        #expect(cache.image(at: url)?.png == image.png)
        try Data("invalid image".utf8).write(to: url)
        #expect(cache.image(at: url) == nil)
        #expect(InlineImage.load(URL(string: "https://example.com/image.png")!) == nil)
    }

    @Test func recognizesStandaloneMarkdownImagesAndInsertion() {
        let markdown = FileLink.markdown(for: "/tmp/My (image).PNG")
        #expect(markdown == "![My (image).PNG](file:///tmp/My%20%28image%29.PNG)")
        #expect(InlineImage.destination(in: markdown) == "file:///tmp/My%20%28image%29.PNG")
        #expect(InlineImage.destination(in: "  ![alt](photo.jpg)  ") == "photo.jpg")
        #expect(InlineImage.destination(in: "[file](photo.jpg)") == nil)
        #expect(InlineImage.destination(in: "Text ![alt](photo.jpg)") == nil)
        #expect(InlineImage.destination(in: "\\![alt](photo.jpg)") == nil)
    }

    @Test func sendsChunkedQuietKittyCommandsWithoutMovingTheCursor() {
        let data = Data(repeating: 42, count: 7000)
        let placement = KittyImagePlacement(png: data, row: 3, column: 4, columns: 20, rows: 8)
        let sequence = placement.sequence(id: 123)
        #expect(sequence.hasPrefix("\u{1b}[4;5H\u{1b}_Ga=T,f=100,t=d,i=123,c=20,r=8,C=1,q=2,m=1;"))
        let chunks = sequence.components(separatedBy: "\u{1b}_G").dropFirst()
        #expect(chunks.count == 3)
        let payloads = chunks.map { $0.components(separatedBy: ";")[1].components(separatedBy: "\u{1b}\\")[0] }
        #expect(payloads.allSatisfy { $0.count <= 4096 })
        #expect(Data(base64Encoded: payloads.joined()) == data)
        #expect(chunks.last?.hasPrefix("m=0,q=2;") == true)
        #expect(KittyImagePlacement.delete(id: 123) == "\u{1b}_Ga=d,d=I,i=123,q=2\u{1b}\\")
    }

    @Test func fullWidthPreviewsCanBeCroppedToTheViewport() {
        let image = InlineImage(png: Data([42]), width: 3840, height: 2160)
        #expect(image.cells(maxColumns: 76).columns == 76)
        #expect(image.cells(maxColumns: 76).rows == 22)
        let placement = KittyImagePlacement(png: image.png, row: 2, column: 4, columns: 76, rows: 10,
                                            cropY: 540, cropHeight: 1080)
        #expect(placement.sequence(id: 123).contains(",y=540,h=1080;"))
        let parts = [Markdown.Segment("![Image](file:///tmp/image.png)", .text, hidden: true)]
        let rows = VisualLine.rows(for: parts, width: 10, continuationIndent: 0, showEnd: false)
        #expect(rows.count == 1)
        #expect(rows[0].endColumn == 0)
        #expect(rows[0].glyphs.map(\.text).joined().isEmpty)
    }

    @Test func enablesOnlyCompatibleDirectTerminals() {
        #expect(KittyImagePlacement.supported(environment: ["TERM_PROGRAM": "ghostty"]))
        #expect(KittyImagePlacement.supported(environment: ["TERM": "xterm-kitty"]))
        #expect(!KittyImagePlacement.supported(environment: ["TERM_PROGRAM": "Apple_Terminal"]))
        #expect(!KittyImagePlacement.supported(environment: ["TERM_PROGRAM": "ghostty", "TMUX": "/tmp/tmux"]))
    }
}
