import CoreGraphics

/// What part of a photo shows: the place on it at the middle of the picture, 0 to 1 across and down, how many times larger it is than it need be to cover, and how far it is turned.
/// A port of `web/src/core/place.ts`; `web/test/place.json` holds the two together.
public struct PhotoPlace: Equatable, Sendable {
    public var x, y, zoom: Double
    /// In degrees clockwise, over -180 to 180.
    public var turn: Double

    public init(x: Double = 0.5, y: Double = 0.5, zoom: Double = 1, turn: Double = 0) { (self.x, self.y, self.zoom, self.turn) = (x, y, zoom, Self.around(turn)) }

    public static let zooms = 1.0...3.0
    /// How near upright or a quarter turn a pinch is held there, in degrees.
    private static let level = 4.0

    /// `turn` within half a turn either way.
    static func around(_ turn: Double) -> Double {
        let on = (turn.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return on > 180 ? on - 360 : on
    }

    /// The cosine and sine of the turn, exact at quarter turns.
    public var bearing: (cos: Double, sin: Double) {
        switch turn {
        case 0: (1, 0)
        case 90: (0, 1)
        case 180, -180: (-1, 0)
        case -90: (0, -1)
        default: (cos(turn * .pi / 180), sin(turn * .pi / 180))
        }
    }

    /// What is across and down the picture, as it lies along the photo's own sides.
    private func along(_ at: CGSize) -> CGSize {
        let (cos, sin) = bearing
        return CGSize(width: cos * at.width + sin * at.height, height: cos * at.height - sin * at.width)
    }

    /// How much of the turned photo `canvas` takes, along the photo's own sides.
    private func taken(_ canvas: CGSize) -> CGSize {
        let (cos, sin) = (abs(bearing.cos), abs(bearing.sin))
        return CGSize(width: cos * canvas.width + sin * canvas.height, height: sin * canvas.width + cos * canvas.height)
    }

    /// The size a photo of `image` is drawn at to cover `canvas`, before it is turned.
    public func size(of image: CGSize, covering canvas: CGSize) -> CGSize {
        let taken = taken(canvas)
        let scale = max(taken.width / image.width, taken.height / image.height) * zoom
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    /// The nearest place at which the photo covers `canvas`.
    public func fitted(_ image: CGSize, covering canvas: CGSize) -> PhotoPlace {
        var place = self
        place.zoom = min(max(zoom, Self.zooms.lowerBound), Self.zooms.upperBound)
        let (size, taken) = (place.size(of: image, covering: canvas), taken(canvas))
        let (across, down) = (min(taken.width / size.width, 1) / 2, min(taken.height / size.height, 1) / 2)
        place.x = min(max(x, across), 1 - across)
        place.y = min(max(y, down), 1 - down)
        return place
    }

    /// This moved by a drag across `canvas`.
    public func moved(by drag: CGSize, _ image: CGSize, covering canvas: CGSize) -> PhotoPlace {
        let (size, by) = (size(of: image, covering: canvas), along(drag))
        var place = self
        place.x -= by.width / size.width
        place.y -= by.height / size.height
        return place.fitted(image, covering: canvas)
    }

    /// This made `times` as large and turned `by` degrees, with what is `at` from the middle of `canvas` kept there. It is no smaller than covers, so a turn can make it larger.
    public func pinched(_ times: Double, turned by: Double, at: CGSize, _ image: CGSize, covering canvas: CGSize) -> PhotoPlace {
        var next = self
        if by != 0 {
            let to = turn + by
            let quarter = (to / 90).rounded() * 90
            next.turn = Self.around(abs(to - quarter) <= Self.level ? quarter : to)
        }
        let was = size(of: image, covering: canvas)
        next.zoom = 1
        next.zoom = min(max(was.width * times / next.size(of: image, covering: canvas).width, Self.zooms.lowerBound), Self.zooms.upperBound)
        let now = next.size(of: image, covering: canvas)
        let (from, to) = (along(at), next.along(at))
        next.x += from.width / was.width - to.width / now.width
        next.y += from.height / was.height - to.height / now.height
        return next.fitted(image, covering: canvas)
    }
}
