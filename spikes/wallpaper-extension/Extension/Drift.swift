import AppKit

/// The animated variant: Quicksilver's gradient, its hue going once round in
/// `period` seconds. Core Animation runs it in the window server.
enum Drift {
    static let period = 24.0
    static let frames = 48
    static let stops = 12
    static let base = ColorWallpaper.Spec(first: .init(0.74, 0.15, 250), gradient: true, second: .init(0.42, 0.14, 310))

    static func spec(_ phase: Double) -> ColorWallpaper.Spec {
        var s = base
        s.first.h = (s.first.h + 360 * phase).truncatingRemainder(dividingBy: 360)
        s.second!.h = (s.second!.h + 360 * phase).truncatingRemainder(dividingBy: 360)
        return s
    }

    static var phase: Double { (CACurrentMediaTime() / period).truncatingRemainder(dividingBy: 1) }

    static func colors(_ phase: Double) -> [CGColor] {
        let space = CGColorSpace(name: CGColorSpace.displayP3)!
        let s = spec(phase)
        return (0...stops).map { i in
            let c = ColorWallpaper.p3(ColorWallpaper.color(s, at: Double(i) / Double(stops)))
            return CGColor(colorSpace: space, components: [c.x, c.y, c.z, 1])!
        }
    }

    static func layer(size: CGSize, scale: CGFloat) -> CALayer {
        let g = CAGradientLayer()
        g.frame = CGRect(origin: .zero, size: size)
        g.contentsScale = scale
        // The layer's y axis points up, so the first color is at y = 1.
        g.startPoint = CGPoint(x: 0.5, y: 1)
        g.endPoint = CGPoint(x: 0.5, y: 0)
        g.colors = colors(phase)
        let a = CAKeyframeAnimation(keyPath: "colors")
        a.values = (0...frames).map { colors(Double($0) / Double(frames)) }
        a.duration = period
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        a.timeOffset = phase * period
        g.add(a, forKey: "drift")
        return g
    }

    static func image(width: Int, height: Int) -> CGImage? {
        let bytes = Data(ColorWallpaper.render(spec(phase), width: width, height: height))
        return CGDataProvider(data: bytes as CFData).flatMap {
            CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                    provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }
}
