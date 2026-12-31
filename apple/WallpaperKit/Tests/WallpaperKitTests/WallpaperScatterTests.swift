import Foundation
import Testing
@testable import WallpaperKit

/// Holds the surfaces that never repeat to `web/test/scatter.json`, which the web's `scatter.test.ts` writes.
struct WallpaperScatterTests {
    struct Golden: Decodable {
        struct Place: Decodable {
            struct Area: Decodable {
                let left, top, w, h: Int
                let scale: Double
            }
            struct Row: Decodable {
                let y: Int
                let values: [[Double]]
            }
            let kind: String
            let area: Area
            let rows: [Row]
        }
        let places: [Place]
    }

    static func sheet(_ place: Golden.Place) -> WallpaperScatter.Sheet? {
        let at = place.area
        let area = WallpaperScatter.Area(left: at.left, top: at.top, w: at.w, h: at.h, scale: at.scale)
        switch place.kind {
        case "seeded": return WallpaperScatter.seeded(area)
        case "plaster": return WallpaperScatter.plaster(area)
        case "hammered": return WallpaperScatter.hammered(area)
        case "mosaic": return WallpaperScatter.mosaic(area)
        case "linen": return WallpaperScatter.linen(area)
        default: return nil
        }
    }

    @Test func drawsWhatTheWebDraws() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let golden = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: root.appendingPathComponent("web/test/scatter.json")))
        #expect(golden.places.count == 15)
        for place in golden.places {
            let sheet = try #require(Self.sheet(place))
            for kept in place.rows {
                let row = sheet(kept.y)
                var columns = [row.height, row.sheen]
                if let aim = row.aim { columns += [aim.map(\.x), aim.map(\.y)] }
                #expect(columns.map(\.count) == kept.values.map(\.count))
                let worst = zip(columns.joined(), kept.values.joined()).map { abs($0 - $1) }.max()
                #expect(worst! < 1e-6, "\(place.kind) at \(kept.y)")
            }
        }
    }
}
