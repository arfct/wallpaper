import Foundation
import Testing
@testable import WallpaperKit

/// Holds links to the web's, `web/test/links.json`.
struct WallpaperLinkTests {
    struct Links: Decodable {
        struct Case: Decodable {
            let link, line, written: String
            let light: [Double]?
            let image: String?
            let place: [Double]?
        }
        struct Hex: Decodable { let link: String; let colors: [String] }
        struct Old: Decodable { let hash, written: String }
        let cases: [Case]
        let hex: Hex
        let refused: [String]
        let old: [Old]
    }

    static let links: Links = {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try! JSONDecoder().decode(Links.self, from: Data(contentsOf: root.appendingPathComponent("web/test/links.json")))
    }()

    private func open(_ parameters: String) -> WallpaperLink? { WallpaperLink("\(WallpaperLink.site)?\(parameters)") }
    private func openOld(_ parameters: String) -> WallpaperLink? { WallpaperLink("\(WallpaperLink.site)#\(parameters)") }
    private func escaped(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }

    @Test func readsAndWritesWhatTheWebDoes() throws {
        #expect(!Self.links.cases.isEmpty)
        for item in Self.links.cases {
            let link = try #require(open(item.link), "\(item.link)")
            #expect(ColorWallpaper.write(link.spec) == item.line)
            #expect(link.spec.light.map { [$0.x, $0.y] } == item.light)
            #expect(link.image == item.image)
            #expect([link.place.x, link.place.y, link.place.zoom, link.place.turn] == Array(((item.place ?? [0.5, 0.5, 1]) + [0]).prefix(4)))
            #expect(link.parameters == item.written)
            #expect(WallpaperLink(link.url.absoluteString) == link)
            #expect(open(escaped(item.link)) == link)
            #expect(openOld(item.link) == link)
            #expect(openOld(escaped(item.link)) == link)
        }
    }

    @Test func hexColorsAreSRGB() throws {
        let spec = try #require(open(Self.links.hex.link)).spec
        #expect([spec.first, spec.second] == Self.links.hex.colors.map(ColorWallpaper.parse))
    }

    @Test func whatIsNoWallpaperIsRefused() {
        for link in Self.links.refused + ["%", "hello", "light=0.1,0.2"] {
            #expect(open(link) == nil, "\(link)")
            #expect(openOld(link) == nil, "\(link)")
        }
    }

    @Test func anOlderLinkStillOpens() {
        for old in Self.links.old {
            #expect(openOld(old.hash)?.parameters == old.written)
            #expect(openOld(escaped(old.hash))?.parameters == old.written)
        }
    }
}
