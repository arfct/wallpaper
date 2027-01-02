import CoreGraphics
import Foundation
import Testing
@testable import WallpaperKit

/// Holds a photo's place to the web's, `web/test/place.json`.
struct PhotoPlaceTests {
    struct Case: Decodable {
        struct Place: Decodable {
            let x, y, zoom, turn: Double
            var place: PhotoPlace { PhotoPlace(x: x, y: y, zoom: zoom, turn: turn) }
        }
        let start, pinched, moved: Place
        let image, canvas, at, drag: [Double]
        let times, by: Double
    }

    private func size(_ of: [Double]) -> CGSize { CGSize(width: of[0], height: of[1]) }

    private func near(_ a: PhotoPlace, _ b: PhotoPlace) -> Bool {
        zip([a.x, a.y, a.zoom, a.turn], [b.x, b.y, b.zoom, b.turn]).allSatisfy { abs($0 - $1) < 1e-9 }
    }

    @Test func movesAndPinchesAsTheWebDoes() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: root.appendingPathComponent("web/test/place.json")))
        #expect(!cases.isEmpty)
        for item in cases {
            let (start, image, canvas) = (item.start.place, size(item.image), size(item.canvas))
            #expect(near(start.pinched(item.times, turned: item.by, at: size(item.at), image, covering: canvas), item.pinched.place))
            #expect(near(start.moved(by: size(item.drag), image, covering: canvas), item.moved.place))
        }
    }
}
