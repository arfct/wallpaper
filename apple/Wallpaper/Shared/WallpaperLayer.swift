import AlchemyWallpaper
import AppKit

/// Draws the wallpaper, on the desktop and in the app's preview. A still one
/// is the kit's picture. A moving one is a gradient Core Animation runs in
/// the window server. Main queue only.
final class WallpaperLayer {
    let root = CALayer()
    private let gradient = CAGradientLayer()
    private let picture = CALayer()
    private var drawing = 0
    private static let queue = DispatchQueue(label: "com.artifact.quicksilver.wallpaper.draw", qos: .userInitiated)
    private static let stops = 24
    private static let frames = 60

    init() {
        root.masksToBounds = true
        root.addSublayer(gradient)
        root.addSublayer(picture)
        picture.contentsGravity = .resizeAspectFill
    }

    func show(_ kept: WallpaperStore.Kept, size: CGSize, scale: CGFloat, moving: Bool = true) {
        drawing += 1
        let turn = drawing
        let moves = kept.photo == nil && kept.motion != .still && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let bounds = CGRect(origin: .zero, size: size)
        root.bounds = bounds
        root.position = CGPoint(x: size.width / 2, y: size.height / 2)
        for layer in [gradient, picture] {
            layer.frame = bounds
            layer.contentsScale = scale
        }
        gradient.removeAnimation(forKey: "motion")
        // The layer's y axis points up, so the first color is at y = 1.
        gradient.startPoint = CGPoint(x: 0.5, y: 1)
        gradient.endPoint = CGPoint(x: 0.5, y: 0)
        let phase = moves ? (CACurrentMediaTime() / kept.seconds).truncatingRemainder(dividingBy: 1) : 0
        gradient.colors = Self.colors(kept, phase: phase, moves: moves)
        picture.isHidden = moves
        if moves {
            picture.contents = nil
            guard moving else { return }
            let animation = CAKeyframeAnimation(keyPath: "colors")
            animation.values = (0...Self.frames).map { Self.colors(kept, phase: Double($0) / Double(Self.frames), moves: true) }
            animation.duration = kept.seconds
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
            animation.timeOffset = phase * kept.seconds
            gradient.add(animation, forKey: "motion")
            return
        }
        // The last picture stays until the next is drawn.
        let (w, h) = (max(Int(size.width * scale), 1), max(Int(size.height * scale), 1))
        Self.queue.async { [weak self] in
            guard DispatchQueue.main.sync(execute: { self?.drawing == turn }) else { return }
            let image = Self.still(kept, width: w, height: h)
            DispatchQueue.main.async {
                guard let self, self.drawing == turn else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.picture.contents = image
                CATransaction.commit()
                CATransaction.flush()
            }
        }
    }

    static func still(_ kept: WallpaperStore.Kept, width: Int, height: Int) -> CGImage? {
        WallpaperPicture.draw(kept.spec, photo: kept.photo.flatMap { WallpaperPicture.photo($0, covering: max(width, height)) }, width: width, height: height)
    }

    /// The colors from top to bottom, `phase` of the way round the motion.
    /// Drift slides the gradient past its ends and back; Hue turns every color.
    private static func colors(_ kept: WallpaperStore.Kept, phase: Double, moves: Bool) -> [CGColor] {
        let space = CGColorSpace(name: CGColorSpace.displayP3)!
        let slide = moves && kept.motion == .drift ? 0.35 * sin(2 * .pi * phase) : 0
        let turn = moves && kept.motion == .hue ? 360 * phase : 0
        return (0...stops).map { i in
            var color = ColorWallpaper.color(kept.spec, at: min(max(Double(i) / Double(stops) + slide, 0), 1))
            color.h = (color.h + turn).truncatingRemainder(dividingBy: 360)
            let c = ColorWallpaper.p3(color)
            return CGColor(colorSpace: space, components: [c.x, c.y, c.z, 1])!
        }
    }
}
