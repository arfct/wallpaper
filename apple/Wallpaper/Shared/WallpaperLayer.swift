import WallpaperKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Draws the wallpaper, on the desktop and in the app's preview. A still one
/// is the kit's picture. A moving one is a gradient Core Animation runs in
/// the window server. A texture on a moving one is two more gradients over
/// it, of the lit colors and the shaded ones, each seen through the slopes
/// that face that way. Main queue only.
final class WallpaperLayer {
    let root = CALayer()
    private let gradient = CAGradientLayer()
    private let lit = CAGradientLayer()
    private let shade = CAGradientLayer()
    private let picture = CALayer()
    private var moving: [CAGradientLayer] { [gradient, lit, shade] }
    /// What the masks were last drawn for.
    private var masked: Masks?

    private struct Masks: Equatable {
        let spec: ColorWallpaper.Spec
        let width: Int
        let height: Int
    }

    private var drawing = 0
    /// A fade is owed: a still drawn again before it was shown keeps it.
    private var fading = false
    private static let queue = DispatchQueue(label: "com.artifact.wallpaper.draw", qos: .userInitiated)
    private static let stops = 24
    private static let frames = 60
    #if os(macOS)
    /// A layer's y axis points up.
    private static let top = 1.0
    private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    #else
    private static let top = 0.0
    private static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    #endif

    init() {
        root.masksToBounds = true
        for layer in moving { root.addSublayer(layer) }
        for layer in [lit, shade] {
            layer.isHidden = true
            layer.mask = CALayer()
        }
        root.addSublayer(picture)
        picture.contentsGravity = .resizeAspectFill
    }

    /// `fades` passes from the last look to this one.
    func show(_ kept: WallpaperStore.Kept, size: CGSize, scale: CGFloat, moving: Bool = true, fades: Bool = false) {
        drawing += 1
        let turn = drawing
        fading = fading || fades
        let moves = kept.photo == nil && kept.motion != .still && !Self.reduceMotion
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let bounds = CGRect(origin: .zero, size: size)
        root.bounds = bounds
        root.position = CGPoint(x: size.width / 2, y: size.height / 2)
        for layer in self.moving + [picture] {
            layer.frame = bounds
            layer.contentsScale = scale
            layer.mask?.frame = bounds
        }
        for layer in self.moving {
            layer.removeAnimation(forKey: "motion")
            layer.startPoint = CGPoint(x: 0.5, y: Self.top)
            layer.endPoint = CGPoint(x: 0.5, y: 1 - Self.top)
        }
        let phase = moves ? (CACurrentMediaTime() / kept.seconds).truncatingRemainder(dividingBy: 1) : 0
        let (w, h) = (max(Int(size.width * scale), 1), max(Int(size.height * scale), 1))
        let light = WallpaperTexture.Light(kept.spec)
        let ramps: [(CAGradientLayer, (Double) -> ColorWallpaper.Oklch)] = [(gradient, { ColorWallpaper.color(kept.spec, at: $0) })]
            + (moves && kept.spec.texture != nil ? [(lit, light.lit), (shade, light.shade)] : [])
        for (layer, ramp) in ramps { layer.colors = Self.colors(kept, ramp, phase: phase, moves: moves) }
        picture.isHidden = moves
        if ramps.count == 1 { mask(nil, turn) } else { mask(Masks(spec: kept.spec, width: w, height: h), turn) }
        if moves {
            if fading { Self.fade(root) }
            fading = false
            picture.contents = nil
            guard moving else { return }
            for (layer, ramp) in ramps {
                let animation = CAKeyframeAnimation(keyPath: "colors")
                animation.values = (0...Self.frames).map { Self.colors(kept, ramp, phase: Double($0) / Double(Self.frames), moves: true) }
                animation.duration = kept.seconds
                animation.repeatCount = .infinity
                animation.isRemovedOnCompletion = false
                animation.timeOffset = phase * kept.seconds
                layer.add(animation, forKey: "motion")
            }
            return
        }
        // The last picture stays until the next is drawn.
        Self.queue.async { [weak self] in
            guard DispatchQueue.main.sync(execute: { self?.drawing == turn }) else { return }
            let image = Self.still(kept, width: w, height: h)
            DispatchQueue.main.async {
                guard let self, self.drawing == turn else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                if self.fading { Self.fade(self.picture) }
                self.fading = false
                self.picture.contents = image
                CATransaction.commit()
                CATransaction.flush()
            }
        }
    }

    private static func fade(_ layer: CALayer) {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.6
        layer.add(fade, forKey: "fade")
    }

    /// Draws the lit and shaded layers' masks where they changed. The last ones stay until then, and nil hides both layers.
    private func mask(_ masks: Masks?, _ turn: Int) {
        guard masks != masked else { return }
        guard let masks else {
            masked = nil
            for layer in [lit, shade] {
                layer.isHidden = true
                layer.mask?.contents = nil
            }
            return
        }
        Self.queue.async { [weak self] in
            guard DispatchQueue.main.sync(execute: { self?.drawing == turn }),
                  let drawn = WallpaperTexture.masks(masks.spec, width: masks.width, height: masks.height, unit: WallpaperPicture.unit(masks.width, masks.height)) else { return }
            let images = [drawn.lit, drawn.shade].map { WallpaperPicture.mask($0, width: masks.width, height: masks.height) }
            DispatchQueue.main.async {
                guard let self, self.drawing == turn else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                for (layer, image) in zip([self.lit, self.shade], images) {
                    layer.mask?.contents = image
                    layer.isHidden = false
                }
                self.masked = masks
                CATransaction.commit()
                CATransaction.flush()
            }
        }
    }

    static func still(_ kept: WallpaperStore.Kept, width: Int, height: Int) -> CGImage? {
        WallpaperPicture.draw(kept.spec, photo: kept.photo.flatMap { WallpaperPicture.photo($0, covering: max(width, height)) }, dims: kept.dims, width: width, height: height)
    }

    /// The colors from top to bottom, `phase` of the way round the motion.
    /// Drift slides the gradient past its ends and back; Hue turns every color.
    private static func colors(_ kept: WallpaperStore.Kept, _ ramp: (Double) -> ColorWallpaper.Oklch, phase: Double, moves: Bool) -> [CGColor] {
        let space = CGColorSpace(name: CGColorSpace.displayP3)!
        let slide = moves && kept.motion == .drift ? 0.35 * sin(2 * .pi * phase) : 0
        let turn = moves && kept.motion == .hue ? 360 * phase : 0
        return (0...stops).map { i in
            var color = ramp(min(max(Double(i) / Double(stops) + slide, 0), 1))
            color.h = (color.h + turn).truncatingRemainder(dividingBy: 360)
            let c = ColorWallpaper.p3(color)
            return CGColor(colorSpace: space, components: [c.x, c.y, c.z, 1])!
        }
    }
}
